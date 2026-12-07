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
        with_client do |redis|
          redis.multi do |transaction|
            transaction.set(state_key(room_id), JSON.generate(state), ex: STATE_TTL)
            transaction.set(active_key(user_id), room_id, ex: STATE_TTL)
          end
        end
      end

      def read_room(room_id)
        with_client do |redis|
          raw = redis.get(state_key(room_id))
          raw && JSON.parse(raw)
        end
      rescue JSON::ParserError
        nil
      end

      def active_room_id(user_id)
        with_client { |redis| redis.get(active_key(user_id)) }
      end

      def lease_owner(room_id)
        with_client { |redis| redis.get(lease_key(room_id)) }
      end

      def with_user_lock(user_id, &block)
        with_client do |redis|
          with_distributed_lock(redis, user_lock_key(user_id), &block)
        end
      end

      # Все изменения комнаты сериализуются Redis-lock'ом, поэтому ввод игрока не затирается тиком.
      def with_room_state(room_id, lease_owner: nil)
        with_client do |redis|
          with_distributed_lock(redis, room_lock_key(room_id)) do
            if lease_owner && !renew_lease(redis, room_id, lease_owner)
              next nil
            end

            raw = redis.get(state_key(room_id))
            next nil unless raw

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
        with_client do |redis|
          redis.eval(RELEASE_SCRIPT, keys: [lease_key(room_id)], argv: [owner])
        end
      rescue UnavailableError
        nil
      end

      private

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

      def with_distributed_lock(redis, key)
        token = SecureRandom.hex(16)
        acquired = false

        LOCK_ATTEMPTS.times do
          acquired = redis.set(key, token, nx: true, ex: LOCK_TTL)
          break if acquired

          sleep(LOCK_PAUSE)
        end

        return nil unless acquired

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
