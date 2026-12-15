require "test_helper"

class RecordMatchJobTest < ActiveSupport::TestCase
  include ActionCable::TestHelper
  test "persists the match and awards XP once" do
    user = create_user
    result = match_result(game_uid: "job-match", score: 120)

    assert_broadcast_on Leaderboard::STREAM,
      { id: user.id, nickname: user.nickname, level: 1, best_score: 120, total_kills: 2 } do
      RecordMatchJob.perform_now(user.id, result)
    end
    assert_no_broadcasts(Leaderboard::STREAM) { RecordMatchJob.perform_now(user.id, result) }

    assert_equal 1, Match.where(game_uid: "job-match").count
    assert_equal 12, user.reload.xp
    assert_equal 0, user.coins
  end

  test "GameV2 awards XP and coins once and derives the level from XP" do
    user = create_user(xp: 98, coins: 5)
    result = match_result(game_uid: "v2-match", score: 29).merge("game_version" => 2)

    2.times { RecordMatchJob.perform_now(user.id, result) }

    match = user.matches.sole
    assert_equal [29, 2, 45, 2, 2], [match.score, match.kills, match.max_mass, match.xp_earned, match.coins_earned]
    assert_in_delta Time.iso8601(result.fetch("played_at")).to_f, match.played_at.to_f, 0.001
    assert_equal [100, 7, 2], [user.reload.xp, user.coins, user.level]
  end

  test "a balance failure rolls back the saved match" do
    user = create_user
    result = match_result(game_uid: "v2-rollback", score: 29).merge("game_version" => 2)
    failure = ->(_match) { raise ActiveRecord::RecordInvalid, user }

    User.stub(:find_by, user) do
      user.stub(:award_match_progress!, failure) do
        assert_no_broadcasts Leaderboard::STREAM do
          assert_raises(ActiveRecord::RecordInvalid) { RecordMatchJob.perform_now(user.id, result) }
        end
      end
    end
    assert_not Match.exists?(game_uid: "v2-rollback")
    assert_equal [0, 0], [user.reload.xp, user.coins]
  end

  test "a score below ten still earns one XP and zero coins in GameV2" do
    user = create_user
    result = match_result(game_uid: "v2-no-coins", score: 9).merge("game_version" => 2)

    RecordMatchJob.perform_now(user.id, result)

    assert_equal [1, 0], [user.reload.xp, user.coins]
  end

  test "ignores results for deleted users" do
    result = match_result(game_uid: "orphan-match", score: 90)

    assert_nothing_raised { RecordMatchJob.perform_now(-1, result) }
    assert_not Match.exists?(game_uid: "orphan-match")
  end

  private

  def match_result(game_uid:, score:)
    {
      "game_uid" => game_uid,
      "score" => score,
      "kills" => 2,
      "max_mass" => 45,
      "played_at" => Time.current.iso8601
    }
  end
end
