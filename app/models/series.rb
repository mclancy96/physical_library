# A run of books ("The Dark Tower"). Books keep their place in it as series_position (1, 2, 2.5 …).
class Series < ApplicationRecord
  include Auditable
  include NamedRecord

  has_many :books, dependent: :nullify
  has_many :entries, -> { order(:position) }, class_name: "SeriesEntry", dependent: :destroy, inverse_of: :series
  has_many :series_authors, -> { order(:position) }, dependent: :destroy, inverse_of: :series
  has_many :authors, through: :series_authors

  normalizes :name, with: ->(n) { n.squish }
  validates :name, presence: true, uniqueness: { case_sensitive: false }

  scope :alphabetical, -> { order(Arel.sql("LOWER(series.name)")) }


  # Authors by id, in the order given (the first is the main author).
  def author_ids=(ids)
    ids = Array(ids).compact_blank.map(&:to_i).uniq
    self.series_authors = Author.where(id: ids).index_by(&:id).values_at(*ids).compact.each_with_index.map { |a, i| SeriesAuthor.new(author: a, position: i) }
  end

  # Books the series should have (per Hardcover) that aren't in the library, owned or wishlisted, and haven't been dismissed.
  def missing_entries
    have = books.to_a
    entries.shown.reject { |entry| have.any? { |book| entry.matched_by?(book) } }
  end

  def author_names = authors.map(&:name).to_sentence

  def ordered_books
    books.order(Arel.sql("books.series_position IS NULL"), :series_position, Arel.sql("LOWER(books.title)"))
  end
end
