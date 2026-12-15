require_relative "../app/services/game_v2/cosmetics"

[
  ["Лайм", 0, "#a3e635"],
  ["Океан", 1, "#38bdf8"],
  ["Лаванда", 2, "#c084fc"],
  ["Корал", 4, "#fb5268"],
  ["Мята", 6, "#27f4bb"],
  ["Мандарин", 9, "#ff8938"],
  ["Глетчер", 14, "#e5f6ff"],
  ["Золото", 20, "#ffcf32"],
  *GameV2::Cosmetics::PATTERNS
].each do |name, price, color|
  Skin.find_or_initialize_by(name: name).update!(price:, color:)
end
