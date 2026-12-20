# Learns which books each series should have, so the series page can show the ones you don't own. Two steps, both
# gentle on Hardcover (one request links up to 50 series, then one request per series, paced):
#   link:  find Hardcover's id for each of your series, from the ISBN of one of its books
#   fetch: ask for the series' books and keep them as SeriesEntry rows
# A series is asked about once and again only when `recheck` is on or its list is over a month old. A failure part way
# leaves the rest for next time.
class SeriesGaps
  LOCK = Mutex.new
  STALE_AFTER = 30.days

  def initialize(client: Hardcover.new)
    @client = client
  end

  # Series that have never been linked to Hardcover.
  def self.unlinked = Series.where(hardcover_id: nil)

  # Series due a look: linked, and never checked (or, with recheck, checked more than a month ago).
  def self.due(recheck: false)
    scope = Series.where.not(hardcover_id: nil)
    recheck ? scope.where("entries_checked_at IS NULL OR entries_checked_at < ?", STALE_AFTER.ago) : scope.where(entries_checked_at: nil)
  end

  # Runs both steps for `only` (a Series or nil for all). Returns how many series got their list.
  def call(only: nil, recheck: false)
    LOCK.synchronize do
      link(only ? Series.where(id: only.id) : self.class.unlinked)
      # One series asked for by name is always refreshed; otherwise only those never checked (or stale, with recheck).
      scope = only ? Series.where(id: only.id).where.not(hardcover_id: nil) : self.class.due(recheck:)
      scope.find_each.count { |series| fetch(series) }
    end
  end

  private

  # Matches each series to Hardcover's by name, using the first book that has an ISBN.
  def link(series_scope)
    pending = series_scope.where(hardcover_id: nil).filter_map do |series|
      isbn = series.books.where.not(isbn13: nil).pick(:isbn13)
      [ series, isbn ] if isbn
    end
    pending.each_slice(Hardcover::BATCH) do |slice|
      found = @client.series_for(slice.map(&:last))
      slice.each do |series, isbn|
        match = Array(found[isbn]).find { |e| e.id && e.name.to_s.casecmp?(series.name) }
        series.update_columns(hardcover_id: match.id) if match
      end
    end
  end

  def fetch(series)
    listings = @client.series_books(series.hardcover_id)
    Series.transaction do
      keep = listings.map do |listing|
        entry = series.entries.find_or_initialize_by(hardcover_book_id: listing.hardcover_id)
        entry.update!(position: listing.position, title: listing.title, author_name: listing.author, release_year: listing.year, cover_url: listing.cover_url)
        entry.id
      end
      series.entries.where.not(id: keep).destroy_all
      series.update_columns(entries_checked_at: Time.current)
    end
    true
  end
end
