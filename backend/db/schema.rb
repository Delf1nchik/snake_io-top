# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[7.2].define(version: 2026_12_16_000000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "plpgsql"

  create_table "matches", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "game_uid", null: false
    t.integer "score", default: 0, null: false
    t.integer "kills", default: 0, null: false
    t.integer "max_mass", default: 0, null: false
    t.datetime "played_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "xp_earned"
    t.integer "coins_earned"
    t.index ["game_uid"], name: "index_matches_on_game_uid", unique: true
    t.index ["user_id", "played_at"], name: "index_matches_on_user_id_and_played_at"
    t.index ["user_id"], name: "index_matches_on_user_id"
  end

  create_table "skins", force: :cascade do |t|
    t.string "name", null: false
    t.integer "price", default: 0, null: false
    t.string "color", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_skins_on_name", unique: true
  end

  create_table "skins_users", id: false, force: :cascade do |t|
    t.bigint "skin_id", null: false
    t.bigint "user_id", null: false
    t.index ["user_id", "skin_id"], name: "index_skins_users_on_user_id_and_skin_id", unique: true
  end

  create_table "users", force: :cascade do |t|
    t.string "email", null: false
    t.string "password_digest", null: false
    t.string "nickname", null: false
    t.integer "xp", default: 0, null: false
    t.integer "coins", default: 0, null: false
    t.integer "session_version", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "active_skin_id"
    t.index "lower((email)::text)", name: "index_users_on_lower_email", unique: true
    t.index "lower((nickname)::text)", name: "index_users_on_lower_nickname", unique: true
    t.index ["active_skin_id"], name: "index_users_on_active_skin_id"
    t.check_constraint "coins >= 0", name: "nonnegative_coins"
  end

  add_foreign_key "matches", "users"
  add_foreign_key "skins_users", "skins"
  add_foreign_key "skins_users", "users"
  add_foreign_key "users", "skins", column: "active_skin_id"
end
