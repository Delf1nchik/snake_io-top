require "minitest/autorun"
require_relative "../../../app/services/game_v2/arena"

module GameV2
  class ScalingTest < Minitest::Test
    def large(x: 2600, y: 513)
      snake = Snake.new(x: x - 400 * Snake::STEP_DISTANCE, y: y)
      snake.eat!(3000, points: 0)
      400.times { snake.step! }
      snake
    end

    def test_radius_limits_and_smooth_changes
      { 10 => 11, 20 => 11, 100 => 15, 500 => 20, 2000 => 24 }.each do |mass, expected|
        assert_in_delta expected, Config.radius_for(mass), 0.25
      end
      snake = Snake.new(x: 500, y: 500)
      snake.eat!(80)
      snake.step!
      assert_in_delta 11.1, snake.radius
      50.times { snake.step! }
      assert_in_delta Config.radius_for(100), snake.radius
      before = snake.radius
      50.times { snake.step!(boost: true) }
      assert_operator snake.radius, :<, before
      assert_in_delta Config.radius_for(95), snake.radius
    end

    def test_full_size_and_mixed_tangency_across_grid_boundary
      defender = large
      assert_equal 2000, defender.mass
      assert_equal 24, defender.radius
      assert_equal 80, defender.body.size
      assert_in_delta 1106, defender.head.x - defender.body.last.x
      # Ячейка с осью y=513 не входит в старый поиск на 22 от y=478.
      [0, 7, 500, 1106].each do |behind|
        [35.0, 35.01].each do |gap|
          attacker = Snake.new(x: defender.head.x - behind, y: defender.head.y - gap)
          prior = [attacker, defender].to_h { |s| [s, s.body.map(&:to_a)] }
          deaths = Collisions.new(prior).resolve
          if gap > 35
            assert_empty deaths
          elsif behind.zero?
            assert_equal({ attacker => :head_collision, defender => :head_collision }, deaths)
          else
            assert_equal({ attacker => :body_collision }, deaths)
          end
        end
      end
    end

    def test_boosted_head_crosses_large_head_between_ticks
      defender = large
      attacker = Snake.new(x: defender.head.x + 5, y: 478, angle: Math::PI)
      prior = [attacker, defender].to_h { |s| [s, s.body.map(&:to_a)] }
      attacker.step!(boost: true)
      assert_equal({ attacker => :head_collision, defender => :head_collision }, Collisions.new(prior).resolve)
    end

    def test_safe_spawn_pickup_trail_and_wall
      snake = large(y: 1232)
      arena = Arena.new(snakes: [snake], food_count: 0)
      refute arena.send(:safe_spawn?, 1600, 1200, 126)
      entrant = arena.add_snake
      refute_equal [1600, 1200], entrant.head.to_a
      arena.food << [42, 2604, 1260, 4, 2]
      arena.step!
      assert_equal 1, snake.score
      5.times { arena.step!(boost: true) }
      trail = arena.food.find { |item| item[6] }
      assert_in_delta 27, snake.body.last.x - trail[1], 0.51
      edge = large(x: 3173)
      Arena.new(snakes: [edge], food_count: 0).step!
      assert_equal :wall, edge.death_reason
    end

    def test_all_profiles_publish_the_actual_radius
      bots = Arena.new(random: Random.new(42), bot_count: 20).bots
      assert_equal({ cautious: 4, gatherer: 8, explorer: 3, aggressor: 5 }, bots.map(&:profile).tally)
      bots.uniq(&:profile).each do |bot|
        bot.spawn(large)
        assert_equal bot.snake.radius, bot.snapshot[:radius]
        assert_equal 80, bot.snapshot[:body].size
      end
    end
  end
end
