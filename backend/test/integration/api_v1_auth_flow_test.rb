require "test_helper"

class ApiV1AuthFlowTest < ActionDispatch::IntegrationTest
  test "registers, keeps the token usable after refresh, logs in and invalidates JWT on logout" do
    post "/api/v1/auth/register", params: {
      email: "new-player@example.test",
      nickname: "NewPlayer",
      password: "secret123",
      password_confirmation: "secret123"
    }, as: :json

    assert_response :created
    token = response.parsed_body.fetch("token")
    user_id = response.parsed_body.dig("user", "id")

    get "/api/v1/profile", headers: { "Authorization" => "Bearer #{token}" }
    assert_response :success
    assert_equal user_id, response.parsed_body.dig("user", "id")

    post "/api/v1/auth/login", params: { email: " NEW-PLAYER@example.test ", password: "secret123" }, as: :json
    assert_response :success
    assert_equal user_id, response.parsed_body.dig("user", "id")

    delete "/api/v1/auth/logout", headers: { "Authorization" => "Bearer #{token}" }
    assert_response :no_content

    get "/api/v1/profile", headers: { "Authorization" => "Bearer #{token}" }
    assert_response :unauthorized
  end

  test "rejects duplicate registration and invalid credentials" do
    create_user(email: "taken@example.test", nickname: "Taken_1")

    post "/api/v1/auth/register", params: {
      email: "TAKEN@example.test", nickname: "Another_1",
      password: "secret123", password_confirmation: "secret123"
    }, as: :json
    assert_response :unprocessable_entity

    post "/api/v1/auth/login", params: { email: "taken@example.test", password: "incorrect" }, as: :json
    assert_response :unauthorized
  end
end
