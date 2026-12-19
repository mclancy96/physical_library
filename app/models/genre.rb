class Genre < ApplicationRecord
  has_many :book_genres, dependent: :destroy
  has_many :books, through: :book_genres

  normalizes :name, with: ->(n) { n.squish }
  validates :name, presence: true, uniqueness: { case_sensitive: false }

  def self.named(name)
    name = name.to_s.squish
    return nil if name.blank?
    where("LOWER(name) = ?", name.downcase).first || create!(name: name)
  end

  def self.ranked
    joins(:books).select("genres.*, COUNT(books.id) AS book_count").group("genres.id").order("book_count DESC, genres.name")
  end
end
