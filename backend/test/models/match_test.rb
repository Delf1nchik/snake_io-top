require "test_helper"

class MatchTest < ActiveSupport::TestCase
  test "calculates at least one XP and scales with score" do
    assert_equal 1, Match.new(score: 0).experience_reward
    assert_equal 12, Match.new(score: 120).experience_reward
  end

  test "belongs to its user and rejects negative results" do
    user = create_user
    match = Match.new(user: user, game_uid: "game-test", score: -1, kills: 0, max_mass: 30, played_at: Time.current)

    assert_not match.valid?
    assert_includes match.errors.attribute_names, :score
  end

  test "requires a unique game id and a played timestamp" do
    user = create_user
    attributes = { user: user, score: 100, kills: 1, max_mass: 40, played_at: Time.current }
    Match.create!(attributes.merge(game_uid: "same-game"))
    duplicate = Match.new(attributes.merge(game_uid: "same-game"))
    missing_timestamp = Match.new(attributes.merge(game_uid: "no-time", played_at: nil))

    assert_not duplicate.valid?
    assert_not missing_timestamp.valid?
    assert_includes missing_timestamp.errors.attribute_names, :played_at
  end
end
