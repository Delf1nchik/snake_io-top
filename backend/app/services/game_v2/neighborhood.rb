require_relative "config"

module GameV2
  class Neighborhood
    CELL = 160
    STRIDE = 128

    def initialize(food, snakes)
      @food = {}
      @points = {}
      @heads = {}
      food.each_with_index { |(_, x, y), i| (@food[key(x, y)] ||= []) << i }
      snakes.each do |snake|
        head = snake.head
        (@heads[key(head.x, head.y)] ||= []) << snake
        snake.body.each { |p| (@points[key(p.x, p.y)] ||= []) << [snake, p] }
      end
    end

    def each_food(head, range, &block)
      nearby(@food, head, range, &block)
    end

    def each_point(head, range, &block)
      nearby(@points, head, range, &block)
    end

    def each_head(x, y, range, &block)
      nearby_at(@heads, x, y, range, &block)
    end

    private

    def key(x, y)
      y.div(CELL) * STRIDE + x.div(CELL)
    end

    def nearby(grid, head, range, &block)
      nearby_at(grid, head.x, head.y, range, &block)
    end

    def nearby_at(grid, x, y, range, &block)
      left = (x - range).div(CELL)
      right = (x + range).div(CELL)
      (y - range).div(CELL).upto((y + range).div(CELL)) do |row|
        left.upto(right) { |col| grid[row * STRIDE + col]&.each(&block) }
      end
    end
  end
end
