require "time"

class RecordMatchJob < ApplicationJob
  queue_as :default

  def perform(user_id, result)
    user = User.find_by(id: user_id)
    return unless user

    score = result.fetch("score", 0).to_i
    kills = result.fetch("kills", 0).to_i
    max_mass = result.fetch("max_mass", 0).to_i
    game_uid = result.fetch("game_uid")
    played_at = Time.iso8601(result.fetch("played_at"))

    User.transaction do
      user.lock!
      next if Match.exists?(game_uid: game_uid)

      match = Match.create!(
        user: user,
        game_uid: game_uid,
        score: score,
        kills: kills,
        max_mass: max_mass,
        played_at: played_at
      )
      user.award_match_xp!(match)
    end
  rescue ActiveRecord::RecordNotUnique
    # Уникальный game_uid защищает начисление XP от повторной доставки задания.
    nil
  end
end
