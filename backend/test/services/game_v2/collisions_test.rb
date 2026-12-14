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
      assert_equal 5, arena.food.size
      assert_equal 5, arena.food.map(&:first).uniq.size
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
