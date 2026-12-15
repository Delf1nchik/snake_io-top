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
      nickname: "pLaYeR_1",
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

  test "rejects malformed credentials and a password shorter than six characters" do
    user = User.new(email: "not-an-email", nickname: "Ник!",
      password: "short", password_confirmation: "short")

    assert_not user.valid?
    assert user.errors.of_kind?(:email, :invalid)
    assert user.errors.of_kind?(:nickname, :invalid)
    assert user.errors.of_kind?(:password, :too_short)
  end

  test "does not replace a password with spaces or require it when updating a profile" do
    user = create_user
    assert user.reload.update(nickname: "Player_2")

    assert_not user.update(password: "      ", password_confirmation: "      ")
    assert user.errors.of_kind?(:password, :blank)
    assert user.reload.authenticate("secret123")
  end

  test "accepts zero and rejects negative and fractional progress values" do
    user = create_user
    assert user.update(xp: 0, coins: 0)
    [-1, 0.5].each do |value|
      assert_not user.update(xp: value, coins: value)
      assert_includes user.errors.attribute_names, :xp
      assert_includes user.errors.attribute_names, :coins
    end
    assert_equal [0, 0], user.reload.values_at(:xp, :coins)
  end

  test "derives level at XP boundaries and adds recorded rewards to existing totals" do
    user = create_user(xp: 99, coins: 7)
    assert_equal 1, user.level

    user.award_match_progress!(Match.new(xp_earned: 1, coins_earned: 2))
    assert_equal [100, 9], user.reload.values_at(:xp, :coins)
    assert_equal 2, user.level
    assert_equal 2, User.new(xp: 199).level
    assert_equal 3, User.new(xp: 200).level
  end

  test "persisted matches belong to the user and are removed through the association" do
    user = create_user
    match = user.matches.create!(game_uid: "owned-match", played_at: Time.current)
    assert_equal user, match.reload.user
    assert_equal [match], user.reload.matches.to_a

    user.destroy!
    assert_not Match.exists?(match.id)
  end

  test "buys a skin at the exact balance and does not debit it twice" do
    user = create_user(coins: 3)
    skin = Skin.create!(name: "Exact balance", price: 3, color: "#123456")

    assert user.purchase(skin)
    assert_equal 0, user.reload.coins
    assert_equal [skin], user.skins.to_a
    assert user.owns_skin?(skin)
    assert_no_changes -> { [user.reload.coins, user.skin_ids] } do
      assert user.purchase(skin)
    end
  end

  test "does not modify the inventory or balance when coins are insufficient" do
    user = create_user(coins: 2)
    skin = Skin.create!(name: "Too expensive", price: 3, color: "#123456")

    assert_not user.purchase(skin)
    assert_equal 2, user.reload.coins
    assert_empty user.skins
  end

  test "database rejects a duplicate inventory entry even outside the purchase method" do
    user = create_user
    skin = Skin.create!(name: "Inventory index", price: 3, color: "#123456")
    user.skins << skin

    assert_raises(ActiveRecord::RecordNotUnique) do
      User.transaction(requires_new: true) { user.skins << skin }
    end
    assert_equal [skin], user.reload.skins.to_a
  end

  test "allows a free skin without inventory and rejects assigning an unowned paid skin" do
    user = create_user(coins: 3)
    paid = Skin.create!(name: "Locked", price: 3, color: "#123456")
    free = Skin.create!(name: "Free choice", price: 0, color: "#abcdef")

    assert_nil user.active_skin
    assert user.owns_skin?(free)
    assert user.update(active_skin: free)
    assert_empty user.skins
    assert_not user.update(active_skin: paid)
    assert user.errors.of_kind?(:active_skin, :invalid)
    assert_equal free, user.reload.equipped_skin

    assert user.purchase(paid)
    assert user.update(active_skin: paid)
    assert_equal paid, user.reload.equipped_skin
    assert user.update(active_skin: nil)
    assert_equal 0, user.reload.equipped_skin.price
  end
end
