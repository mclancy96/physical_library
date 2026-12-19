class AddSeriesLookup < ActiveRecord::Migration[8.1]
  def change
    add_column :books, :series_checked_at, :datetime
    add_column :library_imports, :lookup_series, :boolean, null: false, default: true
  end
end
