class AddSeries < ActiveRecord::Migration[8.1]
  def change
    create_table :series do |t|
      t.string :name, null: false
      t.references :created_by, foreign_key: { to_table: :members, on_delete: :nullify }
      t.references :updated_by, foreign_key: { to_table: :members, on_delete: :nullify }
      t.timestamps
    end
    add_index :series, "LOWER(name)", unique: true, name: "index_series_on_lower_name"

    add_reference :books, :series, foreign_key: { on_delete: :nullify }
    add_column :books, :series_position, :decimal, precision: 6, scale: 2
  end
end
