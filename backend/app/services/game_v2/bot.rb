require_relative "snake"
require_relative "cosmetics"

module GameV2
  class Bot
    NAMES = %w[Иней Клён Мята Альт Луна Гром Луч Бриз Ирис Лучик Кит Гранат Искра Плутон Слива Маяк Фокс Скат Шмель Яшма].freeze
    COLORS = %w[#ff8c76 #7ec5ff #c396ff #ffd35b #ff98cc #78d7e5 #ffad63 #a2aeff].freeze
    PROFILES = [:gatherer] * 8 + [:aggressor] * 5 + [:cautious] * 4 + [:explorer] * 3
    PROFILES.freeze
    # Радиус поиска еды, цена скученности, вес разделения и запас при уклонении.
    TRAITS = {
      gatherer: [480, 26, 0.75, 1.0].freeze,
      aggressor: [390, 14, 0.50, 0.95].freeze,
      cautious: [420, 58, 1.15, 1.25].freeze,
      explorer: [115, 36, 0.95, 1.05].freeze
    }.freeze
    SEPARATION_RANGE = 150.0
    SHARED_TARGET_COST = 125

    attr_reader :id, :generation, :snake, :boost, :mode, :respawn_at, :name, :color,
      :profile, :preferred_angle, :target_key, :strategy_interval

    def initialize(id, random)
      @id = id
      @name = NAMES.fetch(id - 1)
      @color = COLORS[(id - 1) % COLORS.length]
      if id.odd?
        @skin, _, @color = Cosmetics::PATTERNS[(id / 2) % Cosmetics::PATTERNS.length]
      end
      @generation = 0
      @profile = PROFILES.fetch(id - 1)
      @food_range, @crowd_cost, @separation_weight, @avoidance = TRAITS.fetch(profile)
      @aggression = profile == :aggressor ? 0.7 + random.rand * 0.3 : 0
      @turn_cost = 20 + random.rand * 50
      @preferred_angle = (id * 2.39996323 + random.rand * 0.6) % Snake::FULL_TURN
      @turn_bias = id.even? ? -1 : 1
      @strategy_interval = 3 + id % 6
      @wander_ticks = 64 + id * 3
      @respawn_at = 0
    end

    def spawn(snake)
      @generation += 1
      @snake = snake
      @respawn_at = nil
      @target = nil
      @target_key = nil
      @waypoint = nil
      @separation = 0.0
      @boost = false
      @mode = :cruise
    end

    def defer(tick)
      @respawn_at = tick
    end

    def snapshot
      return unless snake&.alive?

      { id: id, generation: generation, name: name, role: profile, color: color, skin: @skin,
        angle: snake.angle.round(4), length: snake.body_length.round(2),
        mass: snake.mass.round(2), score: snake.score, boosting: snake.boosting,
        body: snake.body.map { |point| [point.x.round(1), point.y.round(1)] } }
    end

    def decide(grid, food, tick, claims = {})
      @boost = false
      if (tick + id) % strategy_interval == 0
        choose_target(grid, food, claims)
      end
      separation = separate(grid)
      escape = avoid(grid)
      if escape
        @mode = :escape
        snake.target_angle = escape
      elsif @target
        @mode = @strategy
        aim_at(@target, separation)
      else
        @mode = :roam
        aim_at(waypoint(tick), separation)
      end
    end

    private

    def choose_target(grid, food, claims)
      head = snake.head
      previous_key = target_key
      @target = nil
      @target_key = nil
      best = Float::INFINITY
      food_distance = Float::INFINITY
      grid.each_food(head, @food_range) do |index|
        key, x, y, _, mass, source = food[index]
        dx, dy = x - head.x, y - head.y
        turn = (Math.atan2(dy, dx) - snake.angle + Math::PI) % Snake::FULL_TURN - Math::PI
        distance = Math.hypot(dx, dy)
        next if distance > @food_range || (distance < 55 && turn.abs > 1)

        preference = 16 * (1 - Math.cos(Math.atan2(dy, dx) - preferred_angle))
        # Ценность сокращает только условную дистанцию, не штраф за толпу или поворот.
        value = Math.sqrt((mass || Config::FOOD_MASS).to_f / Config::FOOD_MASS)
        value *= 1.25 if source
        cost = distance / value + turn.abs * @turn_cost + preference + claim_cost(key, previous_key, claims)
        next if cost >= best

        cost += @crowd_cost * density(grid, x, y)
        next unless cost < best

        best = cost
        food_distance = distance
        @strategy = :feed
        @target = [x, y]
        @target_key = key
      end
      return if food_distance < 120 || @aggression.zero?

      # Если рядом нет удобной еды, пробуем пересечь курс соперника с запасом.
      grid.each_head(head.x, head.y, 250) do |other|
        next if other == snake
        point = other.head
        next if Math.cos(other.angle - snake.angle) < -0.5

        x = point.x + Math.cos(other.angle) * 125
        y = point.y + Math.sin(other.angle) * 125
        next unless x.between?(100, Config::MAP_WIDTH - 100) && y.between?(100, Config::MAP_HEIGHT - 100)

        distance = Math.hypot(x - head.x, y - head.y)
        next unless distance.between?(60, 110)
        next if Math.cos(Math.atan2(y - head.y, x - head.x) - snake.angle) < 0.6

        cost = (distance + @crowd_cost * density(grid, x, y) + claim_cost(other, previous_key, claims)) / @aggression
        next unless cost < best

        best = cost
        @strategy = :intercept
        @target = [x, y]
        @target_key = other
      end
    end

    def claim_cost(key, previous_key, claims)
      # Снимок целей берётся до решений тика. Собственный выбор даёт
      # небольшой запас, чтобы близкие по оценке цели не менялись туда-сюда.
      own = key == previous_key
      [claims.fetch(key, 0) - (own ? 1 : 0), 0].max * SHARED_TARGET_COST - (own ? 24 : 0)
    end

    def density(grid, x, y)
      count = 0
      grid.each_head(x, y, 100) do |other|
        next if other == snake

        head = other.head
        count += 1 if (head.x - x)**2 + (head.y - y)**2 < 100**2
      end
      count
    end

    def aim_at((x, y), separation)
      snake.target_angle = Math.atan2(y - snake.head.y, x - snake.head.x) + separation
    end

    def waypoint(tick)
      head = snake.head
      if !@waypoint || tick >= @waypoint_until || Math.hypot(@waypoint[0] - head.x, @waypoint[1] - head.y) < 70
        heading = preferred_angle + @turn_bias * (tick / @wander_ticks) * 0.75
        x = (head.x + Math.cos(heading) * 430).clamp(170, Config::MAP_WIDTH - 170)
        y = (head.y + Math.sin(heading) * 430).clamp(170, Config::MAP_HEIGHT - 170)
        @waypoint = [x, y]
        @waypoint_until = tick + @wander_ticks
      end
      @waypoint
    end

    def separate(grid)
      head = snake.head
      fx, fy = Math.cos(snake.angle), Math.sin(snake.angle)
      pressure = 0.0
      grid.each_head(head.x, head.y, SEPARATION_RANGE) do |other|
        next if other == snake

        dx, dy = other.head.x - head.x, other.head.y - head.y
        distance = Math.hypot(dx, dy)
        next unless distance.positive? && distance < SEPARATION_RANGE

        side = (dy * fx - dx * fy) / distance
        # При курсе точно в хвост выбираем устойчивую сторону обгона.
        side = -@turn_bias * 0.5 if side.abs < 0.1 && dx * fx + dy * fy > 0
        pressure -= side * (1 - distance / SEPARATION_RANGE)
      end
      # Фильтр подавляет скачки при пересечении границы соседства.
      desired = (pressure * @separation_weight).clamp(-0.45, 0.45)
      @separation += (desired - @separation) * 0.18
    end

    def avoid(grid)
      head = snake.head
      fx, fy = Math.cos(snake.angle), Math.sin(snake.angle)
      limit = (snake.boosting ? 110 : 75) * @avoidance
      x = head.x + fx * limit
      y = head.y + fy * limit
      if !x.between?(32, Config::MAP_WIDTH - 32) || !y.between?(32, Config::MAP_HEIGHT - 32)
        return Math.atan2(Config::MAP_HEIGHT / 2 - head.y, Config::MAP_WIDTH / 2 - head.x)
      end

      # Проекции на курс и поперёк курса задают коридор опасности.
      # Встречным головам оставляем больше места для манёвра.
      closest = 145 * @avoidance
      escape = nil
      grid.each_point(head, 155 * @avoidance) do |other, point|
        next if other == snake

        dx, dy = point.x - head.x, point.y - head.y
        ahead = dx * fx + dy * fy
        next unless ahead.between?(0, closest)

        side = dy * fx - dx * fy
        opposing = point.equal?(other.head) && Math.cos(other.angle - snake.angle) < -0.25
        next if ahead > (opposing ? 140 : 85) * @avoidance || side.abs > (opposing ? 65 : 43) * @avoidance

        closest = ahead
        escape = snake.angle + (side < 0 ? 1.4 : -1.4)
        @boost = side.abs > 30 && ahead < 50 && snake.mass > Config::MIN_MASS + 1
      end
      escape
    end
  end
end
