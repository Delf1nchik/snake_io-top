require "test_helper"

class GameLoopTest < ActiveSupport::TestCase
  test "spawns the player, bots and food then advances a live tick" do
    state = Game::GameLoop.initial_state(room_id: "room-test", user_id: 1, nickname: "Player_1")
    starting_x = state.fetch("snakes").first.fetch("body").first.fetch("x")

    result = Game::GameLoop.tick!(state)

    assert_equal Game::GameLoop::BOT_COUNT + 1, state.fetch("snakes").length
    assert_equal Game::GameLoop::FOOD_COUNT, state.fetch("foods").length
    assert_equal 1, state.fetch("tick")
    assert_equal false, result.fetch(:finished)
    assert_operator state.fetch("snakes").first.fetch("body").first.fetch("x"), :>, starting_x
  end

  test "collecting food increases score and mass without changing food count" do
    state = Game::GameLoop.initial_state(room_id: "room-food", user_id: 1, nickname: "Player_1")
    player = state.fetch("snakes").first
    head = player.fetch("body").first
    state.fetch("foods")[0] = { "x" => head.fetch("x") + 4, "y" => head.fetch("y"), "value" => 3 }
    original_mass = player.fetch("mass")

    Game::GameLoop.tick!(state)

    updated_player = state.fetch("snakes").first
    assert_equal 3, updated_player.fetch("score")
    assert_equal original_mass + 3, updated_player.fetch("mass")
    assert_equal Game::GameLoop::FOOD_COUNT, state.fetch("foods").length
  end

  test "kills a player that crosses the map boundary" do
    state = Game::GameLoop.initial_state(room_id: "room-wall", user_id: 1, nickname: "Player_1")
    state.fetch("snakes")[0] = Game::Snake.spawn(
      id: "player-1", nickname: "Player_1", type: "player", color: "#a3e635",
      x: Game::Snake::RADIUS + 1, y: 1_200, angle: Math::PI, mass: 30
    ).to_h

    result = Game::GameLoop.tick!(state)

    assert result.fetch(:finished)
    assert_equal true, state.fetch("is_dead")
    assert_equal "finished", state.fetch("status")
    assert_equal "room-wall", state.fetch("death_result").fetch("game_uid")
  end
end
