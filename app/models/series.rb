# A run of books ("The Dark Tower"). Books keep their place in it as series_position (1, 2, 2.5 …).
class Series < ApplicationRecord
  include Auditable

  has_many :books, dependent: :nullify

  normalizes :name, with: ->(n) { n.squish }
  validates :name, presence: true, uniqueness: { case_sensitive: false }

  scope :alphabetical, -> { order(Arel.sql("LOWER(series.name)")) }

  def self.named(name)
    name = name.to_s.squish
    return nil if name.blank?
    where("LOWER(name) = ?", name.downcase).first || create!(name: name)
  end

  def ordered_books
    books.order(Arel.sql("books.series_position IS NULL"), :series_position, Arel.sql("LOWER(books.title)"))
  end
end
