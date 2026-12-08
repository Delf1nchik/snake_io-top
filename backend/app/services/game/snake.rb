module Game
  class Snake
    TAU = Math::PI * 2
    BODY_SPACING = 14.0
    BASE_SPEED = 5.2
    BOOST_MULTIPLIER = 1.9
    # При скорости 5.2 и шаге поворота 0.18 радиана радиус дуги около 29 единиц,
    # поэтому телу радиусом 11 единиц хватает места на плавный поворот.
    MAX_TURN_PER_TICK = 0.18
    RADIUS = 11.0
    MIN_BOOST_MASS = 24
    BOOST_MASS_DRAIN_INTERVAL = 10
    MAX_SEGMENTS = 90

    attr_reader :id, :nickname, :type, :color, :body, :angle, :desired_angle,
                :mass, :score, :kills, :max_mass, :boost, :alive, :respawn_at_tick

    def initialize(attributes)
      @id = attributes.fetch("id")
      @nickname = attributes.fetch("nickname")
      @type = attributes.fetch("type")
      @color = attributes.fetch("color")
      @body = Array(attributes["body"]).map { |point| { "x" => point.fetch("x").to_f, "y" => point.fetch("y").to_f } }
      @angle = normalize_angle(attributes.fetch("angle", 0).to_f)
      @desired_angle = normalize_angle(attributes.fetch("desired_angle", @angle).to_f)
      @mass = attributes.fetch("mass", 30).to_i
      @score = attributes.fetch("score", 0).to_i
      @kills = attributes.fetch("kills", 0).to_i
      @max_mass = attributes.fetch("max_mass", @mass).to_i
      @boost = attributes["boost"] == true
      @alive = attributes["alive"] != false
      @boost_ticks = attributes.fetch("boost_ticks", 0).to_i
      @respawn_at_tick = attributes["respawn_at_tick"]&.to_i
    end

    def self.spawn(id:, nickname:, type:, color:, x:, y:, angle:, mass: 30)
      angle = angle.to_f
      body = segment_count(mass).times.map do |index|
        distance = index * BODY_SPACING
        {
          "x" => (x - Math.cos(angle) * distance).round(2),
          "y" => (y - Math.sin(angle) * distance).round(2)
        }
      end

      new(
        "id" => id,
        "nickname" => nickname,
        "type" => type,
        "color" => color,
        "body" => body,
        "angle" => angle,
        "desired_angle" => angle,
        "mass" => mass,
        "score" => 0,
        "kills" => 0,
        "max_mass" => mass,
        "boost" => false,
        "alive" => true
      )
    end

    def self.segment_count(mass)
      [[8 + (mass.to_i / 6), 8].max, MAX_SEGMENTS].min
    end

    def head
      body.first
    end

    def set_input!(angle:, boost:)
      return unless alive

      @desired_angle = normalize_angle(angle)
      @boost = boost && mass > MIN_BOOST_MASS
    end

    def move!
      return unless alive && head

      @angle = normalize_angle(angle + clamp_turn(angle, desired_angle))
      boosting = boost && mass > MIN_BOOST_MASS
      distance = BASE_SPEED * (boosting ? BOOST_MULTIPLIER : 1.0)
      next_head = {
        "x" => head.fetch("x") + Math.cos(angle) * distance,
        "y" => head.fetch("y") + Math.sin(angle) * distance
      }

      # Сегменты выбираются через равные интервалы длины пути головы. Старые точки тела
      # задают пройденную траекторию, поэтому поворот не сминает каждый следующий сегмент.
      @body = follow_head(next_head)

      if boosting
        @boost_ticks += 1
        @mass -= 1 if (@boost_ticks % BOOST_MASS_DRAIN_INTERVAL).zero?
        @max_mass = [max_mass, mass].max
      else
        @boost = false if mass <= MIN_BOOST_MASS
      end
    end

    def collect!(value)
      value = value.to_i
      @score += value
      @mass += value
      @max_mass = [max_mass, mass].max
    end

    def kill!(respawn_at_tick: nil)
      @alive = false
      @boost = false
      @body = []
      @respawn_at_tick = respawn_at_tick
    end

    def respawn!(x:, y:, angle:, mass: 24)
      @angle = normalize_angle(angle)
      @desired_angle = @angle
      @mass = mass
      @score = 0
      @kills = 0
      @max_mass = mass
      @boost = false
      @alive = true
      @respawn_at_tick = nil
      @boost_ticks = 0
      @body = self.class.segment_count(mass).times.map do |index|
        distance = index * BODY_SPACING
        {
          "x" => (x - Math.cos(@angle) * distance).round(2),
          "y" => (y - Math.sin(@angle) * distance).round(2)
        }
      end
    end

    def add_kill!
      @kills += 1
    end

    def to_h
      {
        "id" => id,
        "nickname" => nickname,
        "type" => type,
        "color" => color,
        "body" => body,
        "angle" => angle,
        "desired_angle" => desired_angle,
        "mass" => mass,
        "score" => score,
        "kills" => kills,
        "max_mass" => max_mass,
        "boost" => boost,
        "alive" => alive,
        "respawn_at_tick" => respawn_at_tick,
        "boost_ticks" => @boost_ticks
      }
    end

    private

    def follow_head(next_head)
      previous_body = body
      target_count = self.class.segment_count(mass)
      next_body = [next_head]
      source_start = next_head
      source_index = 0
      travelled = 0.0
      next_sample_distance = BODY_SPACING

      while next_body.length < target_count
        if source_index >= previous_body.length
          # Если масса только что выросла и старого следа не хватает, достраиваем хвост
          # в прежнем направлении. За следующие тики новый участок естественно заполнится.
          last = next_body.last
          before_last = next_body[-2]
          dx = last.fetch("x") - before_last.fetch("x")
          dy = last.fetch("y") - before_last.fetch("y")
          length = Math.hypot(dx, dy)
          if length.zero?
            dx = -Math.cos(angle)
            dy = -Math.sin(angle)
            length = 1.0
          end
          next_body << {
            "x" => last.fetch("x") + (dx / length * BODY_SPACING),
            "y" => last.fetch("y") + (dy / length * BODY_SPACING)
          }
          next_sample_distance += BODY_SPACING
          next
        end

        source_end = previous_body[source_index]
        dx = source_end.fetch("x") - source_start.fetch("x")
        dy = source_end.fetch("y") - source_start.fetch("y")
        length = Math.hypot(dx, dy)

        if length < 1e-6
          source_start = source_end
          source_index += 1
          next
        end

        if travelled + length >= next_sample_distance
          ratio = (next_sample_distance - travelled) / length
          next_body << {
            "x" => source_start.fetch("x") + (dx * ratio),
            "y" => source_start.fetch("y") + (dy * ratio)
          }
          next_sample_distance += BODY_SPACING
        else
          travelled += length
          source_start = source_end
          source_index += 1
        end
      end

      next_body
    end

    def clamp_turn(current, target)
      difference = ((target - current + Math::PI) % TAU) - Math::PI
      [[difference, -MAX_TURN_PER_TICK].max, MAX_TURN_PER_TICK].min
    end

    def normalize_angle(value)
      value.to_f % TAU
    end
  end
end
