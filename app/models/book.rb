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
  belongs_to :dewey_code, optional: true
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
  validates :copies, numericality: { only_integer: true, greater_than: 0 }

  scope :alphabetical, -> { order(Arel.sql("LOWER(books.title)")) }

  def self.search(query)
    return all if query.blank?
    term = "%#{sanitize_sql_like(query.to_s.downcase.strip)}%"
    isbn = Isbn.clean(query)
    scope = left_joins(:authors).where("LOWER(books.title) LIKE :t OR LOWER(books.subtitle) LIKE :t OR LOWER(authors.name) LIKE :t", t: term)
    scope = scope.or(left_joins(:authors).where(isbn13: Isbn.to13(isbn) || isbn)).or(left_joins(:authors).where(isbn10: isbn)) if isbn.length >= 10
    scope.distinct
  end

  # The book with this ISBN, whichever form it was saved in.
  def self.find_by_isbn(value)
    isbn = Isbn.clean(value)
    return nil if isbn.blank?
    find_by(isbn13: Isbn.to13(isbn) || isbn) || find_by(isbn10: Isbn.to10(isbn) || isbn)
  end

  def author_names = authors.map(&:name).join(", ")
  def author_names=(value)
    names = value.to_s.split(/\s*[,;]\s*(?![^()]*\))/).map(&:squish).compact_blank.uniq
    self.author_books = names.each_with_index.map { |n, i| AuthorBook.new(author: Author.named(n), position: i) }
  end

  def genre_names = genres.map(&:name).join(", ")
  def genre_names=(value)
    self.genres = value.to_s.split(",").map(&:squish).compact_blank.uniq.map { |n| Genre.named(n) }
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
end
