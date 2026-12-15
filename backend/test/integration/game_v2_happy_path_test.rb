require "test_helper"
require_relative "../support/game_v2_happy_path_arena"

class GameV2HappyPathTest < ActionDispatch::IntegrationTest
  test "a new player earns and spends coins and enters a new match with the equipped skin" do
    skip "Set GAME_V2_REDIS_TEST_URL to run against Redis" unless ENV["GAME_V2_REDIS_TEST_URL"]

    redis = GameV2::RedisStore.connection(ENV.fetch("GAME_V2_REDIS_TEST_URL"))
    prefix = "game_v2:test:#{SecureRandom.uuid}:"
    store = GameV2::RedisStore.new(redis: redis, prefix: prefix)
    skin = Skin.create!(name: "Happy path skin", price: 1, color: "#38bdf8")
    credentials = { email: "happy-path@example.test", password: "example-secret" }
    post "/api/v1/auth/register", params: credentials.merge(nickname: "Happy_Path",
      password_confirmation: credentials.fetch(:password)), as: :json
    assert_response :created
    assert_equal [0, 0], response.parsed_body.fetch("user").values_at("xp", "coins")
    post "/api/v1/auth/login", params: credentials, as: :json
    assert_response :ok
    @headers = { "Authorization" => "Bearer #{response.parsed_body.fetch('token')}" }

    arenas = [GameV2HappyPathArena.build, GameV2::Arena.new(food_count: 0)]
    scheduler_time = 0
    scheduler = GameV2::Scheduler.new(clock: -> { scheduler_time }, wait: ->(deadline) { scheduler_time = deadline })
    runner = GameV2::Runner.new(store: store, scheduler: scheduler)
    worker = GameV2::ResultsWorker.new(store: store)
    calls = 0
    first = second = nil
    GameV2::RedisStore.stub(:shared, store) do
      GameV2::Arena.stub(:new, ->(**) { arenas.shift || flunk("Unexpected arena") }) do
        assert runner.run {
          calls += 1
          case calls
          when 1
            first = start_match.fetch("room_id")
            post "/api/v2/game/#{first}/input", headers: @headers, params: { angle: 0.1, sequence: 1 }, as: :json
            assert_response :no_content
          when 2
            first_state = state(first)
            assert_equal 1, first_state.fetch("ack_sequence")
            assert_operator first_state.dig("snake", "body", 0, 1), :>, 1200
          when 55
            final = state(first)
            assert_equal ["wall", 12], final.values_at("death_reason", "score")
            get "/api/v2/game/#{first}/result", headers: @headers
            assert_response :accepted
            worker.drain
            get "/api/v2/game/#{first}/result", headers: @headers
            assert_response :ok
            assert_equal [12, 44, 1, 1], response.parsed_body.values_at("score", "max_mass", "xp_earned", "coins_earned")
            match_id = response.parsed_body.fetch("id")
            get "/api/v1/profile", headers: @headers
            assert_response :ok
            assert_equal [1, 1, 1], response.parsed_body.fetch("user").values_at("xp", "coins", "level")
            assert_equal [match_id, 12], response.parsed_body.fetch("recent_matches").sole.values_at("id", "score")

            post "/api/v1/skins/#{skin.id}/purchase", headers: @headers
            assert_response :ok
            assert_equal 0, response.parsed_body.fetch("coins")
            post "/api/v1/skins/#{skin.id}/equip", headers: @headers
            assert_response :ok
            selected = response.parsed_body.fetch("skins").find { |entry| entry["id"] == skin.id }
            assert_equal [true, true], selected.values_at("owned", "active")

            next_match = start_match
            second = next_match.fetch("room_id")
            refute_equal first, second
            assert_equal [skin.name, skin.color], next_match.values_at("skin_name", "skin_color")
          when 56
            assert_equal [second, 1, 0, nil], state(second).values_at("room_id", "tick", "score", "death_reason")
          end
          calls == 56
        }
      end
    end
  ensure
    if redis
      redis.scan_each(match: "#{prefix}*") { |key| redis.del(key) }
      redis.close
    end
  end

  private

  def start_match
    post "/api/v2/game/start", headers: @headers
    assert_response :created
    response.parsed_body
  end

  def state(room)
    get "/api/v2/game/#{room}/state", headers: @headers
    assert_response :ok
    response.parsed_body
  end
end
