# What a series is supposed to contain, so the books you don't have yet can be shown. Hardcover's id for the series is
# kept on the series; each expected book is one row in series_entries.
class AddSeriesEntries < ActiveRecord::Migration[8.1]
  def change
    add_column :series, :hardcover_id, :integer
    add_column :series, :entries_checked_at, :datetime
    add_index :series, :hardcover_id

    create_table :series_entries do |t|
      t.references :series, null: false, foreign_key: { on_delete: :cascade }
      t.integer :hardcover_book_id, null: false
      t.decimal :position, precision: 6, scale: 2, null: false
      t.string :title, null: false
      t.string :author_name
      t.integer :release_year
      t.string :cover_url
      t.boolean :dismissed, default: false, null: false
      t.timestamps
    end
    add_index :series_entries, %i[series_id hardcover_book_id], unique: true
  end
end
