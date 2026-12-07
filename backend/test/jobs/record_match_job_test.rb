require "test_helper"

class RecordMatchJobTest < ActiveSupport::TestCase
  test "persists the match and awards XP once" do
    user = create_user
    result = match_result(game_uid: "job-match", score: 120)

    RecordMatchJob.perform_now(user.id, result)
    RecordMatchJob.perform_now(user.id, result)

    assert_equal 1, Match.where(game_uid: "job-match").count
    assert_equal 12, user.reload.xp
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
