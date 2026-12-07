module Authenticatable
  extend ActiveSupport::Concern

  def current_user
    return @current_user if defined?(@current_user)

    @current_user = user_from_token(bearer_token)
  end

  def authenticate_user!
    return if current_user

    render json: { error: "Нужно войти в аккаунт" }, status: :unauthorized
  end

  def session_payload(user)
    { token: JsonWebToken.encode(user), user: user.public_json }
  end

  private

  def bearer_token
    request.headers["Authorization"].to_s[/\ABearer (.+)\z/, 1]
  end

  # Токен жив, только если ver совпадает с session_version пользователя.
  # Logout поднимает версию, и тот же JWT на следующем запросе уже не пускает.
  def user_from_token(token)
    return nil if token.blank?

    payload = JsonWebToken.decode(token)
    user = User.find_by(id: payload["sub"])
    return nil unless user
    return nil unless payload["ver"].to_i == user.session_version

    user
  rescue JWT::DecodeError
    nil
  end
end
