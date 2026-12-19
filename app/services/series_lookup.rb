# Fills in missing series from Hardcover, one batch of ISBNs per request. Each book is asked about once:
# series_checked_at is stamped even when Hardcover knows nothing, so later runs only look at new books.
# Series already set on a book (by hand, or from its title) are never replaced.
class SeriesLookup
  LOCK = Mutex.new

  def self.pending = Book.where(series_id: nil, series_checked_at: nil).where.not(isbn13: nil)

  def initialize(client: Hardcover.new)
    @client = client
  end

  # Returns how many books got a series.
  def call(scope = self.class.pending)
    found = 0
    LOCK.synchronize do
      scope.where(series_id: nil, series_checked_at: nil).where.not(isbn13: nil).find_in_batches(batch_size: Hardcover::BATCH) do |books|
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
      if choice
        book.series = Series.named(choice.name)
        book.series_position = choice.position
        found += 1
      end
      book.series_checked_at = Time.current
      book.save!(validate: false)
    end
    found
  end
end
