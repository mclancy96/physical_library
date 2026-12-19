# A publisher a book points at (so "Penguin" is spelled, and renamed, in one place).
class Publisher < ApplicationRecord
  include Auditable
  include NamedRecord

  has_many :books, dependent: :nullify

  normalizes :name, with: ->(n) { n.squish }
  validates :name, presence: true, uniqueness: { case_sensitive: false }

  scope :alphabetical, -> { order(Arel.sql("LOWER(publishers.name)")) }
end
