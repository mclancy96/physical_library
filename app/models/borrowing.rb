# A book lent to a member. Kept after it's returned, as lending history.
class Borrowing < ApplicationRecord
  include Auditable

  belongs_to :book
  belongs_to :member
  alias_method :borrower, :member

  validates :borrowed_on, :due_on, presence: true
  validate :book_available, on: :create

  scope :active, -> { where(returned_on: nil) }
  scope :returned, -> { where.not(returned_on: nil) }
  scope :overdue, ->(today = Date.current) { active.where(due_on: ...today) }

  def active? = returned_on.nil?
  def overdue?(today = Date.current) = active? && due_on < today
  def status = !active? ? "returned" : (overdue? ? "overdue" : "active")

  def return!(on: Date.current)
    update!(returned_on: on)
  end

  private

  def book_available
    errors.add(:book, "is already borrowed") if book && book.borrowings.active.where.not(id: id).exists?
  end
end
