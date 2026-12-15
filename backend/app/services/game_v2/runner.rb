require "json"
require "time"
require_relative "arena"
require_relative "scheduler"
require_relative "redis_store"

module GameV2
  class Runner
    METRICS_SECONDS = 10

    def initialize(store: RedisStore.new, scheduler: Scheduler.new, output: $stdout)
      @store = store
      @scheduler = scheduler
      @output = output
      @token = SecureRandom.uuid
      @arenas = {}
    end

    def run
      acquired = @store.acquire(@token)
      return false unless acquired

      report_started = monotonic
      previous_skips = 0
      durations = []
      lateness = []
      parts = { redis: [], physics: [], ai: [], json: [], compute: [] }
      @scheduler.run do
        if block_given? && yield
          @scheduler.stop
          next
        end

        started = monotonic
        tick!(parts)
        now = monotonic
        durations << (now - started) * 1000
        lateness << @scheduler.lateness_ns / 1_000_000.0
        elapsed = now - report_started
        next if elapsed < METRICS_SECONDS

        skips = @scheduler.skipped_steps
        @output.puts JSON.generate(event: "game_v2_metrics", seconds: elapsed, steps: durations.size,
          hz: durations.size / elapsed, rooms: @arenas.size, step_ms: percentiles(durations),
          parts_ms: parts.transform_values { |samples| percentiles(samples) },
          lateness_ms: percentiles(lateness), skipped_steps: skips - previous_skips)
        parts.each_value(&:clear)
        report_started = now
        previous_skips = skips
        durations.clear
        lateness.clear
      end
      true
    ensure
      if acquired
        begin
          @store.release(@token)
        rescue Redis::BaseError
          # Если Redis недоступен при остановке, аренда истечёт сама.
        end
      end
    end

    private

    def tick!(parts)
      started = monotonic
      rooms = @store.rooms(@token)
      read_time = monotonic - started
      physics = 0.0
      ai = 0.0
      json = 0.0
      live = {}
      snapshots = rooms.map do |id, angle, sequence, boost|
        before_step = monotonic
        arena = live[id] = @arenas[id] || Arena.new(bot_count: Config::BOT_COUNT)
        arena.snake.target_angle = Float(angle)
        arena.step!(boost: boost == 1)
        before_json = monotonic
        ai += arena.ai_seconds
        physics += before_json - before_step - arena.ai_seconds
        body = arena.snake.body.map { |point| [point.x.round(2), point.y.round(2)] }
        result = unless arena.snake.alive?
          { game_uid: id, game_version: 2, score: arena.score, kills: arena.snake.kills,
            max_mass: arena.snake.max_mass.to_i, played_at: Time.now.utc.iso8601(3) }
        end
        snapshot = JSON.generate(room_id: id, tick: arena.tick, bots: arena.bots.filter_map(&:snapshot),
          time_ms: arena.tick * Scheduler::STEP_NS / 1_000_000, ack_sequence: Integer(sequence),
          width: Config::MAP_WIDTH, height: Config::MAP_HEIGHT,
          food: arena.food, food_radius: Config::FOOD_RADIUS, score: arena.score,
          death_reason: arena.snake.death_reason, tail_growth_rate: Config::TAIL_GROWTH_PER_SECOND,
          result: result,
          boost_multiplier: Config::BOOST_MULTIPLIER, min_mass: Config::MIN_MASS,
          boost_cost: Config::BOOST_MASS_PER_SECOND, max_segments: Config::MAX_SEGMENTS,
          segment_spacing: Config::SEGMENT_SPACING,
          snake: { angle: arena.snake.angle, radius: arena.snake.radius, body: body,
            mass: arena.snake.mass.round(3), boosting: arena.snake.boosting, length: arena.snake.body_length })
        json += monotonic - before_json
        [id, arena.tick, snapshot, !arena.snake.alive?, result]
      end
      before_publish = monotonic
      @store.publish(@token, snapshots) unless snapshots.empty?
      parts[:redis] << (read_time + monotonic - before_publish) * 1000
      parts[:physics] << physics * 1000
      parts[:ai] << ai * 1000
      parts[:compute] << (physics + ai + json) * 1000
      parts[:json] << json * 1000
      @arenas = live
    end

    def monotonic
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end

    def percentiles(values)
      sorted = values.sort
      [50, 95, 99].to_h do |percentile|
        [:"p#{percentile}", sorted[(sorted.size * percentile / 100.0).ceil - 1].round(3)]
      end
    end
  end
end
