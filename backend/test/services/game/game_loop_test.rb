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

  test "spawns bots far enough from the player for a safe opening" do
    state = Game::GameLoop.initial_state(room_id: "room-spawn", user_id: 1, nickname: "Player_1")
    player_head = state.fetch("snakes").first.fetch("body").first

    bot_heads = state.fetch("snakes").drop(1).map { |snake| snake.fetch("body").first }
    nearest_bot_distance = bot_heads.map do |head|
      Math.hypot(head.fetch("x") - player_head.fetch("x"), head.fetch("y") - player_head.fetch("y"))
    end.min

    assert_operator nearest_bot_distance, :>, 800
  end

  test "bots steer away from nearby snake bodies before chasing food" do
    bot = Game::Bot.spawn(
      id: "bot-avoidance", nickname: "Avoidance test", type: "bot", color: "#fff",
      x: 500, y: 500, angle: 0, mass: 30
    )
    player = Game::Snake.spawn(
      id: "player-nearby", nickname: "Nearby player", type: "player", color: "#fff",
      x: 650, y: 600, angle: 0, mass: 30
    )
    food = [{ "x" => 900.0, "y" => 500.0, "value" => Game::Food::VALUE }]

    bot.choose_direction!(food, Game::GameLoop::MAP, [bot, player])

    assert_in_delta(-Math::PI / 2, bot.desired_angle, 0.1)
  end

  test "a dead snake leaves high-value food along its body" do
    bot = Game::Bot.spawn(
      id: "bot-loot", nickname: "Loot test", type: "bot", color: "#fff",
      x: 700, y: 700, angle: 0, mass: 36
    )
    expected_drop_count = (bot.body.length + Game::GameLoop::DEATH_DROP_STRIDE - 1) / Game::GameLoop::DEATH_DROP_STRIDE
    foods = []

    Game::GameLoop.send(:kill_snake!, bot, 10, foods)

    assert_equal expected_drop_count, foods.length
    assert foods.all? { |food| food.fetch("kind") == "death" && food.fetch("value") == Game::Food::DEATH_VALUE }
    assert_empty bot.body
    assert_not bot.alive
  end

  test "collecting food increases score and mass without changing food count" do
    state = Game::GameLoop.initial_state(room_id: "room-food", user_id: 1, nickname: "Player_1")
    player = state.fetch("snakes").first
    head = player.fetch("body").first
    state.fetch("foods").each_with_index do |food, index|
      # Убираем случайную еду из радиуса игрока, чтобы тест проверял только заданный корм.
      food["x"] = 80.0 + index
      food["y"] = 80.0
    end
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
