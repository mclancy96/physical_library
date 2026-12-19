require "net/http"

# Downloads a book's cover from Open Library into Active Storage (saved on the NAS).
class CoverFetcher
  MAX_BYTES = 8.megabytes

  def initialize(book, url: nil)
    @book = book
    @url = url
  end

  def call(force: false)
    return true if @book.cover_image.attached? && !force
    urls = [ @url, (@book.isbn13 && OpenLibraryService.cover_url(@book.isbn13)), (@book.isbn10 && OpenLibraryService.cover_url(@book.isbn10)) ].compact.uniq
    urls.each do |url|
      body, type = download(url)
      next unless body
      @book.cover_image.attach(io: StringIO.new(body), filename: "#{@book.isbn13 || @book.id}.jpg", content_type: type)
      return true
    end
    false
  end

  private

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
