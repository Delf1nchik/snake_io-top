class LeaderboardChannel < ApplicationCable::Channel
  def subscribed
    return reject unless User.exists?(id: current_user.id, session_version: current_user.session_version)

    stream_from Leaderboard::STREAM, coder: ActiveSupport::JSON do |entry|
      if connection.session_expired?
        connection.close(reason: "unauthorized", reconnect: false)
      else
        transmit(entry)
      end
    end
  end
end
