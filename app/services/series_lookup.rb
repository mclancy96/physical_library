# Fills in missing series from Hardcover, one batch of ISBNs per request. Each book is asked about once:
# series_checked_at is stamped even when Hardcover knows nothing, so later runs only look at new books.
# A series already set on a book (by hand, or from its title) is never replaced, except when overwrite: is
# on, which is only used for an admin's explicit "refresh this book".
class SeriesLookup
  LOCK = Mutex.new

  # recheck: false -> books never asked about. recheck: true -> asks again about every book that has no
  # series, and about books in a series that lack a book number.
  def self.pending(recheck: false)
    scope = Book.where.not(isbn13: nil)
    if recheck
      scope.where("books.series_id IS NULL OR books.series_position IS NULL")
    else
      scope.where(series_id: nil, series_checked_at: nil)
    end
  end

  def initialize(client: Hardcover.new, overwrite: false)
    @client = client
    @overwrite = overwrite
  end

  # Returns how many books got a series (or a book number).
  def call(scope = self.class.pending)
    found = 0
    LOCK.synchronize do
      scope.find_in_batches(batch_size: Hardcover::BATCH) do |books|
        found += apply(books, @client.series_for(books.map(&:isbn13)))
      end
    end
    found
  end

  private

  def apply(books, results)
    found = 0
    books.each do |book|
      choice = Hardcover.best(results[book.isbn13] || [])
      found += 1 if choice && assign(book, choice)
      book.series_checked_at = Time.current
      book.save!(validate: false)
    end
    found
  end

  def assign(book, choice)
    if book.series.nil? || @overwrite
      book.series = Series.named(choice.name)
      book.series.update_columns(hardcover_id: choice.id) if choice.id && book.series.hardcover_id.nil?
      book.series_position = choice.position
      true
    elsif book.series_position.nil? && choice.position && book.series.name.casecmp?(choice.name)
      book.series_position = choice.position
      true
    end
  end
end
