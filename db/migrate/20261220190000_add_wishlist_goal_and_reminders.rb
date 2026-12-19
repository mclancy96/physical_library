class AddWishlistGoalAndReminders < ActiveRecord::Migration[8.1]
  def change
    # Books you want but don't own yet (your LibraryThing wishlist). Plain column adds only: no table rebuilds.
    add_column :books, :owned, :boolean, default: true, null: false
    add_index :books, :owned

    add_column :members, :reading_goal, :integer
    add_column :members, :reminder_time, :string, default: "09:00", null: false
    add_column :members, :last_reminded_on, :date

    # One row per phone or browser that agreed to receive notifications for a member.
    create_table :push_subscriptions do |t|
      t.references :member, null: false, foreign_key: true
      t.text :endpoint, null: false
      t.string :p256dh, null: false
      t.string :auth, null: false
      t.string :user_agent
      t.datetime :last_success_at
      t.integer :failures_count, default: 0, null: false
      t.references :created_by, foreign_key: { to_table: :members }
      t.references :updated_by, foreign_key: { to_table: :members }
      t.timestamps
    end
    add_index :push_subscriptions, :endpoint, unique: true
  end
end
