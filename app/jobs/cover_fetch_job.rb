class CoverFetchJob < ApplicationJob
  queue_as :default

  # fallback: ask Hardcover (one request) when Open Library has nothing. Only for a single book someone just
  # added; never for bulk work, which goes through CoverRefreshJob and its batches.
  def perform(book_id, url = nil, fallback: false)
    book = Book.find_by(id: book_id)
    CoverFetcher.new(book, url: url).call(fallback: fallback) if book
  end
end
