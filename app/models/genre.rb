class Genre < ApplicationRecord
  include NamedRecord
  has_many :book_genres, dependent: :destroy
  has_many :books, through: :book_genres

  normalizes :name, with: ->(n) { n.squish }
  validates :name, presence: true, uniqueness: { case_sensitive: false }


  def self.ranked
    joins(:books).select("genres.*, COUNT(books.id) AS book_count").group("genres.id").order("book_count DESC, genres.name")
  end
end
