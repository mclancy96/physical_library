class Book < ApplicationRecord
  include Auditable

  has_many :author_books, -> { order(:position) }, dependent: :destroy, inverse_of: :book
  has_many :authors, through: :author_books
  has_many :book_genres, dependent: :destroy
  has_many :genres, through: :book_genres
  has_many :likes, dependent: :destroy
  has_many :borrowings, dependent: :destroy
  has_many :reservations, dependent: :destroy
  has_many :read_statuses, dependent: :destroy
  has_many :taggings, dependent: :destroy
  belongs_to :dewey_code, optional: true
  belongs_to :series, optional: true
  belongs_to :publisher, optional: true
  belongs_to :shelf, optional: true
  after_save :drop_emptied_series
  after_save :seed_series_authors
  has_one_attached :cover_image do |attachable|
    attachable.variant :thumb, resize_to_limit: [ 200, 300 ], preprocessed: true
    attachable.variant :medium, resize_to_limit: [ 600, 900 ]
  end

  normalizes :isbn10, :isbn13, with: ->(v) { Isbn.clean(v).presence }
  normalizes :title, with: ->(t) { t.squish }

  before_validation :fill_isbns
  validates :title, presence: true
  validates :isbn10, uniqueness: true, allow_nil: true
  validates :isbn13, uniqueness: true, allow_nil: true
  validates :publication_year, numericality: { only_integer: true, less_than_or_equal_to: -> { Date.current.year + 1 } }, allow_nil: true
  validates :page_count, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
  validates :series_position, numericality: { greater_than: 0, less_than: 10_000 }, allow_nil: true
  validates :copies, numericality: { only_integer: true, greater_than: 0 }

  # Wishlist books are ones you want but don't own yet; everything else in the app is about owned books.
  scope :owned, -> { where(owned: true) }
  scope :wishlisted, -> { where(owned: false) }
  scope :alphabetical, -> { order(Arel.sql("LOWER(books.title)")) }

  def self.search(query)
    return all if query.blank?
    term = "%#{sanitize_sql_like(query.to_s.downcase.strip)}%"
    isbn = Isbn.clean(query)
    base = left_joins(:authors, :series, :shelf, :publisher)
    scope = base.where("LOWER(books.title) LIKE :t OR LOWER(books.subtitle) LIKE :t OR LOWER(authors.name) LIKE :t OR LOWER(series.name) LIKE :t OR LOWER(shelves.name) LIKE :t OR LOWER(publishers.name) LIKE :t", t: term)
    scope = scope.or(base.where(isbn13: Isbn.to13(isbn) || isbn)).or(base.where(isbn10: isbn)) if isbn.length >= 10
    scope.distinct
  end

  # The book with this ISBN, whichever form it was saved in.
  def self.find_by_isbn(value)
    isbn = Isbn.clean(value)
    return nil if isbn.blank?
    find_by(isbn13: Isbn.to13(isbn) || isbn) || find_by(isbn10: Isbn.to10(isbn) || isbn)
  end

  # The forms choose records by id. The *_names writers below exist for importers and lookups, which only have
  # text; each one resolves to a real record (authors by fuzzy match) and nothing is stored as a string.

  # Authors by id, in the order given (the first is the main author).
  def author_ids=(ids)
    ids = Array(ids).compact_blank.map(&:to_i).uniq
    self.author_books = Author.where(id: ids).index_by(&:id).values_at(*ids).compact.each_with_index.map { |a, i| AuthorBook.new(author: a, position: i) }
  end

  def author_names = authors.map(&:name).join(", ")
  def author_names=(value)
    names = value.to_s.split(/\s*[,;]\s*(?![^()]*\))/).map(&:squish).compact_blank
    matcher = AuthorMatcher.new
    self.author_ids = names.filter_map { |n| Author.named(n, matcher: matcher)&.id }
  end

  def genre_names = genres.map(&:name).join(", ")
  def genre_names=(value)
    self.genres = value.to_s.split(",").map(&:squish).compact_blank.uniq.map { |n| Genre.named(n) }
  end

  def series_name = series&.name
  def series_name=(value)
    self.series = Series.named(value)
    self.series_position = nil if series.nil?
  end

  def publisher_name = publisher&.name
  def publisher_name=(value)
    self.publisher = Publisher.named(value)
  end

  def shelf_name = shelf&.name
  def shelf_name=(value)
    self.shelf = Shelf.named(value)
  end

  # "Book 3" or "Book 2.5"
  def series_number = series_position && (series_position == series_position.to_i ? series_position.to_i : series_position.to_f)
  def series_label = series && [ series.name, (series_number && "book #{series_number}") ].compact.join(", ")

  # The books either side of this one in its series, for "previous / next" links.
  def series_neighbors
    return {} unless series && series_position
    siblings = series.books.where.not(series_position: nil).where.not(id: id)
    { previous: siblings.where("series_position < ?", series_position).order(series_position: :desc).first,
      next: siblings.where("series_position > ?", series_position).order(:series_position).first,
      total: series.books.count }
  end

  def active_borrowing = borrowings.active.order(:borrowed_on).last
  def active_reservation = reservations.active.order(:reserved_on).first
  def borrowed? = borrowings.active.exists?
  def reserved? = reservations.active.exists?
  def available? = !borrowed?
  def liked_by?(member) = member && likes.exists?(member: member)

  # Typed Dewey number ("813.54") → the most specific matching class.
  def dewey_number = dewey_code&.code
  def dewey_number=(value)
    self.dewey_code = value.blank? ? nil : DeweyCode.best_match(value)
  end

  def display_title = subtitle.present? ? "#{title}: #{subtitle}" : title

  private

  def fill_isbns
    self.isbn13 ||= Isbn.to13(isbn10) if isbn10.present?
    self.isbn10 ||= Isbn.to10(isbn13) if isbn13.present?
  end

  # A series that has no authors yet takes on this book's.
  def seed_series_authors
    return unless series && series.authors.none? && authors.any?
    series.author_ids = authors.map(&:id)
    series.save! if series.persisted?
  end

  # A series whose last book just moved elsewhere has nothing left to show.
  def drop_emptied_series
    old_id = saved_change_to_series_id&.first
    old = old_id && Series.find_by(id: old_id)
    old.destroy if old && !old.books.exists?
  end
end
