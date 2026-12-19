class Author < ApplicationRecord
  include Auditable
  include NamedRecord

  has_many :author_books, dependent: :destroy
  has_many :books, through: :author_books
  has_many :series_authors, dependent: :destroy
  has_many :series, through: :series_authors

  normalizes :name, with: ->(n) { n.squish }
  validates :name, presence: true, uniqueness: { case_sensitive: false }

  scope :alphabetical, -> { order(Arel.sql("LOWER(authors.name)")) }

  # For importers and lookups, which only have a name: the closest existing author (see AuthorMatcher), else a
  # new one. The book and series forms pick authors by id and never come through here.
  def self.named(name, matcher: nil)
    name = display_name(name).to_s.squish
    return nil if name.blank?
    found = find_by_name_ignoring_case(name)
    return found if found

    found = (matcher || AuthorMatcher.new).match(name)
    if found
      Current.fuzzy_author_matches = Array(Current.fuzzy_author_matches) << "#{name} -> #{found.name}"
      return found
    end
    create!(name: name)
  end

  # Exactly this name (ignoring case), never a lookalike: what is typed into "add a new author" is what is made.
  def self.exact(name)
    name = name.to_s.squish
    return nil if name.blank?
    find_by_name_ignoring_case(name) || create!(name: name)
  end

  # LibraryThing exports "Last, First"; show "First Last".
  def self.display_name(name)
    name = name.to_s.gsub(/[•·\u2022]/, " ").squish
    return name unless name.count(",") == 1
    last, first = name.split(",").map(&:strip)
    first.present? ? "#{first} #{last}" : last
  end
end
