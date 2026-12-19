# Publishers and shelves were free text on every book; they become records the book points at, so a name is
# spelled (and renamed) in one place. Series get their own authors, starting from the authors of their books.
#
# SQLite caution: Rails' add_reference(foreign_key:) / remove_column rebuild the whole books table, and
# dropping the old table fires ON DELETE CASCADE on everything that points at books (author links, genres,
# reading history, likes, loans). So the columns are added and dropped with SQLite's own ALTER TABLE, which
# changes the table in place.
class LinkPublishersShelvesAndSeriesAuthors < ActiveRecord::Migration[8.1]
  def up
    create_publishers_and_shelves
    create_table :series_authors do |t|
      t.references :series, null: false, foreign_key: true
      t.references :author, null: false, foreign_key: true
      t.integer :position, null: false, default: 0
      t.timestamps
      t.index %i[series_id author_id], unique: true
    end

    backfill_name_column(:publisher, :publishers, :publisher_id)
    backfill_name_column(:shelf_location, :shelves, :shelf_id)
    backfill_series_authors

    execute "ALTER TABLE books DROP COLUMN publisher"
    execute "ALTER TABLE books DROP COLUMN shelf_location"
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Publishers, shelves and series authors can't be turned back into text. Restore the database backup."
  end

  private

  def create_publishers_and_shelves
    %i[publishers shelves].each do |table|
      create_table table do |t|
        t.string :name, null: false
        t.references :created_by, foreign_key: { to_table: :members }
        t.references :updated_by, foreign_key: { to_table: :members }
        t.timestamps
        t.index "LOWER(name)", unique: true, name: "index_#{table}_on_lower_name"
      end
    end
    execute "ALTER TABLE books ADD COLUMN publisher_id integer REFERENCES publishers(id) ON DELETE SET NULL"
    execute "ALTER TABLE books ADD COLUMN shelf_id integer REFERENCES shelves(id) ON DELETE SET NULL"
    add_index :books, :publisher_id
    add_index :books, :shelf_id
  end

  # "Penguin" and "penguin " are one publisher; the first spelling seen is kept.
  def backfill_name_column(column, table, reference)
    rows = select_rows("SELECT id, #{column} FROM books WHERE #{column} IS NOT NULL AND TRIM(#{column}) <> ''")
    now = quote(Time.current.utc.to_fs(:db))
    rows.group_by { |_, name| name.to_s.squish.downcase }.each_value do |group|
      name = group.first[1].to_s.squish
      id = insert("INSERT INTO #{table} (name, created_at, updated_at) VALUES (#{quote(name)}, #{now}, #{now})")
      execute "UPDATE books SET #{reference} = #{id.to_i} WHERE id IN (#{group.map { |book_id, _| book_id.to_i }.join(',')})"
    end
  end

  # A series starts with every author who wrote one of its books, the most frequent first.
  def backfill_series_authors
    now = quote(Time.current.utc.to_fs(:db))
    rows = select_rows(<<~SQL)
      SELECT books.series_id, author_books.author_id
      FROM books JOIN author_books ON author_books.book_id = books.id
      WHERE books.series_id IS NOT NULL
      GROUP BY books.series_id, author_books.author_id
      ORDER BY books.series_id, COUNT(*) DESC, MIN(author_books.position), author_books.author_id
    SQL
    position = Hash.new(-1)
    rows.each do |series_id, author_id|
      execute "INSERT INTO series_authors (series_id, author_id, position, created_at, updated_at) VALUES (#{series_id.to_i}, #{author_id.to_i}, #{position[series_id] += 1}, #{now}, #{now})"
    end
  end
end
