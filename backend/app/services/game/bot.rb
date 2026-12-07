module Game
  class Bot < Snake
    WALL_MARGIN = 300.0

    # ИИ выбирает ближайшую еду, но заранее переключается на центр поля у опасной стены.
    # Скорость поворота ограничена в Snake, поэтому бот меняет направление плавно.
    def choose_direction!(foods, map)
      return if foods.empty? || !alive

      target = foods.min_by do |food|
        dx = food.fetch("x") - head.fetch("x")
        dy = food.fetch("y") - head.fetch("y")
        (dx * dx) + (dy * dy)
      end

      margin_x = [head.fetch("x"), map.fetch("width") - head.fetch("x")].min
      margin_y = [head.fetch("y"), map.fetch("height") - head.fetch("y")].min
      if margin_x < WALL_MARGIN || margin_y < WALL_MARGIN
        @desired_angle = Math.atan2(map.fetch("height") / 2.0 - head.fetch("y"), map.fetch("width") / 2.0 - head.fetch("x"))
      else
        @desired_angle = Math.atan2(target.fetch("y") - head.fetch("y"), target.fetch("x") - head.fetch("x"))
      end
    end
  end
end
