require "redis"
require "securerandom"
require "digest/sha1"
require "zlib"
require "json"
require_relative "config"
require_relative "local_redis_connection"
require "uri"

module GameV2
  class RedisStore
    class LeaseLost < StandardError; end

    MAX_SEQUENCE = (2**53) - 1
    ROOM_ID = /\A[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\z/
    SCRIPT = File.read(File.join(__dir__, "redis_store.lua")).freeze
    SCRIPT_SHA = Digest::SHA1.hexdigest(SCRIPT)
    COMPRESS_FROM = 4096
    COMPRESSION_LEVEL = 3
    COMPRESSED = "Z1".b.freeze

    def self.shared
      @shared ||= new
    end

    def self.connection(url = ENV.fetch("GAME_V2_REDIS_URL", "redis://127.0.0.1:6379/0"))
      uri = URI.parse(url)
      local = uri.scheme == "redis" && %w[localhost 127.0.0.1 ::1].include?(uri.hostname)
      driver = LocalRedisConnection if Gem.win_platform? && local
      Redis.new(url: url, driver: driver, timeout: 1, reconnect_attempts: 0)
    end

    def initialize(redis: RedisStore.connection, prefix: "game_v2:", room_ttl: 120, lease_ttl: 5)
      @redis = redis
      @prefix = prefix
      @room_ttl = room_ttl
      @lease_ttl = lease_ttl
    end

    def start(user_id)
      execute("start", user_id, SecureRandom.uuid)
    end

    def stream(id)
      "#{@prefix}stream:#{id}"
    end

    def input(user_id, room_id, angle, sequence, boost: false)
      execute("input", user_id, room_id, angle, sequence, boost ? Config::BOOST_TIMEOUT_MS : 0).first
    end

    def state(user_id, room_id, after_tick)
      response = execute("state", user_id, room_id, after_tick)
      payload = response[1]
      if payload&.start_with?(COMPRESSED)
        response[1] = Zlib::Inflate.inflate(payload.byteslice(COMPRESSED.bytesize..)).force_encoding("UTF-8")
      end
      response
    end

    def leave(user_id, room_id)
      execute("leave", user_id, room_id).first
    end

    def acquire(token)
      @redis.set("#{@prefix}runner", token, nx: true, ex: @lease_ttl)
    end

    def release(token)
      execute("release", token)
    end

    def rooms(token)
      result = execute("rooms", token)
      raise LeaseLost if result.nil?

      result
    end

    def publish(token, snapshots)
      fields = snapshots.flat_map do |id, tick, snapshot, finished, match_result|
        # На Windows с Redis в WSL крупная запись добавляла 30–45 мс.
        # Один сжатый JSON используется для восстановления и для Pub/Sub.
        payload = snapshot.bytesize >= COMPRESS_FROM ? COMPRESSED + Zlib::Deflate.deflate(snapshot, COMPRESSION_LEVEL) : snapshot
        [id, tick, payload, finished ? 1 : 0, match_result ? JSON.generate(match_result) : ""]
      end
      result = execute("publish", token, cable_prefix, *fields)
      raise LeaseLost if result.nil?
    end

    def each_pending_result
      @redis.hscan_each(results_key) do |id, entry|
        owner, result = JSON.parse(entry)
        yield id, owner, result
      end
    end

    def pending_result?(user_id, id)
      entry = @redis.hget(results_key, id)
      entry && JSON.parse(entry).first == user_id.to_s
    end

    def acknowledge_result(id)
      # Уведомляем только после успешной транзакции. При повторе клиент
      # получит тот же итог, а уникальный game_uid защищает награды.
      @redis.publish("#{cable_prefix}:#{stream(id)}", "saved")
      @redis.hdel(results_key, id)
    end

    private

    # Runner запускается без Rails. Префикс должен совпадать с cable.yml.
    def cable_prefix
      @cable_prefix ||= ENV.fetch("CABLE_CHANNEL_PREFIX") { "backend_#{ENV.fetch("RAILS_ENV", "development")}" }
    end

    def results_key
      "#{@prefix}results"
    end

    def execute(operation, *arguments)
      keys = ["#{@prefix}runner", "#{@prefix}active"]
      argv = [operation, @prefix, @room_ttl, @lease_ttl, *arguments]
      @redis.evalsha(SCRIPT_SHA, keys: keys, argv: argv)
    rescue Redis::CommandError => error
      raise unless error.message.start_with?("NOSCRIPT")

      @redis.eval(SCRIPT, keys: keys, argv: argv)
    end
  end
end
