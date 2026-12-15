module GameV2
  module Config
    MAP_WIDTH = 3200
    MAP_HEIGHT = 2400
    TICK_HZ = 20
    STEP_SECONDS = 1.0 / TICK_HZ
    MAX_CATCH_UP_STEPS = 3

    SPEED = 104.0
    MAX_TURN_RATE = 3.6
    BODY_RADIUS = 11.0
    SEGMENT_SPACING = 14.0
    INITIAL_LENGTH = 10
    LINEAR_SEGMENTS = 64
    MAX_SEGMENTS = 80
    BOT_COUNT = 20
    STRATEGY_TICKS = TICK_HZ / 5
    RESPAWN_TICKS = TICK_HZ * 3
    TAIL_GROWTH_PER_SECOND = 56.0
    COLLISION_CELL_SIZE = 64
    DEATH_FOOD_FRACTION = 0.5
    DEATH_FOOD_TTL = 60 * TICK_HZ
    DEATH_FOOD_RADIUS = 9
    DEATH_DROP_SPACING = 22
    DEATH_MASS_PER_POINT = 14
    MAX_DEATH_FOOD_PER_SNAKE = 48
    MAX_DEATH_FOOD = 256
    MAX_MASS = 2000.0
    MAX_RADIUS = 24.0
    RADIUS_OFFSET = 8.0
    RADIUS_CHANGE_PER_SECOND = 2.0
    FOOD_COUNT = 140
    # Вес при генерации, масса, радиус подбора и отрисовки.
    FOOD_TYPES = [[60, 2, 4], [28, 4, 5], [10, 8, 6.5], [2, 16, 8]].each(&:freeze).freeze
    FOOD_WEIGHT = FOOD_TYPES.sum(&:first)
    FOOD_MASS = FOOD_TYPES.first[1]
    FOOD_RADIUS = FOOD_TYPES.first[2]
    MAX_FOOD_RADIUS = [DEATH_FOOD_RADIUS, FOOD_TYPES.map(&:last).max].max
    FOOD_SCORE = 1
    MIN_MASS = 10.0
    INITIAL_MASS = 20.0
    MASS_PER_SEGMENT = 2.0
    BOOST_MULTIPLIER = 1.9
    BOOST_MASS_PER_SECOND = 2.0
    BOOST_TIMEOUT_MS = 350
    TRAIL_COST = 0.5
    TRAIL_MASS = 0.4
    TRAIL_RADIUS = 3
    TRAIL_TTL = 8 * TICK_HZ
    MAX_TRAIL = 64

    def self.radius_for(mass)
      ratio = (mass.clamp(INITIAL_MASS, MAX_MASS) + RADIUS_OFFSET) / (INITIAL_MASS + RADIUS_OFFSET)
      limit = (MAX_MASS + RADIUS_OFFSET) / (INITIAL_MASS + RADIUS_OFFSET)
      BODY_RADIUS + (MAX_RADIUS - BODY_RADIUS) * Math.log(ratio) / Math.log(limit)
    end

    def self.length_for(mass)
      # До прежнего потолка сохраняем шаг роста. Дальше распределяем оставшиеся
      # сегменты логарифмически, чтобы хвост продолжал расти вплоть до MAX_MASS.
      threshold = LINEAR_SEGMENTS * MASS_PER_SEGMENT
      segments = if mass <= threshold
        [(mass / MASS_PER_SEGMENT + 1e-9).floor, INITIAL_LENGTH].max
      else
        progress = Math.log(mass / threshold) / Math.log(MAX_MASS / threshold)
        LINEAR_SEGMENTS + (MAX_SEGMENTS - LINEAR_SEGMENTS) * progress
      end
      (segments - 1) * SEGMENT_SPACING
    end
  end
end
