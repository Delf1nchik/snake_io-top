class Match < ApplicationRecord
  belongs_to :user
  after_create_commit :publish_leaderboard_entry

  validates :game_uid, presence: true, uniqueness: true
  validates :score, :kills, :max_mass, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :played_at, presence: true

  def experience_reward
    [score.to_i / 10, 1].max
  end

  def coin_reward
    score.to_i / 10
  end

  def summary
    { id:, score:, kills:, max_mass:, played_at: played_at.iso8601,
      xp_earned: xp_earned || experience_reward, coins_earned: coins_earned || 0 }
  end

  private

  def publish_leaderboard_entry
    entry = Leaderboard.entries(user_id: user_id).first
    ActionCable.server.broadcast(Leaderboard::STREAM, entry) if entry
  rescue Redis::BaseError => error
    Rails.logger.warn("Action Cable: не удалось обновить рейтинг (#{error.class})")
  end
end
