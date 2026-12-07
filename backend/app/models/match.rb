class Match < ApplicationRecord
  belongs_to :user

  validates :game_uid, presence: true, uniqueness: true
  validates :score, :kills, :max_mass, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :played_at, presence: true

  def experience_reward
    [score.to_i / 10, 1].max
  end
end
