require_relative "snake"

module GameV2
  class Bot
    NAMES = %w[Иней Клён Мята Альт Луна Гром Луч Бриз Ирис Лучик Кит Гранат Искра Плутон Слива Маяк Фокс Скат Шмель Яшма].freeze
    COLORS = %w[#ff8c76 #7ec5ff #c396ff #ffd35b #ff98cc #78d7e5 #ffad63 #a2aeff].freeze
    attr_reader :id, :generation, :snake, :boost, :mode, :respawn_at, :name, :color

    def initialize(id, random)
      @id = id
      @name = NAMES.fetch(id - 1)
      @color = COLORS[(id - 1) % COLORS.length]
      @generation = 0
      @aggression = random.rand
      @turn_cost = 20 + random.rand * 50
      @respawn_at = 0
    end

    def spawn(snake)
      @generation += 1
      @snake = snake
      @respawn_at = nil
      @target = nil
      @boost = false
      @mode = :cruise
    end

    def defer(tick)
      @respawn_at = tick
    end

    def snapshot
      return unless snake&.alive?

      { id: id, generation: generation, name: name, color: color,
        angle: snake.angle.round(4), length: snake.body_length.round(2),
        mass: snake.mass.round(2), score: snake.score, boosting: snake.boosting,
        body: snake.body.map { |point| [point.x.round(1), point.y.round(1)] } }
    end

    def decide(grid, food, tick)
      @boost = false
      if (tick + id) % Config::STRATEGY_TICKS == 0
        choose_target(grid, food)
      end
      escape = avoid(grid)
      if escape
        @mode = :escape
        snake.target_angle = escape
      elsif @target
        @mode = @strategy
        snake.target_angle = Math.atan2(@target[1] - snake.head.y, @target[0] - snake.head.x)
      else
        @mode = :cruise
        snake.target_angle = snake.angle
      end
    end

    private

    def choose_target(grid, food)
      head = snake.head
      @target = nil
      best = 430
      grid.each_food(head, best) do |index|
        _, x, y = food[index]
        dx, dy = x - head.x, y - head.y
        turn = (Math.atan2(dy, dx) - snake.angle + Math::PI) % Snake::FULL_TURN - Math::PI
        distance = Math.hypot(dx, dy)
        next if distance < 55 && turn.abs > 1

        cost = distance + turn.abs * @turn_cost
        next unless cost < best

        best = cost
        @strategy = :feed
        @target = [x, y]
      end
      return if best < 160 || @aggression < 0.35

      # Если рядом нет удобной еды, пробуем пересечь курс соперника с запасом.
      grid.each_point(head, 250) do |other, point|
        next if other == snake || !point.equal?(other.head)
        next if Math.cos(other.angle - snake.angle) < -0.5

        x = point.x + Math.cos(other.angle) * 125
        y = point.y + Math.sin(other.angle) * 125
        next unless x.between?(100, Config::MAP_WIDTH - 100) && y.between?(100, Config::MAP_HEIGHT - 100)

        distance = Math.hypot(x - head.x, y - head.y)
        next unless distance.between?(60, 110) && distance < best * @aggression
        next if Math.cos(Math.atan2(y - head.y, x - head.x) - snake.angle) < 0.6

        best = distance
        @strategy = :intercept
        @target = [x, y]
      end
    end

    def avoid(grid)
      head = snake.head
      fx, fy = Math.cos(snake.angle), Math.sin(snake.angle)
      limit = snake.boosting ? 110 : 75
      x = head.x + fx * limit
      y = head.y + fy * limit
      if !x.between?(32, Config::MAP_WIDTH - 32) || !y.between?(32, Config::MAP_HEIGHT - 32)
        return Math.atan2(Config::MAP_HEIGHT / 2 - head.y, Config::MAP_WIDTH / 2 - head.x)
      end

      # Проекции на курс и поперёк курса задают коридор опасности.
      # Встречным головам оставляем больше места для манёвра.
      closest = 145
      escape = nil
      grid.each_point(head, 155) do |other, point|
        next if other == snake

        dx, dy = point.x - head.x, point.y - head.y
        ahead = dx * fx + dy * fy
        next unless ahead.between?(0, closest)

        side = dy * fx - dx * fy
        opposing = point.equal?(other.head) && Math.cos(other.angle - snake.angle) < -0.25
        next if ahead > (opposing ? 140 : 85) || side.abs > (opposing ? 65 : 43)

        closest = ahead
        escape = snake.angle + (side < 0 ? 1.4 : -1.4)
        @boost = side.abs > 30 && ahead < 50 && snake.mass > Config::MIN_MASS + 1
      end
      escape
    end
  end
end
