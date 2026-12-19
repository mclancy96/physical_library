require "csv"

module LibraryThing
  # Reads a LibraryThing export (CSV, tab-delimited text or JSON) into plain hashes:
  # { librarything_id:, title:, authors: ["First Last"], isbns: [], publication_year:, publisher:, page_count:,
  #   dewey:, dewey_wording:, tags: [], collections: [], rating:, started_on:, finished_on:, acquired_on:,
  #   summary:, language:, copies:, shelf_location: }
  class Parser
    def self.call(data, filename: nil) = new(data, filename).rows

    def initialize(data, filename)
      @text = decode(data)
      @filename = filename.to_s.downcase
    end

    def rows
      stripped = @text.lstrip
      list = if @filename.end_with?(".json") || stripped.start_with?("{", "[")
        from_json(JSON.parse(stripped))
      else
        from_table
      end
      list.select { |r| r[:title].present? }
    end

    private

    def decode(data)
      data = data.dup.force_encoding(Encoding::BINARY)
      if data.start_with?("\xFF\xFE".b) then data.byteslice(2..).force_encoding(Encoding::UTF_16LE).encode(Encoding::UTF_8)
      elsif data.start_with?("\xFE\xFF".b) then data.byteslice(2..).force_encoding(Encoding::UTF_16BE).encode(Encoding::UTF_8)
      elsif data.start_with?("\xEF\xBB\xBF".b) then data.byteslice(3..).force_encoding(Encoding::UTF_8)
      else
        legacy_text(data.dup, data)
      end.scrub("")
    end

    # Mostly UTF-8 with a few stray bytes (what LibraryThing really exports) stays UTF-8 and loses just
    # the stray bytes; a file that is mostly invalid UTF-8 is Windows-1252.
    def legacy_text(data, original)
      utf8 = data.force_encoding(Encoding::UTF_8)
      return utf8 if utf8.valid_encoding?
      high_bytes = original.count("\x80-\xFF".b)
      dropped = utf8.bytesize - utf8.scrub("").bytesize
      return utf8.scrub("") if high_bytes.zero? || dropped * 4 < high_bytes
      original.dup.force_encoding(Encoding::Windows_1252).encode(Encoding::UTF_8, invalid: :replace, undef: :replace)
    end

    def from_table
      first_line = @text.lines.first.to_s
      sep = first_line.count("\t") > first_line.count(",") ? "\t" : ","
      options = { col_sep: sep, headers: true, liberal_parsing: true }
      options[:quote_char] = "\x00" if sep == "\t" # LibraryThing's TSV doesn't quote fields
      CSV.parse(@text, **options).map do |row|
        h = row.to_h.transform_keys { |k| k.to_s.strip.downcase }
        get = ->(*keys) { keys.lazy.map { |k| h[k] }.find(&:present?)&.strip }
        authors = [ get.("primary author", "author (last, first)", "author"), *secondary_authors(get.("secondary author"), get.("secondary author roles")) ].compact.flat_map { |a| a.split("|") }
        {
          librarything_id: get.("book id", "book_id", "books_id"),
          title: get.("title"),
          authors: authors.map { |a| Author.display_name(a) }.compact_blank.uniq,
          isbns: isbns(get.("isbns"), get.("isbn")),
          publication_year: year(get.("date", "publication date")),
          publisher: publisher(get.("publication")),
          page_count: get.("page count", "pages")&.to_i&.nonzero?,
          dewey: get.("dewey decimal", "ddc"),
          dewey_wording: get.("dewey wording"),
          tags: list(get.("tags")),
          collections: list(get.("collections")),
          rating: rating(get.("rating")),
          started_on: date(get.("date started")),
          finished_on: date(get.("date read")),
          acquired_on: date(get.("acquired", "date acquired")),
          summary: nil,
          language: list(get.("languages", "language")).first,
          copies: get.("copies")&.to_i&.nonzero? || 1,
          shelf_location: get.("other call number")
        }
      end
    end

    # Translators, editors, illustrators and "Introduction" writers aren't the book's authors.
    def secondary_authors(names, roles)
      roles = roles.to_s.split("|")
      names.to_s.split("|").each_with_index.filter_map do |name, i|
        name if roles[i].blank? || roles[i].strip.match?(/\A(author|autor|auteur|autore)\z/i)
      end
    end

    def from_json(data)
      records = data.is_a?(Hash) ? data.values : Array(data)
      records.filter_map do |b|
        next unless b.is_a?(Hash)
        authors = Array(b["authors"]).filter_map { |a| a.is_a?(Hash) ? (a["fl"].presence || Author.display_name(a["lf"])) : Author.display_name(a) }
        authors = [ Author.display_name(b["primaryauthor"]) ].compact_blank if authors.empty?
        isbn_values = b["isbn"].is_a?(Hash) ? b["isbn"].values : Array(b["isbn"])
        ddc = b["ddc"].is_a?(Hash) ? b["ddc"] : {}
        {
          librarything_id: (b["books_id"] || b["book_id"]).to_s.presence,
          title: b["title"].to_s.strip,
          authors: authors.compact_blank.uniq,
          isbns: isbns(*isbn_values, b["originalisbn"]),
          publication_year: year(b["date"]),
          publisher: publisher(b["publication"]),
          page_count: b["pages"].to_s.to_i.nonzero?,
          dewey: Array(ddc["code"]).first,
          dewey_wording: Array(ddc["wording"]).last,
          tags: Array(b["tags"]).map(&:to_s) + (Array(b["tags"]).empty? ? Array(b["genre"]).map(&:to_s).first(3) : []),
          collections: Array(b["collections"]).map(&:to_s),
          rating: rating(b["rating"]),
          started_on: date(b["datestarted"]),
          finished_on: date(b["dateread"]),
          acquired_on: date(b["dateacquired"]),
          summary: b["summary"].to_s.strip.presence,
          language: Array(b["language"]).first,
          copies: b["copies"].to_s.to_i.nonzero? || 1,
          shelf_location: b["othercallnumber"].to_s.presence
        }
      end
    end

    def isbns(*values)
      values.compact.flat_map { |v| v.to_s.scan(/[0-9Xx-]{10,17}/) }.map { |v| Isbn.clean(v) }.select { |v| Isbn.valid?(v) }.uniq
    end

    def list(value) = value.to_s.split(/\s*,\s*/).map(&:strip).compact_blank
    def year(value) = value.to_s[/\b(1[0-9]{3}|20[0-9]{2})\b/]&.to_i
    # "Bloomsbury (1997), Edition: 1st" or "New York: Scholastic, 1998" → the publisher's name.
    def publisher(value)
      text = value.to_s.split("(").first.to_s
      text = text.split(":", 2).last if text.include?(":")
      text.split(/[,;]/).first.to_s.strip.presence
    end

    def rating(value)
      r = value.to_s.to_f
      r.positive? ? r.round.clamp(1, 5) : nil
    end

    def date(value)
      return nil if value.blank?
      Date.parse(value.to_s)
    rescue Date::Error
      nil
    end
  end
end
