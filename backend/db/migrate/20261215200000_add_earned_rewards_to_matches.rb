class AddEarnedRewardsToMatches < ActiveRecord::Migration[7.2]
  def change
    add_column :matches, :xp_earned, :integer
    add_column :matches, :coins_earned, :integer
  end
end
