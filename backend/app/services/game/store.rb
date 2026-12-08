require "connection_pool"
require "json"
require "redis"
require "securerandom"

module Game
  class Store
    STATE_TTL = 4.hours.to_i
    LOCK_TTL = 2
    LOCK_ATTEMPTS = 25
    LOCK_PAUSE = 0.002
    LEASE_TTL = 2
    POOL_MUTEX = Mutex.new
    MEMORY_MUTEX = Mutex.new
    MEMORY_ROOMS = {}
    MEMORY_ACTIVE_ROOMS = {}
    MEMORY_LEASES = {}
    MEMORY_LOCKS = {}

    RELEASE_SCRIPT = <<~LUA.freeze
      if redis.call("GET", KEYS[1]) == ARGV[1] then
        return redis.call("DEL", KEYS[1])
      end
      return 0
    LUA

    RENEW_LEASE_SCRIPT = <<~LUA.freeze
      local owner = redis.call("GET", KEYS[1])
      if owner == ARGV[1] then
        redis.call("EXPIRE", KEYS[1], ARGV[2])
        return 1
      end
      if not owner then
        redis.call("SET", KEYS[1], ARGV[1], "EX", ARGV[2], "NX")
        return 1
      end
      return 0
    LUA

    class UnavailableError < StandardError; end

    class << self
      def write_room(room_id, user_id, state)
        if memory_adapter?
          MEMORY_MUTEX.synchronize do
            MEMORY_ROOMS[room_id] = duplicate_state(state)
            MEMORY_ACTIVE_ROOMS[user_id] = room_id
          end
          return true
        end

        with_client do |redis|
          redis.multi do |transaction|
            transaction.set(state_key(room_id), JSON.generate(state), ex: STATE_TTL)
            transaction.set(active_key(user_id), room_id, ex: STATE_TTL)
          end
        end
      end

      def read_room(room_id)
        return MEMORY_MUTEX.synchronize { duplicate_state(MEMORY_ROOMS[room_id]) } if memory_adapter?

        with_client do |redis|
          raw = redis.get(state_key(room_id))
          raw && JSON.parse(raw)
        end
      rescue JSON::ParserError
        nil
      end

      def active_room_id(user_id)
        return MEMORY_MUTEX.synchronize { MEMORY_ACTIVE_ROOMS[user_id] } if memory_adapter?

        with_client { |redis| redis.get(active_key(user_id)) }
      end

      def lease_owner(room_id)
        return memory_lease_owner(room_id) if memory_adapter?

        with_client { |redis| redis.get(lease_key(room_id)) }
      end

      def with_user_lock(user_id, &block)
        return with_memory_lock(user_lock_key(user_id), &block) if memory_adapter?

        with_client do |redis|
          with_distributed_lock(redis, user_lock_key(user_id), &block)
        end
      end

      # Все изменения комнаты сериализуются Redis-lock'ом, поэтому ввод игрока не затирается тиком.
      def with_room_state(room_id, lease_owner: nil, &block)
        return with_memory_room_state(room_id, lease_owner, &block) if memory_adapter?

        with_client do |redis|
          with_distributed_lock(redis, room_lock_key(room_id), busy_value: :busy) do
            if lease_owner && !renew_lease(redis, room_id, lease_owner)
              next :lease_lost
            end

            raw = redis.get(state_key(room_id))
            next :missing unless raw

            state = JSON.parse(raw)
            result = yield state
            redis.set(state_key(room_id), JSON.generate(state), ex: STATE_TTL)
            result
          end
        end
      rescue JSON::ParserError
        nil
      end

      def release_lease(room_id, owner)
        if memory_adapter?
          return MEMORY_MUTEX.synchronize do
            lease = MEMORY_LEASES[room_id]
            MEMORY_LEASES.delete(room_id) if lease && lease[:owner] == owner
          end
        end

        with_client do |redis|
          redis.eval(RELEASE_SCRIPT, keys: [lease_key(room_id)], argv: [owner])
        end
      rescue UnavailableError
        nil
      end

      private

      # В разработке одиночная игра по умолчанию не требует отдельный Redis-процесс.
      # Память доступна только текущему Rails-процессу и очищается после его перезапуска.
      def memory_adapter?
        default_adapter = Rails.env.development? || Rails.env.test? ? "memory" : "redis"
        adapter = ENV.fetch("GAME_STORE_ADAPTER", default_adapter)
        return true if adapter == "memory"
        return false if adapter == "redis"

        raise ArgumentError, "GAME_STORE_ADAPTER должен быть memory или redis"
      end

      def with_memory_room_state(room_id, owner)
        with_memory_lock(room_lock_key(room_id)) do
          next :lease_lost if owner && !renew_memory_lease(room_id, owner)

          # Тик меняет отдельную копию, не блокируя чтение предыдущего снапшота.
          # После расчёта ссылка подменяется атомарно — читатели всегда видят целое состояние.
          state = MEMORY_MUTEX.synchronize { duplicate_state(MEMORY_ROOMS[room_id]) }
          next :missing unless state

          result = yield state
          MEMORY_MUTEX.synchronize { MEMORY_ROOMS[room_id] = state }
          result
        end
      end

      def with_memory_lock(key)
        lock = MEMORY_MUTEX.synchronize { MEMORY_LOCKS[key] ||= Mutex.new }
        lock.synchronize { yield }
      end

      def memory_lease_owner(room_id)
        now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        MEMORY_MUTEX.synchronize do
          lease = MEMORY_LEASES[room_id]
          if lease && lease[:expires_at] > now
            lease[:owner]
          else
            MEMORY_LEASES.delete(room_id)
            nil
          end
        end
      end

      def renew_memory_lease(room_id, owner)
        now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        MEMORY_MUTEX.synchronize do
          lease = MEMORY_LEASES[room_id]
          return false if lease && lease[:expires_at] > now && lease[:owner] != owner

          MEMORY_LEASES[room_id] = { owner: owner, expires_at: now + LEASE_TTL }
          true
        end
      end

      def duplicate_state(state)
        state && JSON.parse(JSON.generate(state))
      end

      def with_client(&block)
        redis_pool.with(&block)
      rescue Redis::BaseError, ConnectionPool::TimeoutError => error
        raise UnavailableError, error.message
      end

      def redis_pool
        POOL_MUTEX.synchronize do
          @redis_pool ||= ConnectionPool.new(size: Integer(ENV.fetch("GAME_REDIS_POOL_SIZE", "10")), timeout: 1) do
            Redis.new(url: ENV.fetch("GAME_REDIS_URL", "redis://127.0.0.1:6379/1"))
          end
        end
      end

      def with_distributed_lock(redis, key, busy_value: nil)
        token = SecureRandom.hex(16)
        acquired = false

        LOCK_ATTEMPTS.times do
          acquired = redis.set(key, token, nx: true, ex: LOCK_TTL)
          break if acquired

          sleep(LOCK_PAUSE)
        end

        return busy_value unless acquired

        yield
      ensure
        if acquired
          begin
            redis.eval(RELEASE_SCRIPT, keys: [key], argv: [token])
          rescue Redis::BaseError => error
            Rails.logger.warn("Не удалось освободить Redis-lock: #{error.class}")
          end
        end
      end

      def renew_lease(redis, room_id, owner)
        redis.eval(RENEW_LEASE_SCRIPT, keys: [lease_key(room_id)], argv: [owner, LEASE_TTL]).to_i == 1
      end

      def state_key(room_id)
        "snake_io:room:#{room_id}"
      end

      def active_key(user_id)
        "snake_io:user:#{user_id}:active_room"
      end

      def lease_key(room_id)
        "snake_io:room:#{room_id}:lease"
      end

      def room_lock_key(room_id)
        "snake_io:room:#{room_id}:lock"
      end

      def user_lock_key(user_id)
        "snake_io:user:#{user_id}:room_lock"
      end
    end
  end
end
