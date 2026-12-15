module Authenticatable
  extend ActiveSupport::Concern

  def current_user
    return @current_user if defined?(@current_user)

    @current_user = JsonWebToken.authenticate(bearer_token)&.first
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

end
