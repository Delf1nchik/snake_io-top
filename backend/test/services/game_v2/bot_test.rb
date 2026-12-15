require "minitest/autorun"
require_relative "../../../app/services/game_v2/arena"

module GameV2
  class BotTest < Minitest::Test
    def setup
      @random = Random.new(81)
      @bot = Bot.new(1, @random)
      @bot.spawn(Snake.new(x: 500, y: 500))
    end

    def test_population_and_clearance
      arena = Arena.new(bot_count: Config::BOT_COUNT, random: @random)
      assert_equal 21, arena.snakes.size
      assert_equal 20, arena.bots.map(&:id).uniq.size
      assert_equal 20, arena.bots.map(&:name).uniq.size
      arena.snakes.combination(2) do |a, b|
        assert a.body.all? { |p| b.body.all? { |q| Math.hypot(p.x - q.x, p.y - q.y) > 22 } }
      end
      arena.step!
      assert_equal 20, arena.bots.filter_map(&:snapshot).size
      assert_equal Bot::PROFILES.tally, arena.bots.filter_map(&:snapshot).map { |bot| bot[:role] }.tally
    end

    def test_nearest_reachable_food_and_staggered_choices
      food = [[1, 510, 500], [2, 620, 560], [3, 505, 490]]
      grid = Neighborhood.new(food, [@bot.snake])
      @bot.decide(grid, food, 2)
      assert_equal :roam, @bot.mode
      @bot.decide(grid, food, 3)
      assert_equal :feed, @bot.mode
      assert_in_delta 0, @bot.snake.target_angle
      @bot.snake.step!
      assert_in_delta 505.2, @bot.snake.head.x
    end

    def test_wall_and_body_override_food
      @bot.spawn(Snake.new(x: 3150, y: 600))
      food = [[1, 3170, 600]]
      @bot.decide(Neighborhood.new(food, []), food, 3)
      assert_equal :escape, @bot.mode
      assert_operator Math.cos(@bot.snake.target_angle), :<, 0
      @bot.spawn(Snake.new(x: 500, y: 500))
      obstacle = Snake.new(x: 540, y: 535, angle: -Math::PI / 2)
      grid = Neighborhood.new([], [obstacle])
      @bot.decide(grid, [], 0)
      refute_equal :escape, @bot.mode
      refute @bot.boost
      (1..@bot.reaction_ticks).each { |tick| @bot.decide(grid, [], tick) }
      assert_equal :escape, @bot.mode
      assert @bot.boost
      assert_operator Math.sin(@bot.snake.target_angle), :<, 0
    end

    def test_oncoming_head_is_detected_before_body_range
      opponent = Snake.new(x: 620, y: 500, angle: Math::PI)
      grid = Neighborhood.new([], [opponent])
      @bot.decide(grid, [], 0)
      (1..@bot.reaction_ticks).each { |tick| @bot.decide(grid, [], tick) }
      assert_equal :escape, @bot.mode
    end

    def test_interception_persists_despite_nearby_food
      opponent = Snake.new(x: 590, y: 375, angle: Math::PI / 2)
      bot = Bot.new(9, Random.new(42))
      bot.spawn(Snake.new(x: 500, y: 500))
      bot.decide(Neighborhood.new([], [opponent]), [], 3)
      assert_equal :intercept, bot.mode
      food = [[1, 540, 500]]
      bot.decide(Neighborhood.new(food, [opponent]), food, 9)
      assert_equal :intercept, bot.mode
      assert_same opponent, bot.target_key
    end

    def test_death_and_delayed_generation_change
      arena = Arena.new(bot_count: 1, random: @random, food_count: 0)
      bot = arena.bots.first
      bot.snake.head.x = Config::MAP_WIDTH + 12
      arena.step!
      refute bot.snake.alive?
      assert_nil bot.snapshot
      assert_in_delta 10, arena.food.sum { |item| item[4] }
      assert_equal bot.color, arena.food.first[5]
      Config::RESPAWN_TICKS.times { arena.step! }
      assert_equal 1, bot.generation
      arena.step!
      assert_equal 2, bot.snapshot[:generation]
      assert_equal 1, bot.id
      assert_equal 0, bot.snake.score
      assert_equal Config::INITIAL_MASS, bot.snake.mass
    end

    def test_full_arena_replays_independently_of_storage_order
      a, b = Array.new(2) { Arena.new(bot_count: 20, random: Random.new(81)) }
      240.times do |i|
        b.snakes.reverse!
        b.bots.reverse!
        a.snake.target_angle = b.snake.target_angle = i * 0.11
        a.step!
        b.step!
        assert_equal a.bots.map(&:snapshot), b.bots.sort_by(&:id).map(&:snapshot) if (i % 20).zero?
      end
      assert_equal 240, a.tick
      assert_equal a.food, b.food
    end

    def test_profiles_and_individual_preferences
      bots = Arena.new(bot_count: Config::BOT_COUNT, random: @random).bots
      assert_equal({ gatherer: 8, aggressor: 5, cautious: 4, explorer: 3 }, bots.map(&:profile).tally)
      assert_equal 20, bots.map(&:preferred_angle).uniq.size
      assert_operator bots.map(&:strategy_interval).uniq.size, :>=, 4
      assert_equal 20, bots.map { |bot| bot.snake.angle }.uniq.size

      food = [[1, 770, 500]]
      grid = Neighborhood.new(food, [])
      gatherer, explorer = bots.values_at(0, 17)
      [gatherer, explorer].each { |bot| bot.spawn(Snake.new(x: 500, y: 500)) }
      gatherer.decide(grid, food, 3)
      explorer.decide(grid, food, 0)
      assert_equal :feed, gatherer.mode
      assert_equal :roam, explorer.mode
    end

    def test_claimed_target_loses_to_a_close_alternative
      food = [[1, 620, 500], [2, 620, 545]]
      grid = Neighborhood.new(food, [])
      @bot.decide(grid, food, 3, 1 => 2)
      assert_equal 2, @bot.target_key
      @bot.decide(grid, food, 7, 1 => 1, 2 => 1)
      assert_equal 2, @bot.target_key
    end

    def test_parallel_pair_does_not_follow_the_same_route_for_seconds
      a, b = [1, 2].zip([475, 525]).map do |id, y|
        Bot.new(id, Random.new(id)).tap { |bot| bot.spawn(Snake.new(x: 500, y: y)) }
      end
      food = [[1, 800, 475], [2, 800, 525]]
      snakes = [a.snake, b.snake]
      longest = 0
      consecutive = 0
      farthest = 0
      60.times do |tick|
        grid = Neighborhood.new(food, snakes)
        claims = [a.target_key, b.target_key].compact.tally
        [a, b].each { |bot| bot.decide(grid, food, tick, claims) }
        snakes.each(&:step!)
        distance = Math.hypot(a.snake.head.x - b.snake.head.x, a.snake.head.y - b.snake.head.y)
        farthest = [farthest, distance].max
        aligned = Math.cos(a.snake.angle - b.snake.angle) > Math.cos(0.20)
        consecutive = distance < 120 && aligned ? consecutive + 1 : 0
        longest = [longest, consecutive].max
      end
      assert_operator longest, :<, 40
      assert_operator farthest, :>, 65
    end
  end
end
