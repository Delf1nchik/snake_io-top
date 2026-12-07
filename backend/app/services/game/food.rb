require "securerandom"

module Game
  class Food
    COLORS = %w[#fde047 #fb7185 #38bdf8 #c084fc #4ade80].freeze
    VALUE = 2

    def self.spawn(map)
      {
        "id" => SecureRandom.uuid,
        "x" => rand(80.0..(map.fetch("width") - 80.0)).round(2),
        "y" => rand(80.0..(map.fetch("height") - 80.0)).round(2),
        "color" => COLORS.sample,
        "value" => VALUE
      }
    end
  end
end
