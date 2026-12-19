class SeriesLookupJob < ApplicationJob
  queue_as :default

  # book_ids: look at just these (newly added) books. recheck: ask again about books that still have no
  # series or number. Neither: every book that has never been checked.
  def perform(book_ids = nil, recheck: false)
    return unless Hardcover.configured?
    scope = SeriesLookup.pending(recheck: recheck)
    scope = scope.where(id: book_ids) if book_ids
    SeriesLookup.new.call(scope)
  rescue Hardcover::Error => e
    Rails.logger.warn("[series lookup] stopped: #{e.message}")
  end
end
