require "test_helper"

class BotTest < ActiveSupport::TestCase
  test "steers toward the nearest food" do
    bot = Game::Bot.spawn(
      id: "bot-test", nickname: "Bot", type: "bot", color: "#fff",
      x: 1_600, y: 1_200, angle: 0, mass: 24
    )
    food = [{ "x" => 1_600, "y" => 1_600 }]

    bot.choose_direction!(food, Game::GameLoop::MAP)

    assert_in_delta Math::PI / 2, bot.desired_angle, 0.001
  end

  test "turns toward map center when it approaches a wall" do
    bot = Game::Bot.spawn(
      id: "bot-test", nickname: "Bot", type: "bot", color: "#fff",
      x: 120, y: 1_200, angle: Math::PI, mass: 24
    )

    bot.choose_direction!([{ "x" => 40, "y" => 1_200 }], Game::GameLoop::MAP)

    assert_in_delta 0, bot.desired_angle, 0.001
  end
end
