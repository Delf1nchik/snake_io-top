module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user

    def connect
      # Браузер предлагает JWT отдельным подпротоколом, чтобы он не попал в URL.
      protocols = request.get_header("HTTP_SEC_WEBSOCKET_PROTOCOL").to_s.split(",").map(&:strip)
      bearer = protocols.find { |protocol| protocol.start_with?("bearer.") }
      user, @expires_at = JsonWebToken.authenticate(bearer&.delete_prefix("bearer."))
      self.current_user = user || reject_unauthorized_connection
    end

    def session_expired?
      Time.current.to_i >= @expires_at
    end
  end
end
