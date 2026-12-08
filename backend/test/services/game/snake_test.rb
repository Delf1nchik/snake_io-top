require "test_helper"

class SnakeTest < ActiveSupport::TestCase
  test "player completes a 90 degree turn in under half a second" do
    snake = Game::Snake.spawn(
      id: "snake-turn-rate-test", nickname: "Turn rate test", type: "player", color: "#fff",
      x: 500, y: 500, angle: 0, mass: 30
    )

    9.times do
      snake.set_input!(angle: Math::PI / 2, boost: false)
      snake.move!
    end

    assert_in_delta Math::PI / 2, snake.angle, 0.01
  end
  test "boost is substantially faster than normal movement" do
    normal = Game::Snake.spawn(
      id: "normal-speed", nickname: "Normal", type: "player", color: "#fff",
      x: 500, y: 500, angle: 0, mass: 30
    )
    boosted = Game::Snake.spawn(
      id: "boost-speed", nickname: "Boost", type: "player", color: "#fff",
      x: 500, y: 500, angle: 0, mass: 30
    )

    normal.move!
    boosted.set_input!(angle: 0, boost: true)
    boosted.move!

    normal_distance = Math.hypot(normal.head.fetch("x") - 500, normal.head.fetch("y") - 500)
    boosted_distance = Math.hypot(boosted.head.fetch("x") - 500, boosted.head.fetch("y") - 500)

    assert_operator boosted_distance, :>, normal_distance * 1.8
  end

  test "body follows a smooth turn while keeping even segment spacing" do
    snake = Game::Snake.spawn(
      id: "snake-turn-test", nickname: "Turn test", type: "player", color: "#fff",
      x: 500, y: 500, angle: 0, mass: 30
    )
    head_path = snake.body.map(&:dup)

    60.times do
      snake.set_input!(angle: Math::PI / 2, boost: false)
      snake.move!
      head_path.unshift(snake.head.dup)
    end

    assert_equal Game::Snake.segment_count(30), snake.body.length
    snake.body.each_cons(2) do |first, second|
      spacing = Math.hypot(second.fetch("x") - first.fetch("x"), second.fetch("y") - first.fetch("y"))
      assert_in_delta Game::Snake::BODY_SPACING, spacing, 0.02
    end

    maximum_path_error = snake.body.each_with_index.map do |segment, index|
      expected = point_at_distance(head_path, index * Game::Snake::BODY_SPACING)
      Math.hypot(segment.fetch("x") - expected.fetch("x"), segment.fetch("y") - expected.fetch("y"))
    end.max

    # Старая схема давала отклонение больше 100 единиц на таком же повороте.
    assert_operator maximum_path_error, :<, 7.0
  end

  private

  def point_at_distance(path, target_distance)
    walked = 0.0
    path.each_cons(2) do |newer, older|
      dx = older.fetch("x") - newer.fetch("x")
      dy = older.fetch("y") - newer.fetch("y")
      length = Math.hypot(dx, dy)
      next if length.zero?

      if walked + length >= target_distance
        ratio = (target_distance - walked) / length
        return { "x" => newer.fetch("x") + dx * ratio, "y" => newer.fetch("y") + dy * ratio }
      end

      walked += length
    end

    path.last
  end
end
