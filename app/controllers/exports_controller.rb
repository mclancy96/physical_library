require "csv"

# Your catalog as a spreadsheet: every book, with your own reading status, rating and dates alongside.
class ExportsController < ApplicationController
  HEADERS = %w[Title Subtitle Authors Series SeriesNumber ISBN13 ISBN10 Publisher Year Pages Language Shelf Dewey Genres Copies Owned MyStatus MyRating MyStarted MyFinished].freeze

  def show
    respond_to do |format|
      format.csv do
        send_data csv, filename: "library-#{Date.current.iso8601}.csv", type: "text/csv; charset=utf-8"
      end
    end
  end

  private

  def csv
    reads = current_member.read_statuses.order(:updated_at).index_by(&:book_id)
    # A leading byte-order mark so Excel opens accents correctly.
    "\uFEFF" + CSV.generate do |out|
      out << HEADERS
      Book.includes(:authors, :series, :publisher, :shelf, :dewey_code, :genres).alphabetical.find_each do |book|
        read = reads[book.id]
        out << [ book.title, book.subtitle, book.author_names, book.series&.name, book.series_number, book.isbn13, book.isbn10,
                 book.publisher&.name, book.publication_year, book.page_count, book.language, book.shelf&.name, book.dewey_code&.code,
                 book.genres.map(&:name).join("; "), book.copies, (book.owned? ? "yes" : "no"),
                 read&.status, read&.rating, read&.started_on, read&.finished_on ].map { |v| csv_safe(v) }
      end
    end
  end

  # Spreadsheet programs run text that starts with = + - or @ as a formula; keep a book titled "=1+1" a title.
  def csv_safe(value)
    value.is_a?(String) && value.match?(/\A[=+\-@\t\r]/) ? "'#{value}" : value
  end
end
