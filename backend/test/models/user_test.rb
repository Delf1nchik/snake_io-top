require "test_helper"

class UserTest < ActiveSupport::TestCase
  test "normalizes email and nickname before validation" do
    user = User.new(
      email: "  PLAYER@Example.test ",
      nickname: "  Player_1  ",
      password: "secret123",
      password_confirmation: "secret123"
    )

    assert user.valid?
    assert_equal "player@example.test", user.email
    assert_equal "Player_1", user.nickname
  end

  test "requires a valid email, unique nickname and confirmed password" do
    create_user
    duplicate = User.new(
      email: "PLAYER@example.test",
      nickname: "Player_1",
      password: "secret123",
      password_confirmation: "different"
    )

    assert_not duplicate.valid?
    assert_includes duplicate.errors.attribute_names, :email
    assert_includes duplicate.errors.attribute_names, :nickname
    assert_includes duplicate.errors.attribute_names, :password_confirmation
  end

  test "ends the current JWT session and awards XP from a match" do
    user = create_user
    match = Match.new(score: 120)
    token = JsonWebToken.encode(user)

    user.award_match_xp!(match)
    user.end_session!

    assert_equal 12, user.reload.xp
    assert_equal 1, user.session_version
    assert_equal 0, JsonWebToken.decode(token).fetch("ver")
  end
end
