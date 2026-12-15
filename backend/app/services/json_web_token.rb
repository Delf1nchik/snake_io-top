class JsonWebToken
  ALGORITHM = "HS256"
  TTL = 7.days

  def self.encode(user)
    payload = {
      sub: user.id,
      ver: user.session_version,
      exp: TTL.from_now.to_i
    }
    JWT.encode(payload, secret, ALGORITHM)
  end

  def self.decode(token)
    JWT.decode(token, secret, true, { algorithm: ALGORITHM }).first
  end

  def self.authenticate(token)
    return if token.blank?

    payload = decode(token)
    user = User.find_by(id: payload["sub"], session_version: payload["ver"])
    [user, payload.fetch("exp")] if user
  rescue JWT::DecodeError, KeyError
    nil
  end

  def self.secret
    Rails.application.secret_key_base
  end
end
