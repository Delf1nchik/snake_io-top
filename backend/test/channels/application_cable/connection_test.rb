require "test_helper"

module ApplicationCable
  class ConnectionTest < ActionCable::Connection::TestCase
    include TestUsers

    test "authenticates current JWT from the offered protocols" do
      user = create_user
      connect headers: { "Sec-WebSocket-Protocol" => protocols(JsonWebToken.encode(user)) }
      assert_equal user, connection.current_user
    end

    test "rejects a JWT revoked by logout" do
      user = create_user
      token = JsonWebToken.encode(user)
      user.end_session!
      assert_reject_connection { connect headers: { "Sec-WebSocket-Protocol" => protocols(token) } }
    end

    test "rejects missing invalid and expired credentials" do
      assert_reject_connection { connect }
      assert_reject_connection { connect headers: { "Sec-WebSocket-Protocol" => protocols("invalid") } }
      token = travel_to(8.days.ago) { JsonWebToken.encode(create_user) }
      assert_reject_connection { connect headers: { "Sec-WebSocket-Protocol" => protocols(token) } }
    end

    private

    def protocols(token)
      "actioncable-v1-json, bearer.#{token}"
    end
  end
end
