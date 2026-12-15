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

  test "requires a unique name and enforces the name length limit" do
    name = "A" * 40
    Skin.create!(name: name, color: "#123456")
    duplicate = Skin.new(name: name, color: "#abcdef")
    too_long = Skin.new(name: name + "B", color: "#abcdef")
    blank = Skin.new(name: "", color: "#abcdef")

    assert_not duplicate.valid?
    assert duplicate.errors.of_kind?(:name, :taken)
    assert_not too_long.valid?
    assert too_long.errors.of_kind?(:name, :too_long)
    assert_not blank.valid?
    assert blank.errors.of_kind?(:name, :blank)
  end

  test "rejects a fractional price" do
    skin = Skin.new(name: "Fractional price", price: 1.5, color: "#123456")

    assert_not skin.valid?
    assert skin.errors.of_kind?(:price, :not_an_integer)
  end
end
