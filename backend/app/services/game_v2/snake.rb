require_relative "config"

module GameV2
  class Snake
    Point = Struct.new(:x, :y)
    TrailPoint = Struct.new(:x, :y, :distance)
    FULL_TURN = 2 * Math::PI
    STEP_DISTANCE = Config::SPEED * Config::STEP_SECONDS
    MAX_TURN = Config::MAX_TURN_RATE * Config::STEP_SECONDS
    # Для интерполяции хвоста нужна ещё одна точка за последним сегментом.
    HISTORY_SIZE = ((Config::MAX_SEGMENTS - 1) * Config::SEGMENT_SPACING / STEP_DISTANCE).ceil + 1

    attr_reader :body, :angle, :target_angle, :mass, :boosting, :body_length, :death_reason, :kills, :max_mass, :radius

    def initialize(x:, y:, angle: 0.0)
      self.target_angle = angle
      @angle = target_angle
      @mass = Config::INITIAL_MASS
      @radius = Config::BODY_RADIUS
      @trail_credit = 0.0
      @max_mass = @mass
      @kills = 0
      @boosting = false
      @distance = 0.0
      @body_length = (Config::INITIAL_LENGTH - 1) * Config::SEGMENT_SPACING
      dx = Math.cos(@angle)
      dy = Math.sin(@angle)
      @body = Array.new(Config::INITIAL_LENGTH) do |index|
        distance = index * Config::SEGMENT_SPACING
        Point.new(x - dx * distance, y - dy * distance)
      end

      # Продлеваем начальную прямую назад, как если бы змейка уже двигалась.
      @history = Array.new(HISTORY_SIZE) do |index|
        distance = index * STEP_DISTANCE
        TrailPoint.new(x - dx * distance, y - dy * distance, -distance)
      end
      @newest = 0
    end

    def head
      body.first
    end

    def target_angle=(radians)
      raise ArgumentError, "expected a finite angle" unless radians.is_a?(Numeric) && radians.real? && radians.finite?

      @target_angle = radians % FULL_TURN
    end

    def eat!(amount = Config::FOOD_MASS, points: Config::FOOD_SCORE)
      @mass = [mass + amount, Config::MAX_MASS].min
      @max_mass = [@max_mass, @mass].max
      @score = score + points
    end

    def credit_kill!
      @kills += 1
    end

    def score
      @score || 0
    end

    def alive?
      death_reason.nil?
    end

    def die!(reason)
      @death_reason ||= reason
      @boosting = false
    end

    def release_trail?
      return false unless boosting && @trail_credit + 1e-9 >= Config::TRAIL_COST

      @trail_credit -= Config::TRAIL_COST
      true
    end

    def step!(boost: false)
      return unless alive?

      # Приводим разность к [-π, π), чтобы при переходе через ноль идти по короткой дуге.
      delta = (target_angle - angle + Math::PI) % FULL_TURN - Math::PI
      @angle = (angle + delta.clamp(-MAX_TURN, MAX_TURN)) % FULL_TURN
      cost = Config::BOOST_MASS_PER_SECOND * Config::STEP_SECONDS
      @boosting = boost && mass - Config::MIN_MASS >= cost - 1e-9
      if boosting
        remaining = [mass - cost, Config::MIN_MASS].max
        @trail_credit += mass - remaining
        @mass = remaining
      end
      # На весь шаг фиксируем один радиус для стен, контактов, еды и снимка.
      # Масса, подобранная в конце шага, влияет на геометрию со следующего тика.
      limit = Config::RADIUS_CHANGE_PER_SECOND * Config::STEP_SECONDS
      @radius += (Config.radius_for(mass) - radius).clamp(-limit, limit)
      distance = STEP_DISTANCE * (boosting ? Config::BOOST_MULTIPLIER : 1)
      head.x += Math.cos(angle) * distance
      head.y += Math.sin(angle) * distance
      @distance += distance

      @newest = (@newest - 1) % HISTORY_SIZE
      @history[@newest].x = head.x
      @history[@newest].y = head.y
      @history[@newest].distance = @distance
      follow_path
    end

    private

    def follow_path
      spacing = Config::SEGMENT_SPACING
      target_length = Config.length_for(mass)
      change = Config::TAIL_GROWTH_PER_SECOND * Config::STEP_SECONDS
      @body_length += (target_length - body_length).clamp(-change, change)
      length = (body_length / spacing - 1e-9).ceil + 1
      body.pop(body.size - length) if body.size > length
      body << Point.new while body.size < length
      # Обходим путь один раз. Накопленное расстояние учитывает шаги обеих скоростей.
      edge = 0
      (1...length).each do |index|
        target = @distance - [index * spacing, body_length].min
        older = @history[(@newest + edge + 1) % HISTORY_SIZE]
        while older.distance > target && edge < HISTORY_SIZE - 2
          edge += 1
          older = @history[(@newest + edge + 1) % HISTORY_SIZE]
        end
        newer = @history[(@newest + edge) % HISTORY_SIZE]
        fraction = (newer.distance - target) / (newer.distance - older.distance)
        segment = body[index]
        segment.x = newer.x + (older.x - newer.x) * fraction
        segment.y = newer.y + (older.y - newer.y) * fraction
      end
    end
  end
end
