module Game
  class Bot < Snake
    WALL_MARGIN = 300.0
    DANGER_RADIUS = 260.0

    # Бот ищет ближайшую еду, но сначала проверяет опасные стены и тела соседей.
    # При угрозе он отходит от ближайшего сегмента; лимит поворота в Snake
    # даёт ему время разойтись, а не мгновенно разворачиваться на месте.
    def choose_direction!(foods, map, snakes = [])
      return if foods.empty? || !alive

      target = foods.min_by do |food|
        dx = food.fetch("x") - head.fetch("x")
        dy = food.fetch("y") - head.fetch("y")
        (dx * dx) + (dy * dy)
      end

      margin_x = [head.fetch("x"), map.fetch("width") - head.fetch("x")].min
      margin_y = [head.fetch("y"), map.fetch("height") - head.fetch("y")].min
      danger = nearest_dangerous_segment(snakes)
      if margin_x < WALL_MARGIN || margin_y < WALL_MARGIN
        @desired_angle = Math.atan2(map.fetch("height") / 2.0 - head.fetch("y"), map.fetch("width") / 2.0 - head.fetch("x"))
      elsif danger
        # Смотрим от ближайшего участка тела, чтобы бот не продолжал гнаться за едой сквозь змею.
        dx = head.fetch("x") - danger.fetch("x")
        dy = head.fetch("y") - danger.fetch("y")
        @desired_angle = dx.abs + dy.abs < 1e-6 ? angle + Math::PI : Math.atan2(dy, dx)
      else
        @desired_angle = Math.atan2(target.fetch("y") - head.fetch("y"), target.fetch("x") - head.fetch("x"))
      end
    end

    private

    def nearest_dangerous_segment(snakes)
      danger_distance_squared = DANGER_RADIUS * DANGER_RADIUS
      nearest_distance_squared = danger_distance_squared
      nearest_segment = nil

      snakes.each do |other|
        next if other.id == id || !other.alive

        other.body.each do |segment|
          dx = segment.fetch("x") - head.fetch("x")
          dy = segment.fetch("y") - head.fetch("y")
          distance_squared = (dx * dx) + (dy * dy)
          next if distance_squared >= nearest_distance_squared

          nearest_distance_squared = distance_squared
          nearest_segment = segment
        end
      end

      nearest_segment
    end
  end
end
