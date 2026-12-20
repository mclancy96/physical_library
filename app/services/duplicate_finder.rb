# Names that probably mean the same thing, for the admin to merge: "J. R. R. Tolkien" and "JRR Tolkien", "Sci-Fi" and
# "SciFi", "the Penguin" and "Penguin". Only suggests; nothing is merged until an admin does it.
class DuplicateFinder
  Group = Struct.new(:kind, :records, :counts) do
    def ids = records.map(&:id)
  end

  # How many name comparisons the author check is allowed (it is quadratic); a very large catalog is only partly checked.
  AUTHOR_LIMIT = 4000

  def self.call = new.call

  def call
    { "author" => authors, "genre" => named(Genre, Genre.joins(:book_genres).group("genres.id").count("book_genres.id")),
      "publisher" => named(Publisher, Book.where.not(publisher_id: nil).group(:publisher_id).count),
      "shelf" => named(Shelf, Book.where.not(shelf_id: nil).group(:shelf_id).count) }
  end

  # Books with the same title and the same author, which are usually one book entered twice (a second copy is
  # better recorded in the book's "copies"). Books are never merged automatically: each may carry its own reading history.
  def books
    groups = Book.includes(:authors).group_by { |book| [ normalize(book.title), book.authors.map { |a| normalize(a.name) }.sort ] }
    groups.select { |(title, _), list| title.present? && list.size > 1 }.values
  end

  private

  def authors
    counts = AuthorBook.group(:author_id).count
    people = Author.order(:id).limit(AUTHOR_LIMIT).pluck(:id, :name)
    matcher = AuthorMatcher.new(people)
    persons = people.map { |id, name| AuthorMatcher.person(id, name) }
    clusters = cluster(persons.size) { |i, j| matcher.similar?(persons[i], persons[j]) }
    by_id = Author.where(id: people.map(&:first)).index_by(&:id)
    build_groups("author", clusters.map { |c| c.map { |i| by_id[persons[i].id] } }, counts)
  end

  def named(model, counts)
    records = model.order(:id).to_a
    keys = records.map { |r| normalize(r.name) }
    clusters = cluster(records.size) { |i, j| keys[i] == keys[j] || near?(keys[i], keys[j]) }
    build_groups(model.name.downcase, clusters.map { |c| c.map { |i| records[i] } }, counts)
  end

  def build_groups(kind, groups, counts)
    groups.map do |records|
      records = records.sort_by { |r| [ -counts.fetch(r.id, 0), r.name.downcase ] }
      Group.new(kind, records, counts)
    end.sort_by { |g| g.records.first.name.downcase }
  end

  # Union-find over pairs that look alike; only groups of two or more are returned.
  def cluster(size)
    parent = (0...size).to_a
    find = ->(x) { x = parent[x] = parent[parent[x]] while parent[x] != x; x }
    size.times do |i|
      ((i + 1)...size).each do |j|
        next if find.(i) == find.(j)
        parent[find.(i)] = find.(j) if yield(i, j)
      end
    end
    (0...size).group_by { |i| find.(i) }.values.select { |c| c.size > 1 }
  end

  def normalize(name)
    ActiveSupport::Inflector.transliterate(name.to_s).downcase.gsub(/\A(the|a|an)\s+/, "").gsub(/[^a-z0-9]/, "")
  end

  def near?(a, b)
    a.size >= 6 && b.size >= 6 && (a.size - b.size).abs <= 1 && levenshtein_within_one?(a, b)
  end

  def levenshtein_within_one?(a, b)
    return a == b if a == b
    short, long = a.size <= b.size ? [ a, b ] : [ b, a ]
    i = 0
    i += 1 while i < short.size && short[i] == long[i]
    return true if short.size == long.size && short[(i + 1)..] == long[(i + 1)..]
    long.size == short.size + 1 && short[i..] == long[(i + 1)..]
  end
end
