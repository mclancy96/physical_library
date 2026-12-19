# A member's place in line for a book that's currently borrowed.
class Reservation < ApplicationRecord
  include Auditable

  belongs_to :book
  belongs_to :member

  enum :status, { active: 0, fulfilled: 1, cancelled: 2, expired: 3 }

  validates :reserved_on, :expires_on, presence: true
  validate :one_active_per_member, on: :create

  def cancel! = update!(status: :cancelled)

  private

  def one_active_per_member
    errors.add(:base, "You already reserved this book") if book && Reservation.active.exists?(book: book, member: member)
  end
end
