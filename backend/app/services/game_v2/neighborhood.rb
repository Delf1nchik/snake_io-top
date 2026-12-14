require_relative "config"

module GameV2
  class Neighborhood
    CELL = 160
    STRIDE = 128

    def initialize(food, snakes)
      @food = {}
      @points = {}
      food.each_with_index { |(_, x, y), i| (@food[key(x, y)] ||= []) << i }
      snakes.each do |snake|
        snake.body.each { |p| (@points[key(p.x, p.y)] ||= []) << [snake, p] }
      end
    end

    def each_food(head, range, &block)
      nearby(@food, head, range, &block)
    end

    def each_point(head, range, &block)
      nearby(@points, head, range, &block)
    end

    private

    def key(x, y)
      y.div(CELL) * STRIDE + x.div(CELL)
    end

    def nearby(grid, head, range, &block)
      left = (head.x - range).div(CELL)
      right = (head.x + range).div(CELL)
      (head.y - range).div(CELL).upto((head.y + range).div(CELL)) do |row|
        left.upto(right) { |col| grid[row * STRIDE + col]&.each(&block) }
      end
    end
  end
end
