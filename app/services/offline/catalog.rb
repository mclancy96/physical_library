module Offline
  # Everything the phone needs to search the library offline, as one JSON document.
  class Catalog
    include Rails.application.routes.url_helpers

    def initialize(member:)
      @member = member
    end

    def as_json(*)
      reads = @member.read_statuses.order(:updated_at).index_by(&:book_id) # latest per book wins
      lent = Borrowing.active.includes(:member).index_by(&:book_id)
      tags = Tagging.joins(:tag).where(tags: { member_id: @member.id }).pluck(:book_id, "tags.name").group_by(&:first).transform_values { |rows| rows.map(&:last).sort }
      books = Book.includes(:authors, :genres, :dewey_code, :series, :publisher, :shelf, cover_image_attachment: :blob).alphabetical.map do |book|
        read = reads[book.id]
        loan = lent[book.id]
        {
          id: book.id, title: book.title, subtitle: book.subtitle.presence,
          authors: book.authors.map(&:name), genres: book.genres.map(&:name).first(6),
          isbn13: book.isbn13, isbn10: book.isbn10, year: book.publication_year, publisher: book.publisher&.name,
          pages: book.page_count, shelf: book.shelf&.name, dewey: book.dewey_code&.label,
          series: book.series&.name, series_number: book.series_number,
          owned: (book.owned? ? nil : false), cover: cover_url(book),
          borrowed_by: loan && (loan.member_id == @member.id ? "you" : loan.borrower_label), due_on: loan&.due_on&.iso8601,
          tags: tags[book.id].presence,
          mine: read && { status: read.status, last_page_read: read.last_page_read, rating: read.rating, updated_at: read.updated_at.iso8601 }
        }.compact
      end
      { generated_at: Time.current.iso8601, member_id: @member.id, member_name: @member.name, admin: @member.admin?, books: books }
    end

    private

    def cover_url(book)
      return nil unless book.cover_image.attached?
      return rails_storage_proxy_path(book.cover_image, only_path: true) unless book.cover_image.variable?
      rails_storage_proxy_path(book.cover_image.variant(:thumb), only_path: true)
    end
  end
end
