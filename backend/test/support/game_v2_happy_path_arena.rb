require_relative "../../app/services/game_v2/arena"

module GameV2HappyPathArena
  def self.build
    snake = GameV2::Snake.new(x: 2980, y: 1200)
    arena = GameV2::Arena.new(snakes: [snake], food_count: 0, random: Random.new(17))
    # Двенадцать частиц на пути к правой границе. Змея собирает их
    # обычной физикой, затем матч завершается при столкновении со стеной.
    12.times do |index|
      arena.food << [1000 + index, 3020 + index * 8, 1207, 4, 2]
    end
    arena
  end
end
