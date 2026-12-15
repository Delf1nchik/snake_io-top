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
      grid = Neighborhood.new(food, living)
      claims = Hash.new(0)
      bots.each { |bot| claims[bot.target_key] += 1 if bot.snake&.alive? && bot.target_key }
      bots.each { |bot| bot.decide(grid, food, tick, claims) if bot.snake&.alive? }
      @ai_seconds = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      if living.one?
        entrant = living.first
        x, y = entrant.head.to_a
        entrant.step!(boost: boost && entrant.equal?(snake))
        if Collisions.outside?(entrant.head)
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
      squared_clearance = clearance**2
      snakes.none? do |entrant|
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

      # Делим целый бюджет без округления вверх. Остаток распределяем по одной единице.
      count = (budget.to_f / Config::DEATH_PORTION).round.clamp(1, Config::MAX_DEATH_FOOD)
      portion, remainder = budget.divmod(count)
      radius = Config::DEATH_FOOD_RADIUS
      count.times do |index|
        # Центры равных участков тела, включая коротких змей с одной частицей.
        point = entrant.body[(2 * index + 1) * entrant.body.size / (2 * count)]
        id = @food_id += 1
        @death_food[id] = tick + 1 + Config::DEATH_FOOD_TTL
        food << [id, point.x.round.clamp(radius, Config::MAP_WIDTH - radius),
          point.y.round.clamp(radius, Config::MAP_HEIGHT - radius),
          radius, portion + (index < remainder ? 1 : 0), bot ? bot.color : "player"]
      end
      expire_drops if @death_food.size > Config::MAX_DEATH_FOOD
    end

    def expire_drops
      return if @death_food.empty?

      # Порядок вставки совпадает с порядком истечения срока жизни.
      removed = false
      while @death_food.size > Config::MAX_DEATH_FOOD || (!@death_food.empty? && @death_food.first.last <= tick)
        @death_food.shift
        removed = true
      end
      food.delete_if { |item| item && item[5] && !@death_food.key?(item.first) } if removed
    end

    def collect_food(entrant, x, y, grid)
      dx, dy = entrant.head.x - x, entrant.head.y - y
      distance_squared = dx * dx + dy * dy
      grid.each_food(entrant.head, Config::BODY_RADIUS + Config::MAX_FOOD_RADIUS + Snake::STEP_DISTANCE * Config::BOOST_MULTIPLIER) do |index|
        next unless food[index]

        id, fx, fy, radius, mass = food[index]
        radius_squared = (Config::BODY_RADIUS + radius)**2
        # Проверяем весь путь головы за тик, включая движение с ускорением.
        t = (((fx - x) * dx + (fy - y) * dy) / distance_squared).clamp(0, 1)
        next if (fx - x - t * dx)**2 + (fy - y - t * dy)**2 > radius_squared

        entrant.eat!(mass)
        food[index] = @death_food.delete(id) ? nil : spawn_food
      end
    end
  end
end
