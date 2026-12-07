class CreateUsers < ActiveRecord::Migration[7.2]
  def change
    create_table :users do |t|
      t.string :email, null: false
      t.string :password_digest, null: false
      t.string :nickname, null: false
      t.integer :xp, null: false, default: 0
      t.integer :coins, null: false, default: 0
      # Версия сессии кладётся в JWT. Выход увеличивает её, и старые токены перестают подходить.
      t.integer :session_version, null: false, default: 0

      t.timestamps
    end

    add_index :users, "lower(email)", unique: true, name: "index_users_on_lower_email"
    add_index :users, "lower(nickname)", unique: true, name: "index_users_on_lower_nickname"
  end
end
