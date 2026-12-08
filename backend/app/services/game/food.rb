require "securerandom"

module Game
  class Food
    COLORS = %w[#fde047 #fb7185 #38bdf8 #c084fc #4ade80].freeze
    VALUE = 2
    DEATH_VALUE = VALUE * 5
    DEATH_COLOR = "#fb923c"

    def self.spawn(map)
      {
        "id" => SecureRandom.uuid,
        "x" => rand(80.0..(map.fetch("width") - 80.0)).round(2),
        "y" => rand(80.0..(map.fetch("height") - 80.0)).round(2),
        "color" => COLORS.sample,
        "value" => VALUE,
        "kind" => "normal"
      }
    end

    def self.death_drop(point)
      {
        "id" => SecureRandom.uuid,
        "x" => point.fetch("x").to_f.round(2),
        "y" => point.fetch("y").to_f.round(2),
        "color" => DEATH_COLOR,
        "value" => DEATH_VALUE,
        "kind" => "death"
      }
    end
  end
end
