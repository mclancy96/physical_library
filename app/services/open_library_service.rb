require "net/http"

# Book details from Open Library's Books API (https://openlibrary.org/dev/docs/api/books).
class OpenLibraryService
  API = "https://openlibrary.org/api/books".freeze
  COVERS = "https://covers.openlibrary.org/b".freeze

  class << self
    def by_isbn(isbn)
      isbn = Isbn.clean(isbn)
      return nil unless Isbn.valid?(isbn) || isbn.length.in?([ 10, 13 ])
      fetch("ISBN:#{isbn}")
    end

    def by_olid(olid)
      olid = olid.to_s.strip[/OL\d+[MW]/i]&.upcase
      olid && fetch("OLID:#{olid}")
    end

    # A new, unsaved Book filled in from looked-up details.
    def build_book(details)
      Book.new(details.slice(:title, :subtitle, :publication_year, :isbn10, :isbn13, :page_count, :openlibrary_id).merge(
        publisher_name: details[:publisher],
        author_names: Array(details[:authors]).join(", "),
        genre_names: Array(details[:genres]).first(6).join(", "),
        dewey_code: DeweyCode.best_match(details[:dewey])
      ))
    end

    def cover_url(isbn, size: "L") = "#{COVERS}/isbn/#{Isbn.clean(isbn)}-#{size}.jpg?default=false"

    def parse(key, json)
      data = JSON.parse(json)[key]
      return nil if data.blank?
      ids = data["identifiers"] || {}
      {
        title: data["title"],
        subtitle: data["subtitle"],
        authors: Array(data["authors"]).map { |a| a["name"] }.compact,
        genres: Array(data["subjects"]).map { |s| s["name"].to_s.squish }.reject { |s| s.blank? || s.length > 40 },
        publisher: Array(data["publishers"]).first&.dig("name"),
        publication_year: data["publish_date"].to_s[/\d{4}/]&.to_i,
        page_count: data["number_of_pages"],
        isbn10: Array(ids["isbn_10"]).first,
        isbn13: Array(ids["isbn_13"]).first,
        openlibrary_id: Array(ids["openlibrary"]).first || data["key"].to_s.split("/").last,
        dewey: Array(data.dig("classifications", "dewey_decimal_class")).first,
        cover_url: data.dig("cover", "large") || data.dig("cover", "medium")
      }
    rescue JSON::ParserError
      nil
    end

    private

    def fetch(key)
      uri = URI("#{API}?bibkeys=#{CGI.escape(key)}&format=json&jscmd=data")
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 10) { |http| http.get(uri.request_uri, "User-Agent" => "HomeLibrary/1.0") }
      return nil unless response.is_a?(Net::HTTPSuccess)
      parse(key, response.body)
    rescue StandardError => e
      Rails.logger.warn("[open library] #{key}: #{e.class} #{e.message}")
      nil
    end
  end
end
