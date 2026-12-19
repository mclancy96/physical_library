class SeriesLookupJob < ApplicationJob
  queue_as :default

  # book_ids: look at just these books (new additions); none: everything not checked yet.
  def perform(book_ids = nil)
    return unless Hardcover.configured?
    scope = book_ids ? Book.where(id: book_ids) : SeriesLookup.pending
    SeriesLookup.new.call(scope)
  rescue Hardcover::Error => e
    Rails.logger.warn("[series lookup] stopped: #{e.message}")
  end
end
