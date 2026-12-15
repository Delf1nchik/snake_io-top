require_relative "collisions"
require_relative "bot"
require_relative "neighborhood"

module GameV2
  class Arena
    attr_reader :snake, :snakes, :tick, :food, :bots, :ai_seconds

    def initialize(random: Random.new, food_count: Config::FOOD_COUNT, snakes: [], bot_count: 0)
      @snakes = snakes.dup
      @snake = @snakes.first || add_snake
      @tick = 0
      @ai_seconds = 0
      @random = random
      @food_id = 0
      @food = Array.new(food_count) { spawn_food }
      @death_food = {}
      @trails = {}
      @bots = Array.new(bot_count) { |i| Bot.new(i + 1, random) }
      @controllers = {}
      respawn
    end

    def score
      snake.score
    end

    def add_snake
      length = (Config::INITIAL_LENGTH - 1) * Config::SEGMENT_SPACING
      center = [Config::MAP_WIDTH / 2.0, Config::MAP_HEIGHT / 2.0]
      x, y = center
      unless safe_spawn?(x, y, length)
        margin = 3 * Config::BODY_RADIUS
        stride = 2 * Config::BODY_RADIUS + Config::SEGMENT_SPACING
        x, y = (margin..Config::MAP_HEIGHT - margin).step(stride).lazy.flat_map do |row|
          (length + margin..Config::MAP_WIDTH - margin).step(stride).lazy.map { |col| [col, row] }
        end.find { |col, row| safe_spawn?(col, row, length) }
      end
      raise "No safe spawn available" unless x && y

      Snake.new(x: x, y: y).tap { |entrant| snakes << entrant }
    end

    def step!(boost: false)
      return unless snake.alive?

      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      respawn
      # Стабильный порядок разрешает равные цели независимо от порядка массива.
      living = snakes.select(&:alive?).sort_by { |s| @controllers[s]&.id || 0 }
      expire_drops
      expire_trails
      grid = Neighborhood.new(food, living)
      claims = Hash.new(0)
      bots.each { |bot| claims[bot.target_key] += 1 if bot.snake&.alive? && bot.target_key }
      bots.each { |bot| bot.decide(grid, food, tick, claims) if bot.snake&.alive? }
      @ai_seconds = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      if living.one?
        entrant = living.first
        x, y = entrant.head.to_a
        entrant.step!(boost: boost && entrant.equal?(snake))
        if Collisions.outside?(entrant.head, entrant.radius)
          kill(entrant, :wall)
        else
          collect_food(entrant, x, y, grid)
        end
      elsif living.any?
        previous = living.to_h { |entrant| [entrant, entrant.body.map(&:to_a)] }
        living.each do |entrant|
          accelerating = entrant.equal?(snake) ? boost : @controllers[entrant]&.boost
          entrant.step!(boost: !!accelerating)
        end
        deaths = Collisions.new(previous).resolve(&:credit_kill!)
        living.each { |entrant| collect_food(entrant, *previous.fetch(entrant).first, grid) unless deaths.key?(entrant) }
        living.each { |entrant| kill(entrant, deaths[entrant]) if deaths[entrant] }
      end
      living.each { |entrant| leave_trail(entrant) if entrant.release_trail? }
      expire_trails if @trails.size > Config::MAX_TRAIL
      food.compact!
      @tick += 1
    end

    private

    def respawn
      due = bots.select { |bot| bot.respawn_at && tick >= bot.respawn_at }
      due.sort_by!(&:id) if due.size > 1
      due.each do |bot|
        length = (Config::INITIAL_LENGTH - 1) * Config::SEGMENT_SPACING
        bot.defer(tick + Config::STRATEGY_TICKS)
        24.times do
          x = @random.rand((length + 150)..(Config::MAP_WIDTH - 180))
          y = @random.rand(150..(Config::MAP_HEIGHT - 150))
          angle = bot.preferred_angle
          next unless safe_spawn?(x, y, length, 110, angle)

          entrant = Snake.new(x: x, y: y, angle: angle)
          bot.spawn(entrant)
          snakes << entrant
          @controllers[entrant] = bot
          break
        end
      end
    end

    def spawn_food
      draw = @random.rand(Config::FOOD_WEIGHT)
      _, mass, radius = Config::FOOD_TYPES.find { |weight,| (draw -= weight).negative? }
      margin = radius.ceil
      [@food_id += 1, @random.rand(margin..Config::MAP_WIDTH - margin),
        @random.rand(margin..Config::MAP_HEIGHT - margin), radius, mass]
    end

    def safe_spawn?(x, y, length, clearance = 2 * Config::BODY_RADIUS + Config::SEGMENT_SPACING / 2, angle = 0)
      # Проверяем расстояние до всего начального тела с учётом курса.
      dx, dy = Math.cos(angle), Math.sin(angle)
      snakes.none? do |entrant|
        squared_clearance = (clearance + entrant.radius - Config::BODY_RADIUS)**2
        entrant.alive? && entrant.body.any? do |point|
          px, py = point.x - x, point.y - y
          along = (px * dx + py * dy).clamp(-length, 0)
          (px - along * dx)**2 + (py - along * dy)**2 <= squared_clearance
        end
      end
    end

    def kill(entrant, reason)
      entrant.die!(reason)
      if (bot = @controllers.delete(entrant))
        bot.defer(tick + 1 + Config::RESPAWN_TICKS)
        snakes.delete(entrant)
      end
      budget = (entrant.mass * Config::DEATH_FOOD_FRACTION).floor
      return if budget.zero?

      # Длина ломаной учитывает изгибы и неполный сегмент на конце хвоста.
      body = entrant.body
      lengths = body.each_cons(2).map { |a, b| Math.hypot(b.x - a.x, b.y - a.y) }
      length = lengths.sum
      count = (length.fdiv(Config::DEATH_DROP_SPACING).ceil + 1).clamp(1, Config::MAX_DEATH_FOOD_PER_SNAKE)
      points = [(budget.fdiv(Config::DEATH_MASS_PER_POINT)).round, 1].max
      expiry = tick + 1 + Config::DEATH_FOOD_TTL
      expires_ms = expiry * 1000 / Config::TICK_HZ
      radius = Config::DEATH_FOOD_RADIUS
      edge = 0
      traversed = 0.0
      count.times do |index|
        distance = count == 1 ? 0 : length * index / (count - 1)
        while edge < lengths.size - 1 && traversed + lengths[edge] < distance
          traversed += lengths[edge]
          edge += 1
        end
        a = body[edge]
        b = body[edge + 1] || a
        span = lengths[edge]
        ratio = span&.positive? ? ((distance - traversed) / span).clamp(0, 1) : 0
        x = a.x + (b.x - a.x) * ratio
        y = a.y + (b.y - a.y) * ratio
        id = @food_id += 1
        # Более плотная цепочка сохраняет прежний бюджет очков и массы.
        score = (index + 1) * points / count - index * points / count
        mass = ((index + 1) * budget * 100 / count - index * budget * 100 / count) / 100.0
        @death_food[id] = [expiry, score]
        food << [id, x.round.clamp(radius, Config::MAP_WIDTH - radius),
          y.round.clamp(radius, Config::MAP_HEIGHT - radius),
          radius, mass, bot ? bot.color : "player", nil, expires_ms]
      end
      expire_drops if @death_food.size > Config::MAX_DEATH_FOOD
    end

    def expire_drops
      return if @death_food.empty?

      # При переполнении освобождаем ровно столько мест, сколько нужно.
      # Хеш хранит порядок появления, а удаление при подборе его не меняет.
      removed = false
      while (oldest = @death_food.first)
        expiry, = oldest.last
        break if @death_food.size <= Config::MAX_DEATH_FOOD && expiry > tick + 1

        @death_food.shift
        removed = true
      end
      food.delete_if { |item| item && item[5] && !item[6] && !@death_food.key?(item.first) } if removed
    end

    def leave_trail(entrant)
      tail = entrant.body.last
      previous = entrant.body[-2]
      angle = Math.atan2(tail.y - previous.y, tail.x - previous.x)
      offset = entrant.radius + Config::TRAIL_RADIUS
      radius = Config::TRAIL_RADIUS
      x = (tail.x + Math.cos(angle) * offset).round.clamp(radius, Config::MAP_WIDTH - radius)
      y = (tail.y + Math.sin(angle) * offset).round.clamp(radius, Config::MAP_HEIGHT - radius)
      id = @food_id += 1
      @trails[id] = [tick + 1 + Config::TRAIL_TTL, entrant]
      food << [id, x, y, radius, Config::TRAIL_MASS, @controllers[entrant]&.color || "player", 1]
    end

    def expire_trails
      removed = false
      while (first = @trails.first)
        break if @trails.size <= Config::MAX_TRAIL && first.last.first > tick

        @trails.shift
        removed = true
      end
      food.delete_if { |item| item && item[6] && !@trails.key?(item.first) } if removed
    end

    def collect_food(entrant, x, y, grid)
      dx, dy = entrant.head.x - x, entrant.head.y - y
      distance_squared = dx * dx + dy * dy
      grid.each_food(entrant.head, entrant.radius + Config::MAX_FOOD_RADIUS + Snake::STEP_DISTANCE * Config::BOOST_MULTIPLIER) do |index|
        next unless food[index]

        id, fx, fy, radius, mass = food[index]
        radius_squared = (entrant.radius + radius)**2
        # Проверяем весь путь головы за тик, включая движение с ускорением.
        t = (((fx - x) * dx + (fy - y) * dy) / distance_squared).clamp(0, 1)
        next if (fx - x - t * dx)**2 + (fy - y - t * dy)**2 > radius_squared

        if (trail = @trails[id])
          next if trail.last.equal?(entrant)

          entrant.eat!(mass, points: 0)
          @trails.delete(id)
          food[index] = nil
          next
        end
        drop = @death_food.delete(id)
        entrant.eat!(mass, points: drop ? drop.last : Config::FOOD_SCORE)
        food[index] = drop ? nil : spawn_food
      end
    end
  end
end
