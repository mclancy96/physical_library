module Offline
  # Applies changes made offline. Each op is applied at most once in effect:
  #   add_isbn    – admins only; skipped if a book with that ISBN exists; otherwise looked up on Open Library and added
  #                 (or added as "needs details" if it can't be found)
  #   read_status – applied only if it's newer than what the NAS already has
  class Sync
    def initialize(member:)
      @member = member
    end

    def call(ops)
      done = []
      results = []
      Current.acting_member ||= @member
      Array(ops).each do |op|
        result = case op["type"]
        when "add_isbn" then add_isbn(op)
        when "read_status" then read_status(op)
        else { status: "ignored" }
        end
        done << op["key"]
        results << result.merge(key: op["key"])
      rescue StandardError => e
        Rails.logger.warn("[offline sync] #{op.inspect}: #{e.class} #{e.message}")
        results << { key: op["key"], status: "error", error: e.message }
      end
      { done: done, results: results }
    end

    private

    def add_isbn(op)
      return { status: "forbidden" } unless @member.admin?

      isbn = Isbn.clean(op["isbn"])
      return { status: "invalid" } unless Isbn.valid?(isbn)
      if (book = Book.find_by_isbn(isbn))
        return { status: "exists", book_id: book.id }
      end
      details = OpenLibraryService.by_isbn(isbn)
      book = details ? OpenLibraryService.build_book(details) : Book.new(title: "ISBN #{isbn}", needs_details: true)
      book.isbn13 ||= Isbn.to13(isbn)
      book.isbn10 ||= Isbn.to10(isbn)
      book.acquired_on ||= parse_time(op["at"])&.to_date
      book.save!
      CoverFetchJob.perform_later(book.id, details&.dig(:cover_url), fallback: true)
      SeriesLookupJob.perform_later([ book.id ])
      { status: details ? "added" : "added_without_details", book_id: book.id }
    end

    def read_status(op)
      book = Book.find_by(id: op["book_id"])
      return { status: "missing" } unless book
      at = parse_time(op["at"]) || Time.current
      read = @member.reading_status_for(book)
      return { status: "stale" } if read && read.updated_at > at

      new_status = op["status"].presence_in(ReadStatus.statuses.keys) || read&.status || "unread"
      read = @member.read_statuses.new(book: book) if read.nil? || (read.completed? || read.abandoned?) && new_status == "reading"
      read.assign_attributes(status: new_status, last_page_read: op["last_page_read"].presence&.to_i, rating: op["rating"].presence&.to_i)
      read.started_on ||= at.to_date if read.reading? || read.completed?
      read.finished_on ||= at.to_date if read.completed?
      read.save!
      read.update_columns(updated_at: at) if at < Time.current
      { status: "saved" }
    end

    def parse_time(value)
      Time.zone.parse(value.to_s)
    rescue ArgumentError
      nil
    end
  end
end
