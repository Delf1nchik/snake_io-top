class AddSkinInventory < ActiveRecord::Migration[7.2]
  def change
    add_reference :users, :active_skin, foreign_key: { to_table: :skins }
    create_join_table :skins, :users, column_options: { foreign_key: true } do |t|
      t.index [:user_id, :skin_id], unique: true
    end
    add_check_constraint :users, "coins >= 0", name: "nonnegative_coins"
  end
end
