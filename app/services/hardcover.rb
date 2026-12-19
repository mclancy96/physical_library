require "net/http"

# Series for books by ISBN-13, from Hardcover's GraphQL API (https://docs.hardcover.app/api/getting-started/).
# Needs a free API token in HARDCOVER_TOKEN. The free tier allows 60 requests a minute (bursts of 10) and
# 5,000 a day, so ISBNs are sent in batches of 50, requests are paced, and a 429 is waited out.
class Hardcover
  ENDPOINT = URI("https://api.hardcover.app/v1/graphql")
  BATCH = 50
  MIN_DAILY_LEFT = 50
  IGNORED_SERIES = /order|chronolog|collection|omnibus|box\s?set|anthology|universe|bundle/i
  QUERY = <<~GRAPHQL.freeze
    query($isbns: [String!]) {
      editions(where: { isbn_13: { _in: $isbns } }) {
        isbn_13
        book { book_series { position series { name primary_books_count } } }
      }
    }
  GRAPHQL

  COVER_QUERY = <<~GRAPHQL.freeze
    query($isbns: [String!]) {
      editions(where: { isbn_13: { _in: $isbns } }) {
        isbn_13
        image { url }
        book { image { url } }
      }
    }
  GRAPHQL
  COVER_HOST = /(\A|\.)hardcover\.app\z/

  class Error < StandardError; end
  class RateLimited < Error; end

  Entry = Struct.new(:name, :position, :count)

  def self.token = ENV["HARDCOVER_TOKEN"].to_s.sub(/\Abearer\s+/i, "").strip.presence
  def self.configured? = token.present?

  # The series that best describes a book. Hardcover often lists the same book under several
  # ("Boys of Tommen", "Boys of Tommen: Chronological Order"), so reading orders and collections are
  # skipped and the biggest remaining series wins (ties go to the shorter name).
  def self.best(entries)
    usable = entries.reject { |e| e.name.to_s.match?(IGNORED_SERIES) }
    usable.max_by { |e| [ e.count.to_i, -e.name.length ] }
  end

  def initialize(pause: 3, sleeper: Kernel.method(:sleep))
    @pause = pause
    @sleeper = sleeper
    @requests = 0
  end

  # { "9780439708180" => "https://assets.hardcover.app/….jpeg" } for the ISBNs Hardcover has a cover for
  # (the edition's own picture, else the book's). Only Hardcover's own image host is accepted. At most BATCH
  # ISBNs per call, paced like every other request.
  def cover_urls(isbns)
    data = paced_post(COVER_QUERY, isbns.uniq)
    data.fetch("editions").each_with_object({}) do |edition, found|
      url = edition.dig("image", "url").presence || edition.dig("book", "image", "url").presence
      found[edition["isbn_13"]] ||= url if url && self.class.cover_url?(url)
    end
  end

  def self.cover_url?(url)
    uri = URI(url.to_s)
    uri.is_a?(URI::HTTPS) && uri.host.to_s.match?(COVER_HOST)
  rescue URI::InvalidURIError
    false
  end

  # { "9780439708180" => [Entry, ...] } for the ISBNs Hardcover knows. At most BATCH ISBNs per call.
  def series_for(isbns)
    data = paced_post(QUERY, isbns.uniq)
    data.fetch("editions").each_with_object(Hash.new { |h, k| h[k] = [] }) do |edition, found|
      Array(edition.dig("book", "book_series")).each do |bs|
        series = bs["series"] or next
        found[edition["isbn_13"]] << Entry.new(series["name"], bs["position"]&.to_d, series["primary_books_count"])
      end
    end
  end

  private

  def paced_post(query, isbns)
    raise ArgumentError, "at most #{BATCH} ISBNs per request" if isbns.size > BATCH
    @sleeper.call(@pause) if @requests.positive?
    @requests += 1
    post(query, isbns: isbns)
  end

  def post(query, variables, attempt = 1)
    raise Error, "HARDCOVER_TOKEN is not set" unless self.class.configured?
    request = Net::HTTP::Post.new(ENDPOINT, "Content-Type" => "application/json", "Authorization" => "Bearer #{self.class.token}", "User-Agent" => "HomeLibrary/1.0")
    request.body = { query: query, variables: variables }.to_json
    response = Net::HTTP.start(ENDPOINT.host, ENDPOINT.port, use_ssl: true, open_timeout: 10, read_timeout: 40) { |http| http.request(request) }

    daily_left = response["X-Ratelimit-Daily-Remaining"]&.to_i
    raise RateLimited, "Hardcover's daily limit is nearly used up (#{daily_left} left)" if daily_left && daily_left < MIN_DAILY_LEFT

    case response
    when Net::HTTPSuccess
      body = JSON.parse(response.body)
      raise Error, body["errors"].map { |e| e["message"] }.to_sentence if body["errors"].present?
      body.fetch("data")
    when Net::HTTPTooManyRequests
      raise RateLimited, "Hardcover is rate limiting requests" if attempt >= 3
      @sleeper.call([ response["Retry-After"].to_i, 20 ].max * attempt)
      post(query, variables, attempt + 1)
    when Net::HTTPUnauthorized, Net::HTTPForbidden
      raise Error, "Hardcover rejected the API token (#{response.code}). Tokens expire; make a new one on hardcover.app."
    else
      raise Error, "Hardcover answered #{response.code}"
    end
  end
end
