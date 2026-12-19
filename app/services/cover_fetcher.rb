require "net/http"

# Downloads a book's cover into Active Storage (saved on the NAS). Open Library first; only when it has
# nothing is Hardcover asked (needs HARDCOVER_TOKEN). A cover that can't be downloaded never removes one
# the book already has.
class CoverFetcher
  MAX_BYTES = 8.megabytes

  def initialize(book, url: nil)
    @book = book
    @url = url
  end

  # fallback: false skips Hardcover (bulk callers look Hardcover up in batches themselves).
  # fallback_url: a Hardcover cover URL the caller already has.
  def call(force: false, fallback: true, fallback_url: nil)
    return true if @book.cover_image.attached? && !force
    return true if attach_first(open_library_urls)
    return false unless fallback

    url = fallback_url || hardcover_url
    url.present? && attach_first([ url ])
  end

  # For bulk jobs that already asked Hardcover for this book's cover.
  def from_hardcover(url)
    Hardcover.cover_url?(url) && attach_first([ url ])
  end

  private

  def open_library_urls
    [ @url, (@book.isbn13 && OpenLibraryService.cover_url(@book.isbn13)), (@book.isbn10 && OpenLibraryService.cover_url(@book.isbn10)) ].compact.uniq
  end

  def attach_first(urls)
    urls.each do |url|
      body, type = download(url)
      next unless body
      @book.cover_image.attach(io: StringIO.new(body), filename: "#{@book.isbn13 || @book.id}.jpg", content_type: type)
      return true
    end
    false
  end

  # One request for this one book. Fine for a book being added or refreshed; bulk jobs batch instead.
  def hardcover_url
    return nil unless Hardcover.configured? && @book.isbn13.present?
    Hardcover.new.cover_urls([ @book.isbn13 ])[@book.isbn13]
  rescue Hardcover::Error => e
    Rails.logger.warn("[cover] Hardcover: #{e.message}")
    nil
  end

  def download(url, redirects = 3)
    uri = URI(url)
    return nil unless uri.is_a?(URI::HTTPS)
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 15) { |http| http.get(uri.request_uri, "User-Agent" => "HomeLibrary/1.0") }
    case response
    when Net::HTTPRedirection then redirects.positive? ? download(URI.join(url, response["location"]).to_s, redirects - 1) : nil
    when Net::HTTPSuccess
      type = response["content-type"].to_s.split(";").first
      return nil unless type.to_s.start_with?("image/") && response.body.bytesize.between?(1_000, MAX_BYTES)
      [ response.body, type ]
    end
  rescue StandardError => e
    Rails.logger.warn("[cover] #{url}: #{e.class} #{e.message}")
    nil
  end
end
