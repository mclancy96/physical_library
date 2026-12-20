# A book lent to a member. Kept after it's returned, as lending history.
class Borrowing < ApplicationRecord
  include Auditable

  belongs_to :book
  # Lent either to a member, or to someone outside the household, kept by name.
  belongs_to :member, optional: true

  normalizes :borrower_name, with: ->(n) { n.to_s.squish.presence }
  validates :borrowed_on, :due_on, presence: true
  validate :one_borrower
  validate :book_available, on: :create

  scope :active, -> { where(returned_on: nil) }
  scope :returned, -> { where.not(returned_on: nil) }
  scope :overdue, ->(today = Date.current) { active.where(due_on: ...today) }

  def borrower_label = member&.name || borrower_name
  def outsider? = member_id.nil?

  def active? = returned_on.nil?
  def overdue?(today = Date.current) = active? && due_on < today
  def status = !active? ? "returned" : (overdue? ? "overdue" : "active")

  def return!(on: Date.current)
    update!(returned_on: on)
  end

  private

  def one_borrower
    errors.add(:base, "Say who borrowed it.") if member_id.nil? && borrower_name.blank?
    errors.add(:base, "A loan is to a member or to a name, not both.") if member_id && borrower_name.present?
  end

  def book_available
    errors.add(:book, "is already borrowed") if book && book.borrowings.active.where.not(id: id).exists?
  end
end
