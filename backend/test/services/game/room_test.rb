require "test_helper"

class Game::RoomTest < ActiveSupport::TestCase
  test "ignores delayed input after a newer sequence was applied" do
    state = Game::GameLoop.initial_state(room_id: "room-sequence-test", user_id: 1, nickname: "Tester")
    with_room_state = ->(_room_id, **_options, &block) { block.call(state) }

    Game::Store.stub(:with_room_state, with_room_state) do
      assert_equal :ok, Game::Room.apply_input("room-sequence-test", angle: 1.2, boost: true, sequence: 10)
      assert_equal :ok, Game::Room.apply_input("room-sequence-test", angle: 2.4, boost: false, sequence: 11)
      assert_equal :stale, Game::Room.apply_input("room-sequence-test", angle: 0.2, boost: true, sequence: 10)
    end

    player = state.fetch("snakes").find { |snake| snake.fetch("type") == "player" }
    assert_equal 11, state.fetch("last_input_sequence")
    assert_equal 2.4, player.fetch("desired_angle")
    assert_equal false, player.fetch("boost")
  end
end
