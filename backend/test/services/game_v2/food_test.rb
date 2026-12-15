require "minitest/autorun"
require_relative "../../../app/services/game_v2/arena"

module GameV2
  class FoodTest < Minitest::Test
    def test_exact_generation_weights_and_margins
      random = Object.new
      draws = (0...100).each
      random.define_singleton_method(:rand) { |arg| arg.is_a?(Range) ? arg.first : draws.next }
      arena = Arena.new(random: random, food_count: 100)
      assert_equal({ 2 => 60, 4 => 28, 8 => 10, 16 => 2 }, arena.food.map { |item| item[4] }.tally)
      assert arena.food.all? { |_, x, y, radius| x >= radius && y >= radius }
      assert_equal 344, arena.food.sum { |item| item[4] }
    end

    def test_swept_pickup_uses_each_radius_and_awards_one_point
      Config::FOOD_TYPES.each do |_, mass, radius|
        arena = Arena.new(food_count: 0)
        y = 1200 + Config::BODY_RADIUS + radius
        arena.food << [100, 1605, y, radius, mass] << [101, 1605, y + 0.1, radius, mass]
        arena.step!(boost: true)
        assert_in_delta 19.9 + mass, arena.snake.mass
        assert_equal 1, arena.score
        assert_equal 101, arena.food.last.first
      end
    end

    def test_mass_budget_follows_body_and_collection_does_not_respawn
      arena = Arena.new(food_count: 0)
      victim = Snake.new(x: 1700, y: 1200)
      victim.eat!(80)
      200.times { victim.step! }
      arena.send(:kill, victim, :wall)
      drops = arena.food.dup
      assert_in_delta 50, drops.sum { |item| item[4] }
      assert_equal 33, drops.size
      assert_equal victim.head.to_a.map(&:round), drops.first[1, 2]
      assert_equal victim.body.last.to_a.map(&:round), drops.last[1, 2]
      assert drops.each_cons(2).all? { |a, b| (a[1] - b[1]).between?(21, 22) }
      drops.each_with_index do |drop, i|
        # Только одна частица за тик, чтобы отдельно проверить очки и отсутствие респавна.
        drop[1] = (arena.snake.head.x + 5).round
        arena.step!
        assert_equal drops.size - i - 1, arena.food.size
      end
      assert_in_delta 70, arena.snake.mass
      assert_equal 4, arena.score
    end

    def test_curved_body_keeps_both_endpoints_and_follows_bends
      arena = Arena.new(food_count: 0)
      victim = Snake.new(x: 1400, y: 1200)
      victim.eat!(80)
      230.times do |i|
        victim.target_angle = i * 0.036
        victim.step!
      end
      arena.send(:kill, victim, :wall)
      drops = arena.food
      assert_in_delta 50, drops.sum { |item| item[4] }
      assert_equal victim.head.to_a.map(&:round), drops.first[1, 2]
      assert_equal victim.body.last.to_a.map(&:round), drops.last[1, 2]
      assert drops.each_cons(2).all? { |a, b| Math.hypot(a[1] - b[1], a[2] - b[2]).between?(19, 23) }
      assert_operator drops.map { |item| item[2] }.minmax.then { |a, b| b - a }, :>, 100
    end

    def test_many_deaths_are_bounded_and_expire_separately_from_normal_food
      arena = Arena.new(random: Random.new(5))
      6.times do |i|
        victim = Snake.new(x: 1000, y: 450 + 30 * i)
        victim.eat!(Config::MAX_MASS)
        assert_equal Config::MAX_MASS, victim.mass
        380.times { victim.step! }
        arena.send(:kill, victim, :wall)
        assert_operator arena.food.size, :<=, Config::FOOD_COUNT + Config::MAX_DEATH_FOOD
      end
      drops = arena.food.select { |item| item[5] }
      assert_equal 256, drops.length
      groups = drops.group_by { |item| item[2] }.values
      assert_equal [16, 48, 48, 48, 48, 48], groups.map(&:length)
      groups.drop(1).each do |chain|
        assert_in_delta Config::MAX_MASS * 0.5, chain.sum { |item| item[4] }
        assert_equal 1106, chain.first[1] - chain.last[1]
      end
      assert_equal [60_050], drops.map { |item| item[7] }.uniq
      Config::DEATH_FOOD_TTL.times do |i|
        arena.snake.target_angle = i * 0.13
        arena.step!
      end
      assert_equal drops, arena.food.select { |item| item[5] }
      arena.step!
      assert_equal Config::FOOD_COUNT, arena.food.size
      assert arena.food.none? { |item| item[5] }
    end

    def test_value_changes_food_choice_and_bots_use_patterns
      bot = Bot.new(1, Random.new(7))
      bot.spawn(Snake.new(x: 500, y: 500))
      food = [[1, 590, 500, 4, 2], [2, 650, 500, 9, 14, "#ffffff"]]
      bot.decide(Neighborhood.new(food, []), food, 3)
      assert_equal 2, bot.target_key
      names = Arena.new(bot_count: 20, random: Random.new(1)).bots.filter_map { |b| b.snapshot[:skin] }
      assert_equal Cosmetics::PATTERNS.map(&:first), names.uniq
    end
  end
end
