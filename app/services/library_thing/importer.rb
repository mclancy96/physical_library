module LibraryThing
  # Adds or updates books from a LibraryThing export. Existing books are matched by LibraryThing id,
  # then ISBN, then title + first author; only blank fields are filled in so your edits are kept.
  # Reading dates, ratings and "Currently reading" become the importing member's reading history.
  class Importer
    SKIP_COLLECTIONS = [ "read but unowned", "favorites (unowned)" ].freeze

    def initialize(import)
      @import = import
      @member = import.member
      @created_ids = Set.new
    end

    def run
      rows = Parser.call(@import.file.download, filename: @import.filename)
      @import.update!(status: :running, total_count: rows.size)
      rows.each_with_index do |row, i|
        import_row(row)
        @import.save! if (i % 25).zero?
      end
      @import.update!(status: :finished, finished_at: Time.current)
    rescue StandardError => e
      @import.append_log("Import stopped: #{e.class}: #{e.message}")
      @import.update!(status: :failed, finished_at: Time.current)
      raise unless e.is_a?(CSV::MalformedCSVError) || e.is_a?(JSON::ParserError)
    end

    private

    def import_row(row)
      collections = row[:collections].map(&:downcase)
      if collections.any? && (collections - SKIP_COLLECTIONS).empty?
        @import.total_count -= 1
        return
      end

      series = SeriesTitle.split(row[:title])
      book = find_existing(row, series)
      created = book.nil?
      book ||= Book.new
      # A row that is only on the wishlist is a book you want, not one you own.
      book.owned = false if created && collections.include?("wishlist") && (collections - [ "wishlist" ]).empty?
      # The same book listed twice in one export is two copies, not a duplicate.
      book.copies += 1 if !created && @created_ids.include?(book.id)
      Book.transaction do
        assign(book, row, series)
        book.save!
        record_reading(book, row, collections)
      end
      @created_ids << book.id if created
      log_author_matches
      created ? @import.created_count += 1 : @import.updated_count += 1
    rescue ActiveRecord::RecordInvalid => e
      @import.failed_count += 1
      @import.append_log("#{row[:title]}: #{e.record.errors.full_messages.to_sentence}")
    end

    # Names that were folded into an existing author ("J. R. R. Tolkien" -> "J.R.R. Tolkien"), so a wrong merge is easy to spot.
    def log_author_matches
      Array(Current.fuzzy_author_matches).uniq.each { |m| @import.append_log("Matched author: #{m}") }
      Current.fuzzy_author_matches = nil
    end

    def find_existing(row, series)
      titles = [ row[:title], series&.title ].compact.map(&:downcase)
      (row[:librarything_id] && Book.find_by(librarything_id: row[:librarything_id])) ||
        row[:isbns].lazy.map { |i| Book.find_by_isbn(i) }.find(&:itself) ||
        Book.where("LOWER(title) IN (?)", titles).find { |b| row[:authors].empty? || b.authors.map { |a| a.name.downcase }.include?(row[:authors].first.downcase) }
    end

    def assign(book, row, series)
      isbn13 = row[:isbns].map { |i| Isbn.to13(i) }.compact.find { |i| Book.where.not(id: book.id).where(isbn13: i).none? }
      fill = {
        title: series&.title || row[:title], librarything_id: row[:librarything_id], isbn13: isbn13,
        publication_year: row[:publication_year], page_count: row[:page_count],
        summary: row[:summary], language: row[:language], acquired_on: row[:acquired_on]
      }
      fill.each { |attr, value| book[attr] = value if book[attr].blank? && value.present? }
      book.publisher_name = row[:publisher] if book.publisher.nil? && row[:publisher].present?
      book.shelf_name = row[:shelf_location] if book.shelf.nil? && row[:shelf_location].present?
      # A book still carrying its original "(Series, 3)" title (not edited here) gets the clean one.
      book.title = series.title if series && book.title == row[:title]
      if series && book.series.nil?
        book.series = Series.named(series.series)
        book.series_position = series.position
      end
      book.copies = row[:copies] if book.new_record?
      book.author_names = row[:authors].join(", ") if book.authors.empty? && row[:authors].any?
      book.genre_names = row[:tags].first(8).join(", ") if book.genres.empty? && row[:tags].any?
      if book.dewey_code.nil? && row[:dewey].present?
        book.dewey_code = DeweyCode.best_match(row[:dewey])
        word_dewey(row) if book.dewey_code
      end
    end

    # LibraryThing gives the wording for each level ("Literature -> American -> Fiction"); use it for
    # Dewey classes the seed data has no description for.
    def word_dewey(row)
      exact = DeweyCode.find_by(code: row[:dewey].to_s[/\d{3}(\.\d+)?/])
      wording = row[:dewey_wording].to_s.split(/\s*(?:->|>)\s*/).last
      exact.update_columns(description: wording) if exact && exact.description.blank? && wording.present?
    end

    def record_reading(book, row, collections)
      return unless @member
      status =
        if row[:finished_on] || collections.include?("read")
          :completed
        elsif row[:started_on] || collections.include?("currently reading")
          :reading
        end
      return unless status || row[:rating]

      read = @member.read_statuses.find_or_initialize_by(book: book)
      read.status = status || (read.new_record? ? :completed : read.status)
      read.started_on ||= row[:started_on]
      read.finished_on ||= row[:finished_on]
      read.rating ||= row[:rating]
      read.save!
    end
  end
end
