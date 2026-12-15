require "test_helper"

class LeaderboardChannelTest < ActionCable::Channel::TestCase
  include TestUsers

  test "streams the leaderboard for a current session" do
    stub_connection current_user: create_user
    subscribe
    assert subscription.confirmed?
    assert_has_stream Leaderboard::STREAM
    unsubscribe
    assert_no_streams
  end

  test "rejects a stale session" do
    user = create_user
    stale = User.find(user.id)
    user.end_session!
    stub_connection current_user: stale
    subscribe
    assert subscription.rejected?
  end
end
