# The whole library schema. Replaces the original 2024 migrations, which targeted Postgres/Heroku.
class CreateLibrary < ActiveRecord::Migration[8.1]
  def change
    create_table :members do |t|
      t.string :name, null: false
      t.string :email, null: false
      t.string :password_digest, null: false
      t.boolean :admin, null: false, default: false
      t.date :joined_on, null: false
      t.timestamps
      t.index :name, unique: true
      t.index :email, unique: true
    end

    create_table :sessions do |t|
      t.references :member, null: false, foreign_key: { on_delete: :cascade }
      t.string :ip_address
      t.string :user_agent
      t.timestamps
    end

    create_table :app_settings do |t|
      t.boolean :registration_open, null: false, default: false
      t.integer :loan_days, null: false, default: 30
      t.integer :reservation_days, null: false, default: 30
      t.integer :max_borrowings, null: false, default: 5
      t.integer :max_reservations, null: false, default: 5
      t.timestamps
    end

    create_table :dewey_codes do |t|
      t.integer :level, null: false
      t.string :code, null: false
      t.string :description
      t.timestamps
      t.index :code, unique: true
      t.index %i[level code]
    end

    create_table :authors do |t|
      t.string :name, null: false
      t.text :biography
      t.date :born_on
      t.references :created_by, foreign_key: { to_table: :members, on_delete: :nullify }
      t.references :updated_by, foreign_key: { to_table: :members, on_delete: :nullify }
      t.timestamps
      t.index :name, unique: true
    end

    create_table :genres do |t|
      t.string :name, null: false
      t.timestamps
      t.index :name, unique: true
    end

    create_table :books do |t|
      t.string :title, null: false
      t.string :subtitle
      t.integer :publication_year
      t.string :publisher
      t.string :isbn10
      t.string :isbn13
      t.integer :page_count
      t.string :shelf_location
      t.text :summary
      t.string :language
      t.references :dewey_code, foreign_key: { on_delete: :nullify }
      t.string :librarything_id
      t.string :openlibrary_id
      t.integer :copies, null: false, default: 1
      t.date :acquired_on
      # Added from a barcode scan whose ISBN Open Library didn't know: title/authors need filling in.
      t.boolean :needs_details, null: false, default: false
      t.references :created_by, foreign_key: { to_table: :members, on_delete: :nullify }
      t.references :updated_by, foreign_key: { to_table: :members, on_delete: :nullify }
      t.timestamps
      t.index :isbn10, unique: true, where: "isbn10 IS NOT NULL"
      t.index :isbn13, unique: true, where: "isbn13 IS NOT NULL"
      t.index :librarything_id, unique: true, where: "librarything_id IS NOT NULL"
      t.index :title
    end

    create_table :author_books do |t|
      t.references :author, null: false, foreign_key: { on_delete: :cascade }
      t.references :book, null: false, foreign_key: { on_delete: :cascade }
      t.integer :position, null: false, default: 0
      t.timestamps
      t.index %i[book_id author_id], unique: true
    end

    create_table :book_genres do |t|
      t.references :book, null: false, foreign_key: { on_delete: :cascade }
      t.references :genre, null: false, foreign_key: { on_delete: :cascade }
      t.timestamps
      t.index %i[book_id genre_id], unique: true
    end

    create_table :borrowings do |t|
      t.references :book, null: false, foreign_key: { on_delete: :cascade }
      t.references :member, null: false, foreign_key: { on_delete: :cascade }
      t.date :borrowed_on, null: false
      t.date :due_on, null: false
      t.date :returned_on
      t.references :created_by, foreign_key: { to_table: :members, on_delete: :nullify }
      t.references :updated_by, foreign_key: { to_table: :members, on_delete: :nullify }
      t.timestamps
      t.index %i[book_id returned_on]
    end

    create_table :reservations do |t|
      t.references :book, null: false, foreign_key: { on_delete: :cascade }
      t.references :member, null: false, foreign_key: { on_delete: :cascade }
      t.date :reserved_on, null: false
      t.date :expires_on, null: false
      t.integer :status, null: false, default: 0
      t.references :created_by, foreign_key: { to_table: :members, on_delete: :nullify }
      t.references :updated_by, foreign_key: { to_table: :members, on_delete: :nullify }
      t.timestamps
      t.index %i[book_id status]
    end

    create_table :likes do |t|
      t.references :member, null: false, foreign_key: { on_delete: :cascade }
      t.references :book, null: false, foreign_key: { on_delete: :cascade }
      t.timestamps
      t.index %i[member_id book_id], unique: true
    end

    create_table :read_statuses do |t|
      t.references :member, null: false, foreign_key: { on_delete: :cascade }
      t.references :book, null: false, foreign_key: { on_delete: :cascade }
      t.integer :status, null: false, default: 0
      t.date :started_on
      t.date :finished_on
      t.integer :last_page_read
      t.integer :rating
      t.text :notes
      t.references :created_by, foreign_key: { to_table: :members, on_delete: :nullify }
      t.references :updated_by, foreign_key: { to_table: :members, on_delete: :nullify }
      t.timestamps
      t.index %i[member_id book_id]
    end

    create_table :library_imports do |t|
      t.references :member, foreign_key: { on_delete: :nullify }
      t.string :filename
      t.integer :status, null: false, default: 0
      t.integer :total_count, null: false, default: 0
      t.integer :created_count, null: false, default: 0
      t.integer :updated_count, null: false, default: 0
      t.integer :failed_count, null: false, default: 0
      t.boolean :fetch_covers, null: false, default: true
      t.text :log
      t.datetime :finished_at
      t.timestamps
    end
  end
end
