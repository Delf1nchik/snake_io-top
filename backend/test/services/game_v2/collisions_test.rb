require "minitest/autorun"
require_relative "../../../app/services/game_v2/arena"

module GameV2
  class CollisionsTest < Minitest::Test
    def test_radius_counts_at_wall_and_death_stops_motion
      player = Snake.new(x: 3186, y: 1200)
      arena = Arena.new(snakes: [player], food_count: 0)
      arena.step!
      assert_equal :wall, player.death_reason
      final_head = player.head.dup
      arena.step!(boost: true)
      assert_equal final_head, player.head
      assert_equal 7, arena.food.size
      assert_in_delta 10, arena.food.sum { |item| item[4] }
      assert arena.food.all? { |item| item[5] == "player" }
      assert arena.food.all? { |_, x, y| x.between?(4, 3196) && y.between?(4, 2396) }
    end

    def test_head_to_body_is_order_independent
      [false, true].each do |reverse|
        attacker = Snake.new(x: 560, y: 527, angle: -Math::PI / 2)
        defender = Snake.new(x: 626, y: 500)
        pair = [attacker, defender]
        arena = Arena.new(snakes: reverse ? pair.reverse : pair, food_count: 0)
        arena.step!
        assert_equal :body_collision, attacker.death_reason
        assert defender.alive?
        assert_equal 1, defender.kills
      end
    end

    def test_heads_can_collide_between_ticks_during_boost
      player = Snake.new(x: 500, y: 500)
      other = Snake.new(x: 508, y: 521.5, angle: Math::PI)
      arena = Arena.new(snakes: [player, other], food_count: 0)
      arena.step!(boost: true)
      assert_operator Math.hypot(player.head.x - other.head.x, player.head.y - other.head.y), :>, 22
      assert_equal :head_collision, player.death_reason
      assert_equal :head_collision, other.death_reason
    end

    def test_swept_head_tangent_at_full_radius
      [22.0, 22.001].each do |gap|
        player = Snake.new(x: 500, y: 500)
        bot = Snake.new(x: 508, y: 500 + gap, angle: Math::PI)
        Arena.new(snakes: [player, bot], food_count: 0).step!(boost: true)
        if gap == 22.0
          assert_equal :head_collision, player.death_reason
          assert_equal :head_collision, bot.death_reason
        else
          assert player.alive?
          assert bot.alive?
        end
      end
    end

    def test_neck_contact_precedes_head_contact_in_the_same_tick
      [false, true].each do |reverse|
        player = Snake.new(x: 500, y: 500)
        bot = Snake.new(x: 494.48, y: 522.78, angle: -1.917)
        snakes = reverse ? [bot, player] : [player, bot]
        previous = snakes.to_h { |snake| [snake, snake.body.map(&:to_a)] }
        snakes.each(&:step!)
        assert_equal({ bot => :body_collision }, Collisions.new(previous).resolve)
      end
    end

    def test_player_dies_on_the_bots_neck_during_boost
      player = Snake.new(x: 501, y: 528, angle: -Math::PI / 2)
      bot = Snake.new(x: 514, y: 500)
      arena = Arena.new(snakes: [player, bot], food_count: 0)
      arena.step!(boost: true)
      assert_equal :body_collision, player.death_reason
      assert bot.alive?
    end

    def test_neck_contact_does_not_cancel_an_independent_simultaneous_head_impact
      player = Snake.new(x: 500, y: 500)
      bot = Snake.new(x: 486, y: 522, angle: -Math::PI / 2)
      opponent = Snake.new(x: 522, y: 500, angle: Math::PI)
      arena = Arena.new(snakes: [player, bot, opponent], food_count: 0)
      arena.step!
      assert_equal :head_collision, player.death_reason
      assert_equal :head_collision, opponent.death_reason
      assert_equal :body_collision, bot.death_reason
    end

    def test_close_parallel_trajectories_keep_the_visible_gap
      player = Snake.new(x: 500, y: 500)
      bot = Snake.new(x: 480, y: 522.005)
      arena = Arena.new(snakes: [player, bot], food_count: 0)
      20.times { arena.step! }
      assert player.alive?
      assert bot.alive?
    end

    def test_body_tangent_and_near_miss_at_the_head_radius
      # Вращающийся отрезок имеет касание только при t = 0.5,
      # его концы при этом находятся за пределами круга.
      a = [[6.0, 24.0], [-14.0, 20.0]]
      b = [[14.0, 20.0], [-6.0, 24.0]]
      assert_in_delta 0.5, SweptContact.capsule(a, b, 22), 1e-6
      a, b = [a, b].map { |motion| motion.map { |x, y| [x, y + 0.0001] } }
      assert_nil SweptContact.capsule(a, b, 22)
    end

    def test_tail_cap_contact_with_stationary_body_during_boost
      [22.0, 22.001].each do |gap|
        defender = Snake.new(x: 626, y: 500)
        attacker = Snake.new(x: 496, y: 500 + gap)
        prior = [attacker, defender].to_h { |snake| [snake, snake.body.map(&:to_a)] }
        attacker.step!(boost: true)
        expected = gap == 22.0 ? { attacker => :body_collision } : {}
        assert_equal expected, Collisions.new(prior).resolve
      end
    end

    def test_spawn_fits_inside_and_avoids_existing_body
      arena = Arena.new(food_count: 0)
      entrant = arena.add_snake
      assert_equal Config::INITIAL_MASS, entrant.mass
      assert_equal Config::INITIAL_LENGTH, entrant.body.size
      assert entrant.body.none? { |point| Collisions.outside?(point) }
      assert entrant.body.all? { |point| arena.snake.body.all? { |other| Math.hypot(point.x - other.x, point.y - other.y) > 22 } }
      arena.step!
      assert arena.snakes.all?(&:alive?)
    end

    def test_own_body_does_not_cause_death
      arena = Arena.new(food_count: 0)
      300.times do |index|
        arena.snake.target_angle = index * 0.18
        arena.step!
      end
      assert arena.snake.alive?
    end
  end
end
