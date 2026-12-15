class Leaderboard
  STREAM = "leaderboard"
  LIMIT = 20

  def self.entries(user_id: nil)
    players = User.left_joins(:matches).group("users.id")
      .select("users.id", "users.nickname", "users.xp",
        "COALESCE(MAX(matches.score), 0) AS best_score", "COALESCE(SUM(matches.kills), 0) AS total_kills")
      .order(best_score: :desc, id: :asc).limit(LIMIT)
    players = players.where(id: user_id) if user_id

    players.map do |user|
      { id: user.id, nickname: user.nickname, level: user.level,
        best_score: user.best_score.to_i, total_kills: user.total_kills.to_i }
    end
  end
end
