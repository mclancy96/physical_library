class CoverFetchJob < ApplicationJob
  queue_as :default

  # fallback: ask Hardcover (one request) when Open Library has nothing. Only for a single book someone just
  # added; never for bulk work, which goes through CoverRefreshJob and its batches.
  def perform(book_id, url = nil, fallback: false, hardcover: false)
    book = Book.find_by(id: book_id)
    return unless book
    # A cover Hardcover itself listed (for a book added from a series' missing list): only its own image host is accepted.
    return CoverFetcher.new(book).from_hardcover(url) if hardcover
    CoverFetcher.new(book, url: url).call(fallback: fallback)
  end
end
