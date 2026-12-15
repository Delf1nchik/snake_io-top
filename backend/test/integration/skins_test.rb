require "test_helper"

class SkinsTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(coins: 3)
    @headers = auth_headers_for(@user)
    @free = Skin.create!(name: "Free", price: 0, color: "#123456")
    @paid = Skin.create!(name: "Paid", price: 3, color: "#abcdef")
    @path = "/api/v1/skins/#{@paid.id}"
  end

  test "seeding patterns twice preserves inventory and the equipped skin" do
    seed = Rails.root.join("db/seeds.rb")
    load seed
    ocean = Skin.find_by!(name: "Океан")
    @user.purchase(ocean)
    @user.update!(active_skin: ocean)
    assert_no_difference "Skin.count" do
      load seed
    end
    assert_equal ocean, @user.reload.equipped_skin
    assert_equal [ocean.id], @user.skin_ids
    assert_equal 2, @user.coins
    GameV2::Cosmetics::PATTERNS.each do |name, price, color|
      assert_equal [price, color], Skin.find_by!(name: name).values_at(:price, :color)
    end
  end

  test "catalog, authorization, price and ownership are server controlled" do
    get "/api/v1/skins"
    assert_response :unauthorized
    get "/api/v1/skins", headers: @headers
    assert response.parsed_body["skins"].find { |row| row["id"] == @user.equipped_skin.id }.values_at("owned", "active").all?
    post "#{@path}/equip", headers: @headers
    assert_response :forbidden
    @user.update!(coins: 2)
    post "#{@path}/purchase", headers: @headers, params: { price: 0 }
    assert_response :unprocessable_entity
    assert_equal 2, @user.reload.coins
    assert_empty @user.skins
    post "/api/v1/skins/999999/purchase", headers: @headers
    assert_response :not_found
  end

  test "retries charge once and selected skin persists for one account" do
    2.times do
      post "#{@path}/purchase", headers: @headers
      assert_response :success
      assert_equal 0, response.parsed_body["coins"]
    end
    assert_equal [@paid], @user.reload.skins.to_a
    post "#{@path}/equip", headers: @headers
    assert_response :success
    assert_equal @paid, @user.reload.equipped_skin
    other = create_user(email: "b@example.test", nickname: "Another")
    post "#{@path}/equip", headers: auth_headers_for(other)
    assert_response :forbidden
    assert other.equipped_skin.price.zero?
    post "/api/v1/skins/#{@free.id}/equip", headers: @headers
    assert_equal @free, @user.reload.equipped_skin
    assert_equal 0, @user.coins
  end
end
