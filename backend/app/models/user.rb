class User < ApplicationRecord
  has_secure_password
  has_many :matches, dependent: :destroy

  has_and_belongs_to_many :skins
  belongs_to :active_skin, class_name: "Skin", optional: true

  def owns_skin?(skin)
    skin.price.zero? || skins.exists?(skin.id)
  end

  def equipped_skin
    return active_skin if active_skin && owns_skin?(active_skin)

    Skin.find_by(price: 0)
  end

  def purchase(skin)
    # Та же блокировка, что при начислении наград. Повторный запрос увидит уже купленный скин.
    with_lock do
      next true if owns_skin?(skin)
      next false if coins < skin.price

      skins << skin
      update!(coins: coins - skin.price)
    end
  end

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
  validates :password, presence: true, length: { minimum: 6 }, unless: -> { password.to_s.empty? }
  validates :password_confirmation, presence: true, on: :create
  validates :xp, :coins, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :active_skin_available, if: :active_skin_changed?

  def public_json
    { id:, email:, nickname:, xp:, coins:, level: }
  end

  # Все выданные JWT содержат текущую session_version. После инкремента они больше не принимаются.
  def end_session!
    increment!(:session_version)
  end

  def level
    1 + xp / 100
  end

  def award_match_progress!(match)
    apply_match_progress!(match.xp_earned, match.coins_earned)
  end

  def award_match_xp!(match)
    apply_match_progress!(match.experience_reward, 0)
  end

  private

  def active_skin_available
    skin = active_skin
    return if skin.nil? && active_skin_id.nil?
    return if skin && owns_skin?(skin)

    errors.add(:active_skin, :invalid)
  end

  def apply_match_progress!(experience, earned_coins)
    update!(xp: xp + experience, coins: coins + earned_coins)
  end

  def normalize_credentials
    self.email = email.to_s.strip.downcase
    self.nickname = nickname.to_s.strip
  end
end
