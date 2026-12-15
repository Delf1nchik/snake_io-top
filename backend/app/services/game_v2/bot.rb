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
    REACTION_TICKS = {
      cautious: 1..2, aggressor: 2..3, explorer: 2..4, gatherer: 3..5
    }.freeze
    THREAT_GRACE_TICKS = 2

    attr_reader :id, :generation, :snake, :boost, :mode, :respawn_at, :name, :color,
      :profile, :preferred_angle, :target_key, :strategy_interval, :reaction_ticks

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
      @separation_range = profile == :cautious ? 245 + id % 4 * 12 : SEPARATION_RANGE
      @avoidance *= 1.15 if profile == :cautious
      # Распределяем соседние ID по диапазону без расходования генератора арены.
      range = REACTION_TICKS.fetch(profile)
      @reaction_ticks = range.begin + (random.seed + id) % range.size
      @respawn_at = 0
    end

    def spawn(snake)
      @generation += 1
      @snake = snake
      @respawn_at = nil
      @target = nil
      @target_key = nil
      @waypoint = nil
      @route = 0
      @hunt_until = @rest_until = 0
      @attack_boost = false
      @threats = {}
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
        angle: snake.angle.round(4), length: snake.body_length.round(2), radius: snake.radius.round(3),
        mass: snake.mass.round(2), score: snake.score, boosting: snake.boosting,
        body: snake.body.map { |point| [point.x.round(1), point.y.round(1)] } }
    end

    def decide(grid, food, tick, claims = {})
      @boost = false
      if (tick + id) % strategy_interval == 0
        choose_target(grid, food, claims, tick)
      end
      separation = separate(grid)
      escape = avoid(grid, tick)
      if escape
        @mode = :escape
        snake.target_angle = escape
      elsif @target
        @mode = @strategy
        @boost = @attack_boost && snake.mass > Config::MIN_MASS + 2
        aim_at(@target, separation)
      else
        @mode = :roam
        aim_at(waypoint(tick), separation)
      end
    end

    private

    def choose_target(grid, food, claims, tick)
      head = snake.head
      previous_key = target_key
      @target = nil
      @target_key = nil
      @attack_boost = false
      return if profile == :explorer
      return if profile == :aggressor && intercept(grid, claims, previous_key, tick)

      best = Float::INFINITY
      clusters = Hash.new(0)
      if profile == :gatherer
        grid.each_food(head, @food_range) do |index|
          _, x, y, _, amount = food[index]
          next if (x - head.x)**2 + (y - head.y)**2 > @food_range**2

          clusters[x.div(120) * 32 + y.div(120)] += amount || Config::FOOD_MASS
        end
      end
      grid.each_food(head, @food_range) do |index|
        key, x, y, _, mass, source, trail = food[index]
        next if trail
        dx, dy = x - head.x, y - head.y
        turn = (Math.atan2(dy, dx) - snake.angle + Math::PI) % Snake::FULL_TURN - Math::PI
        distance = Math.hypot(dx, dy)
        next if distance > @food_range || (distance < 55 && turn.abs > 1)

        preference = 16 * (1 - Math.cos(Math.atan2(dy, dx) - preferred_angle))
        # Ценность сокращает только условную дистанцию, не штраф за толпу или поворот.
        value = Math.sqrt((mass || Config::FOOD_MASS).to_f / Config::FOOD_MASS)
        if profile == :gatherer
          # Суммируем ценность участка один раз за решение, без попарного обхода еды.
          nearby = clusters[x.div(120) * 32 + y.div(120)] - (mass || Config::FOOD_MASS)
          value *= 1 + [nearby / (12.0 + id), 1.6].min
          value *= 2.4 if source
        end
        cost = distance / value + turn.abs * @turn_cost + preference + claim_cost(key, previous_key, claims)
        next if cost >= best

        crowd = density(grid, x, y)
        next if profile == :cautious && crowd.positive?
        cost += @crowd_cost * crowd
        next unless cost < best

        best = cost
        @strategy = :feed
        @target = [x, y]
        @target_key = key
      end
    end

    def intercept(grid, claims, previous, tick)
      return false if tick < @rest_until
      if previous.is_a?(Snake) && tick >= @hunt_until
        @rest_until = tick + 18 + id
        return false
      end

      head = snake.head
      best = Float::INFINITY
      range = 420 + 100 * @aggression
      grid.each_head(head.x, head.y, range) do |other|
        next if other == snake || !other.alive?
        point = other.head
        distance = Math.hypot(point.x - head.x, point.y - head.y)
        next unless distance.between?(55, range)
        next if Math.cos(other.angle - snake.angle) < -0.65

        # Выходим поперёк курса с индивидуальной погрешностью упреждения.
        # При погоне сзади обходим тело сбоку, пока не выйдем вперёд.
        fx, fy = Math.cos(other.angle), Math.sin(other.angle)
        along = (head.x - point.x) * fx + (head.y - point.y) * fy
        side = (head.y - point.y) * fx - (head.x - point.x) * fy
        lead = (distance * 0.8).clamp(115, 225) * @aggression
        flank = side.abs < 5 ? @turn_bias : side <=> 0
        offset = along < -15 ? flank * 90 : -flank * 40
        x = point.x + fx * lead - fy * offset
        y = point.y + fy * lead + fx * offset
        next unless x.between?(100, Config::MAP_WIDTH - 100) && y.between?(100, Config::MAP_HEIGHT - 100)

        facing = Math.cos(Math.atan2(y - head.y, x - head.x) - snake.angle)
        next if facing < -0.25
        cost = distance + (1 - facing) * 80 + claim_cost(other, previous, claims)
        cost -= 400 if previous == other
        next unless cost < best

        best = cost
        @attack_boost = facing > 0.82 && distance > 105 && !other.boosting
        @strategy = :intercept
        @target = [x, y]
        @target_key = other
      end
      @hunt_until = tick + 40 + id % 5 * 8 if @target && previous != target_key
      !!@target
    end

    def claim_cost(key, previous_key, claims)
      # Снимок целей берётся до решений тика. Собственный выбор даёт
      # небольшой запас, чтобы близкие по оценке цели не менялись туда-сюда.
      own = key == previous_key
      [claims.fetch(key, 0) - (own ? 1 : 0), 0].max * SHARED_TARGET_COST - (own ? 24 : 0)
    end

    def density(grid, x, y)
      count = 0
      radius = profile == :cautious ? 190 : 100
      grid.each_head(x, y, radius) do |other|
        next if other == snake

        head = other.head
        count += 1 if (head.x - x)**2 + (head.y - y)**2 < radius**2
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
        if profile == :explorer
          @route += 1
          heading = preferred_angle + @route * @turn_bias * (1.3 + id % 3 * 0.31)
          @waypoint_until = tick + 72 + id % 3 * 15
          return @waypoint = [(head.x + Math.cos(heading) * 780).clamp(180, Config::MAP_WIDTH - 180),
            (head.y + Math.sin(heading) * 780).clamp(180, Config::MAP_HEIGHT - 180)]
        end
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
      grid.each_head(head.x, head.y, @separation_range) do |other|
        next if other == snake

        dx, dy = other.head.x - head.x, other.head.y - head.y
        distance = Math.hypot(dx, dy)
        next unless distance.positive? && distance < @separation_range

        side = (dy * fx - dx * fy) / distance
        # При курсе точно в хвост выбираем устойчивую сторону обгона.
        side = -@turn_bias * 0.5 if side.abs < 0.1 && dx * fx + dy * fy > 0
        pressure -= side * (1 - distance / @separation_range)
      end
      # Фильтр подавляет скачки при пересечении границы соседства.
      desired = (pressure * @separation_weight).clamp(-0.45, 0.45)
      @separation += (desired - @separation) * 0.18
    end

    def avoid(grid, tick)
      @threats.delete_if { |_, observation| tick - observation[1] > THREAT_GRACE_TICKS + 1 } unless @threats.empty?
      head = snake.head
      fx, fy = Math.cos(snake.angle), Math.sin(snake.angle)
      limit = (snake.boosting ? 110 : 75) * @avoidance
      x = head.x + fx * limit
      y = head.y + fy * limit
      margin = 32 + snake.radius - Config::BODY_RADIUS
      if !x.between?(margin, Config::MAP_WIDTH - margin) || !y.between?(margin, Config::MAP_HEIGHT - margin)
        return Math.atan2(Config::MAP_HEIGHT / 2 - head.y, Config::MAP_WIDTH / 2 - head.x)
      end

      # Встречная голова сближается быстрее бокового препятствия.
      # Для тела вдоль текущего курса заранее начинаем отсчёт реакции.
      horizon = 215 * @avoidance
      body_limit = profile == :explorer ? 76 : 85
      forward_limit = (snake.boosting ? 170 : 145) * @avoidance
      extra = snake.radius + Config::MAX_RADIUS - 2 * Config::BODY_RADIUS
      closest = horizon
      escape = nil
      grid.each_point(head, Math.hypot(horizon + extra, 65 * @avoidance + extra)) do |other, point|
        next if other == snake

        dx, dy = point.x - head.x, point.y - head.y
        # Сохраняем дистанции реакции от края тел при любой толщине.
        padding = snake.radius + other.radius - 2 * Config::BODY_RADIUS
        forward = dx * fx + dy * fy
        next unless forward.between?(0, horizon + padding)

        ahead = forward - padding

        side = dy * fx - dx * fy
        is_head = point.equal?(other.head)
        relative_angle = other.angle - snake.angle if is_head
        opposing = is_head && Math.cos(relative_angle) < -0.25
        on_course = !is_head && ahead <= forward_limit && side.abs <= snake.radius + other.radius + 5
        nearby = ahead <= (opposing ? horizon : body_limit * @avoidance) &&
          side.abs <= (opposing ? 65 : 43) * @avoidance + padding
        next unless on_course || nearby

        # Голова и все сегменты одной змеи составляют одну угрозу. Краткое
        # исчезновение из коридора не запускает ожидание заново.
        observation = (@threats[other] ||= [tick + reaction_ticks, tick])
        observation[1] = tick
        next if tick < observation[0] || ahead > closest

        closest = ahead
        # При выборе стороны учитываем, куда движется встречная голова.
        predicted_side = is_head ? side + Math.sin(relative_angle) * 26 : side
        escape = snake.angle + (predicted_side < 0 ? 1.4 : -1.4)
        @boost = side.abs > 30 && ahead < 50 && snake.mass > Config::MIN_MASS + 1
      end
      escape
    end
  end
end
