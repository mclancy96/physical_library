# Finds the existing author a typed or imported name most likely means, so "Tolkien, J.R.R.", "J. R. R. Tolkien"
# and "JRR Tolkien" land on one author instead of three. Deliberately cautious: the last name has to agree
# (allowing one typo in long names), the first name has to agree or be initials of it, and when more than one
# author fits it matches none, because a wrong merge is worse than a duplicate you can merge later.
class AuthorMatcher
  Person = Struct.new(:id, :first, :last, :key)

  SUFFIXES = %w[jr sr ii iii iv md phd].freeze
  TITLES = %w[dr mr mrs ms prof sir dame].freeze
  PARTICLES = %w[van von de der den del della di da du la le el al bin ibn st].freeze

  # [first-name tokens, last name] for a name written either way round.
  def self.parse(name)
    text = Author.display_name(name).to_s
    text = ActiveSupport::Inflector.transliterate(text).downcase
    text = text.gsub(/(?<=\b[a-z])\.(?=[a-z])/, " ").delete(".").gsub(/[^a-z0-9\s-]/, " ").tr("-", " ")
    tokens = text.split.reject { |t| SUFFIXES.include?(t) || TITLES.include?(t) }
    return [ [], tokens.first.to_s ] if tokens.size <= 1
    cut = (1...tokens.size).find { |i| PARTICLES.include?(tokens[i]) } || tokens.size - 1
    [ tokens[0...cut], tokens[cut..].join(" ") ]
  end

  def self.person(id, name)
    first, last = parse(name)
    Person.new(id, first, last, (first + [ last ]).join(" "))
  end

  def initialize(authors = Author.pluck(:id, :name))
    @people = authors.map { |id, name| self.class.person(id, name) }
  end

  # The matching Author, or nil. Exact (ignoring case, punctuation and word order around a comma) wins first.
  def match(name)
    wanted = self.class.person(nil, name)
    return nil if wanted.last.blank?
    exact = @people.select { |p| p.key == wanted.key }
    return Author.find(exact.first.id) if exact.any?

    close = @people.select { |p| similar_last?(wanted.last, p.last) && compatible_first?(wanted.first, p.first) }
    close.one? ? Author.find(close.first.id) : nil
  end

  # Could these two people be the same author? Same test the matcher uses, for the duplicates page.
  def similar?(a, b)
    return false if a.last.blank? || b.last.blank?
    a.key == b.key || (similar_last?(a.last, b.last) && compatible_first?(a.first, b.first))
  end

  private

  def similar_last?(a, b)
    a == b || (a.size >= 7 && b.size >= 7 && levenshtein(a, b) <= 1)
  end

  def compatible_first?(a, b)
    return false if a.empty? || b.empty?
    return true if a.join == b.join
    return true if initials_of?(a, b) || initials_of?(b, a)
    a.first == b.first || (a.first.size >= 4 && b.first.size >= 4 && levenshtein(a.first, b.first) <= 1)
  end

  # "j r r" (or "jrr") are the initials of "john ronald reuel".
  def initials_of?(short, long)
    return false unless short.all? { |t| t.size == 1 } || (short.size == 1 && short.first.size <= 3)
    long.map { |t| t[0] }.join.start_with?(short.join)
  end

  def levenshtein(a, b)
    return b.size if a.empty?
    return a.size if b.empty?
    previous = (0..b.size).to_a
    a.each_char.with_index(1) do |ca, i|
      current = [ i ]
      b.each_char.with_index(1) { |cb, j| current << [ current[j - 1] + 1, previous[j] + 1, previous[j - 1] + (ca == cb ? 0 : 1) ].min }
      previous = current
    end
    previous.last
  end
end
