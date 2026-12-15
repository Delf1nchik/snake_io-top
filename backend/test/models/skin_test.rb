require "test_helper"

class SkinTest < ActiveSupport::TestCase
  test "accepts a named skin with a hexadecimal color and non-negative price" do
    skin = Skin.new(name: "Тестовый лайм", price: 0, color: "#a3e635")

    assert skin.valid?
  end

  test "rejects invalid colors and negative prices" do
    skin = Skin.new(name: "Плохой цвет", price: -1, color: "lime")

    assert_not skin.valid?
    assert_includes skin.errors.attribute_names, :color
    assert_includes skin.errors.attribute_names, :price
  end
end
