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

  test "requires an owner and integral non-negative match statistics" do
    match = Match.new(game_uid: "invalid-stats", played_at: Time.current, score: 0, kills: -1, max_mass: 4.5)

    assert_not match.valid?
    assert_includes match.errors.attribute_names, :user
    assert match.errors.of_kind?(:kills, :greater_than_or_equal_to)
    assert match.errors.of_kind?(:max_mass, :not_an_integer)
  end

  test "calculates coin rewards at multiples of ten" do
    {0 => 0, 9 => 0, 10 => 1, 19 => 1, 20 => 2}.each do |score, coins|
      assert_equal coins, Match.new(score: score).coin_reward
    end
  end

  test "summary uses saved rewards and falls back for older results" do
    match = Match.new(score: 120, played_at: Time.utc(2026, 12, 15, 15, 0, 0))
    assert_equal({ xp_earned: 12, coins_earned: 0 }, match.summary.slice(:xp_earned, :coins_earned))
    assert_equal "2026-12-15T15:00:00Z", match.summary.fetch(:played_at)

    match.assign_attributes(xp_earned: 0, coins_earned: 7)
    assert_equal({ xp_earned: 0, coins_earned: 7 }, match.summary.slice(:xp_earned, :coins_earned))
  end
end
