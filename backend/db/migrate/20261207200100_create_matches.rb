class CreateMatches < ActiveRecord::Migration[7.2]
  def change
    create_table :matches do |t|
      t.references :user, null: false, foreign_key: true
      t.string :game_uid, null: false
      t.integer :score, null: false, default: 0
      t.integer :kills, null: false, default: 0
      t.integer :max_mass, null: false, default: 0
      t.datetime :played_at, null: false

      t.timestamps
    end

    add_index :matches, :game_uid, unique: true
    add_index :matches, %i[user_id played_at]
  end
end
