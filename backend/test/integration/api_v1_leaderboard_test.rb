require "test_helper"

class ApiV1LeaderboardTest < ActionDispatch::IntegrationTest
  test "requires a valid session and returns the top 20 by best score" do
    leader = create_user(xp: 210)
    tied = create_user(email: "tied@example.test", nickname: "Tied")
    19.times { |i| create_user(email: "rank#{i}@example.test", nickname: "Rank_#{i}") }
    leader.matches.create!(game_uid: "lead-best", played_at: Time.current, score: 60, kills: 4, max_mass: 20)
    leader.matches.create!(game_uid: "lead-next", played_at: Time.current, score: 32, kills: 3, max_mass: 20)
    tied.matches.create!(game_uid: "tied-best", played_at: Time.current, score: 60, kills: 9, max_mass: 20)

    get "/api/v1/leaderboard"
    assert_response :unauthorized
    get "/api/v1/leaderboard", headers: auth_headers_for(leader)
    assert_response :ok
    entries = response.parsed_body.fetch("entries")
    assert_equal 20, entries.size
    assert_equal [leader.id, tied.id], entries.first(2).map { |entry| entry.fetch("id") }
    assert_equal({ "id" => leader.id, "nickname" => leader.nickname, "level" => 3,
      "best_score" => 60, "total_kills" => 7 }, entries.first)
    assert_equal [0, 0], entries.last.values_at("best_score", "total_kills")
  end
end
