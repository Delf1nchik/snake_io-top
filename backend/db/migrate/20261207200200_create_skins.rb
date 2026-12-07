class CreateSkins < ActiveRecord::Migration[7.2]
  def change
    create_table :skins do |t|
      t.string :name, null: false
      t.integer :price, null: false, default: 0
      t.string :color, null: false

      t.timestamps
    end

    add_index :skins, :name, unique: true
  end
end
