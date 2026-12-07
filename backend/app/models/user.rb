class User < ApplicationRecord
  has_secure_password
  has_many :matches, dependent: :destroy

  before_validation :normalize_credentials

  validates :email,
            presence: true,
            uniqueness: { case_sensitive: false },
            format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :nickname,
            presence: true,
            uniqueness: { case_sensitive: false },
            length: { in: 3..20 },
            format: { with: /\A[a-zA-Z0-9_]+\z/ }
  validates :password, length: { minimum: 6 }, if: -> { password.present? }
  validates :password_confirmation, presence: true, on: :create
  validates :xp, :coins, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  def public_json
    { id:, email:, nickname:, xp:, coins: }
  end

  # Все выданные JWT содержат текущую session_version. После инкремента они больше не принимаются.
  def end_session!
    increment!(:session_version)
  end

  def award_match_xp!(match)
    update!(xp: xp + match.experience_reward)
  end

  private

  def normalize_credentials
    self.email = email.to_s.strip.downcase
    self.nickname = nickname.to_s.strip
  end
end
