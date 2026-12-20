# One book a series is expected to contain, as listed by Hardcover. Not a book in the library: it's what lets the series
# page show the ones you don't have yet. "Dismissed" hides one you don't want (a novella you'll skip).
class SeriesEntry < ApplicationRecord
  belongs_to :series

  validates :title, :hardcover_book_id, :position, presence: true

  scope :shown, -> { where(dismissed: false) }

  def upcoming?(today = Date.current) = release_year.present? && release_year > today.year
  def number = position.to_i == position ? position.to_i : position.to_f

  # Is this entry already a book in the library (owned or on the wishlist)? By number, or by title for books with no number.
  def matched_by?(book)
    (book.series_position && book.series_position == position) || self.class.same_title?(book.title, title)
  end

  def self.same_title?(a, b)
    a, b = [ a, b ].map { |t| normalize(t) }
    return false if a.blank? || b.blank?
    a == b || (a.size >= 8 && b.size >= 8 && (a.include?(b) || b.include?(a)))
  end

  def self.normalize(title)
    ActiveSupport::Inflector.transliterate(title.to_s).downcase.sub(/\Athe\s+/, "").gsub(/[^a-z0-9]/, "")
  end
end
