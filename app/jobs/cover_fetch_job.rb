class CoverFetchJob < ApplicationJob
  queue_as :default

  def perform(book_id, url = nil)
    book = Book.find_by(id: book_id)
    CoverFetcher.new(book, url: url).call if book
  end
end
