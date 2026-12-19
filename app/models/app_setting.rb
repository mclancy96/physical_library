# Library-wide settings, edited by admins.
class AppSetting < ApplicationRecord
  validates :loan_days, :reservation_days, :max_borrowings, :max_reservations, numericality: { only_integer: true, greater_than: 0 }

  def self.current = first_or_create!
end
