class Author < ApplicationRecord
  include Auditable

  has_many :author_books, dependent: :destroy
  has_many :books, through: :author_books

  normalizes :name, with: ->(n) { n.squish }
  validates :name, presence: true, uniqueness: { case_sensitive: false }

  scope :alphabetical, -> { order(:name) }

  def self.named(name)
    name = name.to_s.squish
    return nil if name.blank?
    where("LOWER(name) = ?", name.downcase).first || create!(name: name)
  end

  # LibraryThing exports "Last, First"; show "First Last".
  def self.display_name(name)
    name = name.to_s.gsub(/[•·\u2022]/, " ").squish
    return name unless name.count(",") == 1
    last, first = name.split(",").map(&:strip)
    first.present? ? "#{first} #{last}" : last
  end
end
