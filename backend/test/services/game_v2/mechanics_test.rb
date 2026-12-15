require "minitest/autorun"
require_relative "../../../app/services/game_v2/arena"

module GameV2
  class MechanicsTest < Minitest::Test
    def test_consumption_replaces_food_and_grows_from_tail
      arena = Arena.new(random: Random.new(19))
      id = arena.food.first.first
      arena.food[0] = [id, 1605, 1200, 4, 2]
      arena.step!
      assert_equal Config::FOOD_COUNT, arena.food.length
      assert_equal Config::FOOD_COUNT, arena.food.map(&:first).uniq.length
      refute_includes arena.food.map(&:first), id
      assert arena.food.all? { |_, x, y| x.between?(4, 3196) && y.between?(4, 2396) }
      assert_equal 1, arena.score
      assert_in_delta 22, arena.snake.mass
      assert_equal 10, arena.snake.body.size
      arena.step!
      assert_equal 11, arena.snake.body.size
      assert_in_delta 1481.6, arena.snake.body.last.x
    end

    def test_boost_drains_to_minimum_and_stops_on_release
      snake = Arena.new(food_count: 0).snake
      start = snake.head.x
      snake.step!(boost: true)
      assert snake.boosting
      assert_in_delta 9.88, snake.head.x - start
      assert_in_delta 19.9, snake.mass
      snake.step!
      refute snake.boosting
      assert_in_delta 19.9, snake.mass
      120.times { snake.step!(boost: true) }
      refute snake.boosting
      assert_in_delta Config::MIN_MASS, snake.mass
    end

    def test_body_spacing_across_mixed_steps_and_maximum_growth
      snake = Arena.new(food_count: 0).snake
      snake.eat!(Config::MAX_MASS)
      350.times { |i| snake.step!(boost: i.even?) }
      snake.eat!(Config::MAX_MASS)
      50.times { snake.step! }
      assert_equal Config::MAX_SEGMENTS, snake.body.size
      snake.body.each_cons(2) { |a, b| assert_in_delta Config::SEGMENT_SPACING, a.x - b.x, 1e-8 }
    end
  end
end
