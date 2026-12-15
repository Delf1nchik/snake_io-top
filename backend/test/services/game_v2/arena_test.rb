require "minitest/autorun"
require_relative "../../../app/services/game_v2/arena"

module GameV2
  class ArenaTest < Minitest::Test
    def setup
      @arena = Arena.new(food_count: 0)
      @snake = @arena.snake
    end

    def test_initial_geometry_and_one_second_of_straight_motion
      assert_equal 10, @snake.body.size
      assert_equal 0.05, Config::STEP_SECONDS
      @snake.body.each_with_index do |point, index|
        assert_equal 1600 - 14 * index, point.x
        assert_equal 1200, point.y
      end
      Config::TICK_HZ.times { @arena.step! }
      assert_equal 20, @arena.tick
      assert_in_delta 1704, @snake.head.x, 1e-8
      assert_equal 1200, @snake.head.y
      @snake.body.each_cons(2) { |a, b| assert_in_delta 14, distance(a, b), 1e-8 }
    end

    def test_turn_limit_and_constant_speed
      @snake.target_angle = Math::PI / 2
      9.times do |index|
        previous = @snake.head.dup
        @arena.step!
        assert_in_delta [0.18 * (index + 1), Math::PI / 2].min, @snake.angle, 1e-10
        assert_in_delta Config::SPEED * Config::STEP_SECONDS, distance(previous, @snake.head), 1e-10
      end
    end

    def test_shortest_arc_across_zero_in_both_directions
      @snake.target_angle = -0.1
      @arena.step!
      assert_in_delta 2 * Math::PI - 0.1, @snake.angle, 1e-10
      @snake.target_angle = 2 * Math::PI + 0.1
      @arena.step!
      assert_in_delta 0.08, @snake.angle, 1e-10
      @arena.step!
      assert_in_delta 0.1, @snake.angle, 1e-10
      @snake.target_angle = -0.1
      @arena.step!
      assert_in_delta 2 * Math::PI - 0.08, @snake.angle, 1e-10
    end

    def test_invalid_input_does_not_corrupt_heading
      [Float::NAN, Float::INFINITY, nil].each do |value|
        assert_raises(ArgumentError) { @snake.target_angle = value }
      end
      assert_equal 0, @snake.target_angle
    end

    def test_each_segment_stays_at_its_path_distance_through_turns
      path = @snake.body.map(&:dup)
      120.times do |index|
        @snake.target_angle = Math.sin(index * 0.12) * 2.5
        @arena.step!
        path.unshift(@snake.head.dup)
        assert_equal 10, @snake.body.size
        @snake.body.each_with_index do |point, segment|
          # Суммируем реальные длины пройденных отрезков независимо от частоты тиков.
          expected = point_on_path(path, segment * 14.0)
          assert_in_delta expected.x, point.x, 1e-8
          assert_in_delta expected.y, point.y, 1e-8
        end
      end
    end

    def test_bounded_history_and_reused_points
      history = @snake.instance_variable_get(:@history)
      assert_equal 214, history.length
      history_ids = history.map(&:object_id)
      body_ids = @snake.body.map(&:object_id)
      10_000.times { @arena.step! }
      assert_same history, @snake.instance_variable_get(:@history)
      assert_equal history_ids, history.map(&:object_id)
      assert_equal body_ids, @snake.body.map(&:object_id)
    end

    def test_identical_commands_reproduce_every_step
      other = Arena.new(food_count: 0)
      random = Random.new(42)
      200.times do
        target = random.rand * 2 * Math::PI
        @snake.target_angle = other.snake.target_angle = target
        @arena.step!
        other.step!
        assert_equal @snake.body, other.snake.body
        assert_equal @snake.angle, other.snake.angle
      end
    end

    private

    def distance(a, b)
      Math.hypot(a.x - b.x, a.y - b.y)
    end

    def point_on_path(path, remaining)
      path.each_cons(2) do |a, b|
        length = distance(a, b)
        if remaining <= length + 1e-9
          ratio = remaining / length
          return Snake::Point.new(a.x + (b.x - a.x) * ratio, a.y + (b.y - a.y) * ratio)
        end
        remaining -= length
      end
      flunk "Недостаточно точек пути для проверки хвоста"
    end
  end
end
