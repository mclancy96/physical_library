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

ActiveRecord::Schema[8.1].define(version: 2026_12_20_220000) do
  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "app_settings", force: :cascade do |t|
    t.boolean "registration_open", default: false, null: false
    t.integer "loan_days", default: 30, null: false
    t.integer "reservation_days", default: 30, null: false
    t.integer "max_borrowings", default: 5, null: false
    t.integer "max_reservations", default: 5, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "author_books", force: :cascade do |t|
    t.integer "author_id", null: false
    t.integer "book_id", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["author_id"], name: "index_author_books_on_author_id"
    t.index ["book_id", "author_id"], name: "index_author_books_on_book_id_and_author_id", unique: true
    t.index ["book_id"], name: "index_author_books_on_book_id"
  end

  create_table "authors", force: :cascade do |t|
    t.string "name", null: false
    t.text "biography"
    t.date "born_on"
    t.integer "created_by_id"
    t.integer "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_authors_on_created_by_id"
    t.index ["name"], name: "index_authors_on_name", unique: true
    t.index ["updated_by_id"], name: "index_authors_on_updated_by_id"
  end

  create_table "book_genres", force: :cascade do |t|
    t.integer "book_id", null: false
    t.integer "genre_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id", "genre_id"], name: "index_book_genres_on_book_id_and_genre_id", unique: true
    t.index ["book_id"], name: "index_book_genres_on_book_id"
    t.index ["genre_id"], name: "index_book_genres_on_genre_id"
  end

  create_table "books", force: :cascade do |t|
    t.string "title", null: false
    t.string "subtitle"
    t.integer "publication_year"
    t.string "isbn10"
    t.string "isbn13"
    t.integer "page_count"
    t.text "summary"
    t.string "language"
    t.integer "dewey_code_id"
    t.string "librarything_id"
    t.string "openlibrary_id"
    t.integer "copies", default: 1, null: false
    t.date "acquired_on"
    t.boolean "needs_details", default: false, null: false
    t.integer "created_by_id"
    t.integer "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "series_id"
    t.decimal "series_position", precision: 6, scale: 2
    t.datetime "series_checked_at"
    t.integer "publisher_id"
    t.integer "shelf_id"
    t.boolean "owned", default: true, null: false
    t.index ["created_by_id"], name: "index_books_on_created_by_id"
    t.index ["dewey_code_id"], name: "index_books_on_dewey_code_id"
    t.index ["isbn10"], name: "index_books_on_isbn10", unique: true, where: "isbn10 IS NOT NULL"
    t.index ["isbn13"], name: "index_books_on_isbn13", unique: true, where: "isbn13 IS NOT NULL"
    t.index ["librarything_id"], name: "index_books_on_librarything_id", unique: true, where: "librarything_id IS NOT NULL"
    t.index ["owned"], name: "index_books_on_owned"
    t.index ["publisher_id"], name: "index_books_on_publisher_id"
    t.index ["series_id"], name: "index_books_on_series_id"
    t.index ["shelf_id"], name: "index_books_on_shelf_id"
    t.index ["title"], name: "index_books_on_title"
    t.index ["updated_by_id"], name: "index_books_on_updated_by_id"
  end

  create_table "borrowings", force: :cascade do |t|
    t.integer "book_id", null: false
    t.integer "member_id"
    t.date "borrowed_on", null: false
    t.date "due_on", null: false
    t.date "returned_on"
    t.integer "created_by_id"
    t.integer "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "borrower_name"
    t.index ["book_id", "returned_on"], name: "index_borrowings_on_book_id_and_returned_on"
    t.index ["book_id"], name: "index_borrowings_on_book_id"
    t.index ["created_by_id"], name: "index_borrowings_on_created_by_id"
    t.index ["member_id"], name: "index_borrowings_on_member_id"
    t.index ["updated_by_id"], name: "index_borrowings_on_updated_by_id"
  end

  create_table "dewey_codes", force: :cascade do |t|
    t.integer "level", null: false
    t.string "code", null: false
    t.string "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_dewey_codes_on_code", unique: true
    t.index ["level", "code"], name: "index_dewey_codes_on_level_and_code"
  end

  create_table "genres", force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_genres_on_name", unique: true
  end

  create_table "library_imports", force: :cascade do |t|
    t.integer "member_id"
    t.string "filename"
    t.integer "status", default: 0, null: false
    t.integer "total_count", default: 0, null: false
    t.integer "created_count", default: 0, null: false
    t.integer "updated_count", default: 0, null: false
    t.integer "failed_count", default: 0, null: false
    t.boolean "fetch_covers", default: true, null: false
    t.text "log"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "lookup_series", default: true, null: false
    t.index ["member_id"], name: "index_library_imports_on_member_id"
  end

  create_table "likes", force: :cascade do |t|
    t.integer "member_id", null: false
    t.integer "book_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id"], name: "index_likes_on_book_id"
    t.index ["member_id", "book_id"], name: "index_likes_on_member_id_and_book_id", unique: true
    t.index ["member_id"], name: "index_likes_on_member_id"
  end

  create_table "members", force: :cascade do |t|
    t.string "name", null: false
    t.string "email", null: false
    t.string "password_digest", null: false
    t.boolean "admin", default: false, null: false
    t.date "joined_on", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "reading_goal"
    t.string "reminder_time", default: "09:00", null: false
    t.date "last_reminded_on"
    t.index ["email"], name: "index_members_on_email", unique: true
    t.index ["name"], name: "index_members_on_name", unique: true
  end

  create_table "publishers", force: :cascade do |t|
    t.string "name", null: false
    t.integer "created_by_id"
    t.integer "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "LOWER(name)", name: "index_publishers_on_lower_name", unique: true
    t.index ["created_by_id"], name: "index_publishers_on_created_by_id"
    t.index ["updated_by_id"], name: "index_publishers_on_updated_by_id"
  end

  create_table "push_subscriptions", force: :cascade do |t|
    t.integer "member_id", null: false
    t.text "endpoint", null: false
    t.string "p256dh", null: false
    t.string "auth", null: false
    t.string "user_agent"
    t.datetime "last_success_at"
    t.integer "failures_count", default: 0, null: false
    t.integer "created_by_id"
    t.integer "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_push_subscriptions_on_created_by_id"
    t.index ["endpoint"], name: "index_push_subscriptions_on_endpoint", unique: true
    t.index ["member_id"], name: "index_push_subscriptions_on_member_id"
    t.index ["updated_by_id"], name: "index_push_subscriptions_on_updated_by_id"
  end

  create_table "read_statuses", force: :cascade do |t|
    t.integer "member_id", null: false
    t.integer "book_id", null: false
    t.integer "status", default: 0, null: false
    t.date "started_on"
    t.date "finished_on"
    t.integer "last_page_read"
    t.integer "rating"
    t.text "notes"
    t.integer "created_by_id"
    t.integer "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id"], name: "index_read_statuses_on_book_id"
    t.index ["created_by_id"], name: "index_read_statuses_on_created_by_id"
    t.index ["member_id", "book_id"], name: "index_read_statuses_on_member_id_and_book_id"
    t.index ["member_id"], name: "index_read_statuses_on_member_id"
    t.index ["updated_by_id"], name: "index_read_statuses_on_updated_by_id"
  end

  create_table "reservations", force: :cascade do |t|
    t.integer "book_id", null: false
    t.integer "member_id", null: false
    t.date "reserved_on", null: false
    t.date "expires_on", null: false
    t.integer "status", default: 0, null: false
    t.integer "created_by_id"
    t.integer "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id", "status"], name: "index_reservations_on_book_id_and_status"
    t.index ["book_id"], name: "index_reservations_on_book_id"
    t.index ["created_by_id"], name: "index_reservations_on_created_by_id"
    t.index ["member_id"], name: "index_reservations_on_member_id"
    t.index ["updated_by_id"], name: "index_reservations_on_updated_by_id"
  end

  create_table "series", force: :cascade do |t|
    t.string "name", null: false
    t.integer "created_by_id"
    t.integer "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "hardcover_id"
    t.datetime "entries_checked_at"
    t.index "LOWER(name)", name: "index_series_on_lower_name", unique: true
    t.index ["created_by_id"], name: "index_series_on_created_by_id"
    t.index ["hardcover_id"], name: "index_series_on_hardcover_id"
    t.index ["updated_by_id"], name: "index_series_on_updated_by_id"
  end

  create_table "series_authors", force: :cascade do |t|
    t.integer "series_id", null: false
    t.integer "author_id", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["author_id"], name: "index_series_authors_on_author_id"
    t.index ["series_id", "author_id"], name: "index_series_authors_on_series_id_and_author_id", unique: true
    t.index ["series_id"], name: "index_series_authors_on_series_id"
  end

  create_table "series_entries", force: :cascade do |t|
    t.integer "series_id", null: false
    t.integer "hardcover_book_id", null: false
    t.decimal "position", precision: 6, scale: 2, null: false
    t.string "title", null: false
    t.string "author_name"
    t.integer "release_year"
    t.string "cover_url"
    t.boolean "dismissed", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["series_id", "hardcover_book_id"], name: "index_series_entries_on_series_id_and_hardcover_book_id", unique: true
    t.index ["series_id"], name: "index_series_entries_on_series_id"
  end

  create_table "sessions", force: :cascade do |t|
    t.integer "member_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["member_id"], name: "index_sessions_on_member_id"
  end

  create_table "shelves", force: :cascade do |t|
    t.string "name", null: false
    t.integer "created_by_id"
    t.integer "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "LOWER(name)", name: "index_shelves_on_lower_name", unique: true
    t.index ["created_by_id"], name: "index_shelves_on_created_by_id"
    t.index ["updated_by_id"], name: "index_shelves_on_updated_by_id"
  end

  create_table "taggings", force: :cascade do |t|
    t.integer "tag_id", null: false
    t.integer "book_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id"], name: "index_taggings_on_book_id"
    t.index ["tag_id", "book_id"], name: "index_taggings_on_tag_id_and_book_id", unique: true
    t.index ["tag_id"], name: "index_taggings_on_tag_id"
  end

  create_table "tags", force: :cascade do |t|
    t.integer "member_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "member_id, LOWER(name)", name: "index_tags_on_member_and_lower_name", unique: true
    t.index ["member_id"], name: "index_tags_on_member_id"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "author_books", "authors", on_delete: :cascade
  add_foreign_key "author_books", "books", on_delete: :cascade
  add_foreign_key "authors", "members", column: "created_by_id", on_delete: :nullify
  add_foreign_key "authors", "members", column: "updated_by_id", on_delete: :nullify
  add_foreign_key "book_genres", "books", on_delete: :cascade
  add_foreign_key "book_genres", "genres", on_delete: :cascade
  add_foreign_key "books", "dewey_codes", on_delete: :nullify
  add_foreign_key "books", "members", column: "created_by_id", on_delete: :nullify
  add_foreign_key "books", "members", column: "updated_by_id", on_delete: :nullify
  add_foreign_key "books", "publishers", on_delete: :nullify
  add_foreign_key "books", "series", on_delete: :nullify
  add_foreign_key "books", "shelves", on_delete: :nullify
  add_foreign_key "borrowings", "books", on_delete: :cascade
  add_foreign_key "borrowings", "members", column: "created_by_id", on_delete: :nullify
  add_foreign_key "borrowings", "members", column: "updated_by_id", on_delete: :nullify
  add_foreign_key "borrowings", "members", on_delete: :cascade
  add_foreign_key "library_imports", "members", on_delete: :nullify
  add_foreign_key "likes", "books", on_delete: :cascade
  add_foreign_key "likes", "members", on_delete: :cascade
  add_foreign_key "publishers", "members", column: "created_by_id"
  add_foreign_key "publishers", "members", column: "updated_by_id"
  add_foreign_key "push_subscriptions", "members"
  add_foreign_key "push_subscriptions", "members", column: "created_by_id"
  add_foreign_key "push_subscriptions", "members", column: "updated_by_id"
  add_foreign_key "read_statuses", "books", on_delete: :cascade
  add_foreign_key "read_statuses", "members", column: "created_by_id", on_delete: :nullify
  add_foreign_key "read_statuses", "members", column: "updated_by_id", on_delete: :nullify
  add_foreign_key "read_statuses", "members", on_delete: :cascade
  add_foreign_key "reservations", "books", on_delete: :cascade
  add_foreign_key "reservations", "members", column: "created_by_id", on_delete: :nullify
  add_foreign_key "reservations", "members", column: "updated_by_id", on_delete: :nullify
  add_foreign_key "reservations", "members", on_delete: :cascade
  add_foreign_key "series", "members", column: "created_by_id", on_delete: :nullify
  add_foreign_key "series", "members", column: "updated_by_id", on_delete: :nullify
  add_foreign_key "series_authors", "authors"
  add_foreign_key "series_authors", "series"
  add_foreign_key "series_entries", "series", on_delete: :cascade
  add_foreign_key "sessions", "members", on_delete: :cascade
  add_foreign_key "shelves", "members", column: "created_by_id"
  add_foreign_key "shelves", "members", column: "updated_by_id"
  add_foreign_key "taggings", "books", on_delete: :cascade
  add_foreign_key "taggings", "tags", on_delete: :cascade
  add_foreign_key "tags", "members", on_delete: :cascade
end
