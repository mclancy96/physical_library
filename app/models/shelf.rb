# Where a book lives in the house ("Living room, top shelf").
class Shelf < ApplicationRecord
  include Auditable
  include NamedRecord

  has_many :books, dependent: :nullify

  normalizes :name, with: ->(n) { n.squish }
  validates :name, presence: true, uniqueness: { case_sensitive: false }

  scope :alphabetical, -> { order(Arel.sql("LOWER(shelves.name)")) }
end
