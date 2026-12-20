# Personal collections: each member's own labels for books ("Cookbooks", "Kids", "Re-read this summer"). A tag belongs to
# one member, so nobody sees or changes anyone else's.
class CreateTags < ActiveRecord::Migration[8.1]
  def change
    create_table :tags do |t|
      t.references :member, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.timestamps
    end
    add_index :tags, "member_id, LOWER(name)", unique: true, name: "index_tags_on_member_and_lower_name"

    create_table :taggings do |t|
      t.references :tag, null: false, foreign_key: { on_delete: :cascade }
      t.references :book, null: false, foreign_key: { on_delete: :cascade }
      t.timestamps
    end
    add_index :taggings, %i[tag_id book_id], unique: true
  end
end
