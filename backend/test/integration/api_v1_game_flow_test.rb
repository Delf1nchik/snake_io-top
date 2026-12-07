require "test_helper"

class ApiV1GameFlowTest < ActionDispatch::IntegrationTest
  test "authenticated player starts a match, sends input and polls state" do
    user = create_user
    token_headers = auth_headers_for(user)
    snapshot = {
      "id" => "room-test", "status" => "running", "is_dead" => false,
      "snakes" => [{ "id" => "player-#{user.id}", "type" => "player", "body" => [{ "x" => 1, "y" => 2 }] }],
      "foods" => []
    }
    room = Struct.new(:id, :snapshot).new("room-test", snapshot)

    Game::RoomRegistry.stub(:start_for, room) do
      post "/api/v1/game/start", headers: token_headers
    end
    assert_response :created
    assert_equal "room-test", response.parsed_body.fetch("room_id")

    Game::Store.stub(:active_room_id, "room-test") do
      Game::RoomRegistry.stub(:ensure_started, true) do
        Game::Room.stub(:apply_input, :ok) do
          post "/api/v1/game/input", params: { angle: 1.5, boost: true }, headers: token_headers, as: :json
        end
      end
    end
    assert_response :no_content

    Game::RoomRegistry.stub(:snapshot_for, { room_id: "room-test", state: snapshot }) do
      get "/api/v1/game/state", headers: token_headers
    end
    assert_response :success
    assert_equal false, response.parsed_body.dig("state", "is_dead")
  end

  test "returns an authentication error when player is signed out" do
    post "/api/v1/game/start"

    assert_response :unauthorized
  end

  test "rejects non-finite angles and returns not found without an active room" do
    user = create_user
    headers = auth_headers_for(user)

    post "/api/v1/game/input", params: { angle: "NaN", boost: false }, headers: headers, as: :json
    assert_response :unprocessable_entity

    Game::Store.stub(:active_room_id, nil) do
      post "/api/v1/game/input", params: { angle: 0, boost: false }, headers: headers, as: :json
    end
    assert_response :not_found
  end
end
