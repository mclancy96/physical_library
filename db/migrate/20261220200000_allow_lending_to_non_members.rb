# A book can now be lent to someone who isn't a member (a friend, a neighbour): the loan keeps their name instead of a
# member. So a loan's member becomes optional and gets a borrower_name beside it.
#
# Making member_id optional means SQLite has to rebuild the borrowings table. Rebuilding while foreign keys are enforced
# can fire delete rules, so this switches enforcement off first (that only works outside a transaction, hence
# disable_ddl_transaction!), checks nothing was left dangling, and only then switches it back on. Every existing loan keeps
# its row, id and dates.
class AllowLendingToNonMembers < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_column :borrowings, :borrower_name, :string

    before = select_value("SELECT COUNT(*) FROM borrowings").to_i
    execute "PRAGMA foreign_keys = OFF"
    begin
      change_column_null :borrowings, :member_id, true
      problems = select_rows("PRAGMA foreign_key_check")
      raise "Foreign keys are inconsistent after rebuilding borrowings: #{problems.first(5).inspect}" if problems.any?
    ensure
      execute "PRAGMA foreign_keys = ON"
    end
    raise "Loans changed while rebuilding the borrowings table" if select_value("SELECT COUNT(*) FROM borrowings").to_i != before
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Loans to non-members can't go back to requiring a member"
  end
end
