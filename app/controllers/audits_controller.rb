# Housekeeping: books with something missing (an ISBN, a cover, a page count, an author, a Dewey class) or an ISBN that
# doesn't pass the check-digit test, each linked to its edit page so they can be fixed one after another.
class AuditsController < ApplicationController
  before_action :require_admin

  LIMIT = 50

  SECTIONS = {
    "no_isbn" => { title: "No ISBN", empty: "Every book has an ISBN. 🎉", search: true },
    "bad_isbn" => { title: "ISBN looks wrong", empty: "All ISBNs pass the check-digit test.", search: true },
    "no_cover" => { title: "No cover", empty: "Every book has a cover. 🎉", cover: true },
    "no_pages" => { title: "No page count", empty: "Every book has a page count. 🎉" },
    "no_author" => { title: "No author", empty: "Every book has an author. 🎉", search: true },
    "no_dewey" => { title: "No Dewey class", empty: "Every book has a Dewey class. 🎉" }
  }.freeze

  def show
    books = Book.includes(:authors).alphabetical
    owned = books.owned
    no_isbn = books.where(isbn10: [ nil, "" ], isbn13: [ nil, "" ]).to_a
    @sections = {
      "no_isbn" => no_isbn,
      "bad_isbn" => books.where.not(id: no_isbn.map(&:id)).select { |b| invalid_isbn?(b) },
      "no_cover" => owned.where.missing(:cover_image_attachment).to_a,
      "no_pages" => owned.where(page_count: [ nil, 0 ]).to_a,
      "no_author" => owned.where.missing(:author_books).to_a,
      "no_dewey" => owned.where(dewey_code_id: nil).to_a
    }
    @expanded = Array(params[:all])
    @total = Book.count
  end

  private

  def invalid_isbn?(book)
    [ book.isbn13, book.isbn10 ].compact_blank.any? { |value| !Isbn.valid?(value) }
  end
end
