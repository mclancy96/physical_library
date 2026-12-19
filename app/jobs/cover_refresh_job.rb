# Retries covers for the whole library, one book a second so Open Library isn't hammered. A cover that
# can't be downloaded never removes the one already there, so replace: true is safe to run.
class CoverRefreshJob < ApplicationJob
  queue_as :default
  LOCK = Mutex.new
  PAUSE = 1

  def perform(replace: false, pause: PAUSE)
    LOCK.synchronize do
      scope = Book.where("isbn13 IS NOT NULL OR isbn10 IS NOT NULL")
      scope = scope.where.missing(:cover_image_attachment) unless replace
      scope.find_each do |book|
        CoverFetcher.new(book).call(force: replace)
        sleep(pause) if pause.positive?
      end
    end
  end
end
