# Retries covers for the whole library: Open Library one book a second, then, for books that still have no
# cover, Hardcover in batches of 50 (about 20 requests for a 1,000-book library, paced). A cover that can't be
# downloaded never removes the one already there, so replace: true is safe to run; Hardcover is only used to
# fill a missing cover, never to swap one you have.
class CoverRefreshJob < ApplicationJob
  queue_as :default
  LOCK = Mutex.new
  PAUSE = 1

  def perform(replace: false, pause: PAUSE, hardcover: Hardcover.new)
    LOCK.synchronize do
      scope = Book.where("isbn13 IS NOT NULL OR isbn10 IS NOT NULL")
      scope = scope.where.missing(:cover_image_attachment) unless replace
      missing = []
      scope.find_each do |book|
        CoverFetcher.new(book).call(force: replace, fallback: false)
        missing << book.id unless book.cover_image.attached?
        sleep(pause) if pause.positive?
      end
      fill_from_hardcover(missing, hardcover)
    end
  end

  private

  def fill_from_hardcover(book_ids, hardcover)
    return unless Hardcover.configured? && book_ids.any?

    Book.where(id: book_ids).where.not(isbn13: nil).find_in_batches(batch_size: Hardcover::BATCH) do |books|
      urls = hardcover.cover_urls(books.map(&:isbn13))
      books.each { |book| (url = urls[book.isbn13]) && CoverFetcher.new(book).from_hardcover(url) }
    end
  rescue Hardcover::Error => e
    Rails.logger.warn("[cover refresh] Hardcover stopped: #{e.message}")
  end
end
