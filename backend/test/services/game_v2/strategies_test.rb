require "minitest/autorun"
require_relative "../../../app/services/game_v2/arena"

module GameV2
  class StrategiesTest < Minitest::Test
    def spawn(id)
      Bot.new(id, Random.new(id)).tap { |bot| bot.spawn(Snake.new(x: 1500, y: 1200)) }
    end

    def test_pursuit_has_a_time_limit_and_yields_to_danger
      bot = spawn(9)
      prey = Snake.new(x: 1620, y: 1020, angle: Math::PI / 2)
      grid = Neighborhood.new([], [prey])
      active = 0
      80.times do |tick|
        bot.decide(grid, [], tick)
        active += 1 if bot.target_key == prey && bot.mode == :intercept
      end
      assert_includes 70..74, active
      assert_equal :roam, bot.mode
      danger = Snake.new(x: 1590, y: 1200, angle: Math::PI)
      grid = Neighborhood.new([], [danger])
      bot.decide(grid, [], 81)
      refute_equal :escape, bot.mode
      bot.decide(grid, [], 81 + bot.reaction_ticks)
      assert_equal :escape, bot.mode
      refute bot.boost
    end

    def test_gatherer_prefers_a_patch_and_then_a_death_drop
      bot = spawn(1)
      food = [[1, 1600, 1200, 4, 2], [2, 1700, 1200, 4, 2]]
      8.times { |i| food << [i + 3, 1705 + i, 1200, 4, 2] }
      bot.decide(Neighborhood.new(food, []), food, 3)
      assert_equal 2, bot.target_key
      food = [[1, 1600, 1200, 4, 2], [12, 1680, 1200, 9, 3, "player"]]
      bot.decide(Neighborhood.new(food, []), food, 7)
      assert_equal 12, bot.target_key
    end

    def test_cautious_turns_away_earlier
      neighbor = Snake.new(x: 1600, y: 1255, angle: Math::PI / 2)
      grid = Neighborhood.new([], [neighbor])
      gatherer, cautious = [1, 14].map { |id| spawn(id) }
      [gatherer, cautious].each do |bot|
        bot.decide(grid, [], 0)
        bot.decide(grid, [], cautious.reaction_ticks)
      end
      assert_equal :escape, cautious.mode
      refute_equal :escape, gatherer.mode
    end

    def test_every_profile_waits_its_own_number_of_ticks
      expected = { cautious: 1..2, aggressor: 2..3, explorer: 2..4, gatherer: 3..5 }
      threat = Snake.new(x: 1570, y: 1232, angle: Math::PI / 2)
      grid = Neighborhood.new([], [threat])
      (1..20).each do |id|
        bot = spawn(id)
        assert_includes expected.fetch(bot.profile), bot.reaction_ticks
        bot.reaction_ticks.times do |tick|
          bot.decide(grid, [], tick)
          refute_equal :escape, bot.mode
        end
        bot.decide(grid, [], bot.reaction_ticks)
        assert_equal :escape, bot.mode
      end
    end

    def test_visible_body_is_detected_before_the_close_avoidance_corridor
      obstacle = Snake.new(x: 1630, y: 1260, angle: Math::PI / 2)
      grid = Neighborhood.new([], [obstacle])
      bot = spawn(1)
      bot.reaction_ticks.times do |tick|
        bot.decide(grid, [], tick)
        refute_equal :escape, bot.mode
      end
      bot.decide(grid, [], bot.reaction_ticks)
      assert_equal :escape, bot.mode
    end

    def test_boosting_bot_steers_around_a_body_visible_on_its_course
      bot = spawn(1)
      bot.define_singleton_method(:choose_target) do |*|
        @target = [2200, 1200]
        @strategy = :intercept
        @attack_boost = true
      end
      obstacle = Snake.new(x: 1620, y: 1280, angle: Math::PI / 2)
      grid = Neighborhood.new([], [obstacle])
      escaped = false
      24.times do |tick|
        bot.decide(grid, [], tick)
        escaped ||= bot.mode == :escape
        previous = [bot.snake, obstacle].to_h { |snake| [snake, snake.body.map(&:to_a)] }
        bot.snake.step!(boost: bot.boost)
        refute Collisions.new(previous).resolve.key?(bot.snake)
      end
      assert escaped
    end

    def test_threat_memory_survives_brief_occlusion_and_is_specific_to_each_snake
      bot = spawn(1)
      first, second = Array.new(2) { Snake.new(x: 1570, y: 1232, angle: Math::PI / 2) }
      visible, different, empty = [[first], [second], []].map { |snakes| Neighborhood.new([], snakes) }
      deadline = bot.reaction_ticks
      bot.decide(visible, [], 0)
      bot.decide(empty, [], 1)
      (2...deadline).each { |tick| bot.decide(visible, [], tick) }
      bot.decide(different, [], deadline)
      refute_equal :escape, bot.mode
      bot.decide(visible, [], deadline + 1)
      assert_equal :escape, bot.mode
      4.times { |offset| bot.decide(empty, [], deadline + 2 + offset) }
      bot.decide(visible, [], deadline + 6)
      refute_equal :escape, bot.mode
    end

    def test_explorers_change_course_even_near_food
      food = [[1, 1590, 1200, 8, 16]]
      grid = Neighborhood.new(food, [])
      routes = (18..20).map do |id|
        bot = spawn(id)
        5.times.map do |i|
          bot.decide(grid, food, i * 120)
          assert_equal :roam, bot.mode
          bot.snake.target_angle.round(1)
        end
      end
      assert_equal 3, routes.uniq.size
      assert routes.all? { |angles| angles.uniq.size >= 4 }
    end

    def test_trail_balance_position_owner_and_collection
      arena = Arena.new(food_count: 0)
      4.times { arena.step!(boost: true) }
      assert_empty arena.food
      arena.step!(boost: true)
      drop = arena.food.fetch(0)
      assert_equal "player", drop[5]
      assert_equal 1, drop[6]
      assert_in_delta 14, arena.snake.body.last.x - drop[1], 0.51
      assert_operator drop[4], :<=, Config::INITIAL_MASS - arena.snake.mass
      5.times { arena.step! }
      assert_equal 1, arena.food.size
      drop[1] = arena.snake.head.x + 5
      arena.step!
      assert_equal 1, arena.food.size
      recipient = Snake.new(x: 800, y: 800)
      arena.snakes << recipient
      drop[1], drop[2] = 805, 800
      arena.step!
      assert_empty arena.food
      assert_in_delta 20.4, recipient.mass
      assert_equal 0, recipient.score
    end

    def test_trail_limit_and_expiry_preserve_death_food
      arena = Arena.new(food_count: 0)
      arena.send(:kill, Snake.new(x: 400, y: 500), :wall)
      drops = arena.food.dup
      (Config::MAX_TRAIL + 3).times { arena.send(:leave_trail, arena.snake) }
      arena.step!
      assert_equal Config::MAX_TRAIL, arena.food.count { |item| item[6] }
      (Config::TRAIL_TTL + 1).times { arena.step! }
      assert_equal drops, arena.food
    end
  end
end
