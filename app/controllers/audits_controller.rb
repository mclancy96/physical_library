# Housekeeping: books whose ISBN is missing or doesn't pass the check-digit test,
# each linked to its edit page so they can be fixed one after another.
class AuditsController < ApplicationController
  before_action :require_admin

  def show
    books = Book.includes(:authors).alphabetical
    @missing = books.where(isbn10: [ nil, "" ], isbn13: [ nil, "" ]).to_a
    @invalid = books.where.not(id: @missing.map(&:id)).select { |b| invalid_isbn?(b) }
    @total = Book.count
  end

  private

  def invalid_isbn?(book)
    [ book.isbn13, book.isbn10 ].compact_blank.any? { |value| !Isbn.valid?(value) }
  end
end
