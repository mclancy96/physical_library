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
        book { book_series { position series { id name primary_books_count } } }
      }
    }
  GRAPHQL

  # The books of one series. Hardcover lists every edition and translation (Harry Potter comes back with 150 entries),
  # so this asks only for original (canonical) books that aren't box sets, and main_books picks one per number.
  SERIES_BOOKS_QUERY = <<~GRAPHQL.freeze
    query($id: Int!) {
      series_by_pk(id: $id) {
        name
        primary_books_count
        book_series(where: { position: { _is_null: false }, book: { canonical_id: { _is_null: true }, compilation: { _eq: false } } }, order_by: { position: asc }) {
          position
          book { id title release_year users_count image { url } contributions(limit: 1) { author { name } } }
        }
      }
    }
  GRAPHQL
  COLLECTION_TITLE = /box\s?set|collection|omnibus|bundle|complete|boxed|books? set|\d+[- ]book/i
  # Whole numbers can run a little past the stated count (an extra novel); half-numbers are novellas and are left out.
  EXTRA_POSITIONS = 2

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

  Entry = Struct.new(:name, :position, :count, :id)
  Listing = Struct.new(:hardcover_id, :position, :title, :author, :year, :cover_url, keyword_init: true)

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

  # The books of one Hardcover series: one request, paced like the others. See main_books.
  def series_books(hardcover_id)
    @sleeper.call(@pause) if @requests.positive?
    @requests += 1
    series = post(SERIES_BOOKS_QUERY, id: hardcover_id.to_i)["series_by_pk"] or return []
    self.class.main_books(series)
  end

  # One book per whole number from 1 up to the series' stated length: the best known (most readers) of the original,
  # non-collection books at that number. Anything else (novellas at 0.5, translations, box sets) is dropped, so the
  # list is the series proper, not every edition Hardcover holds.
  def self.main_books(series)
    limit = [ series["primary_books_count"].to_i, 1 ].max + EXTRA_POSITIONS
    best = {}
    Array(series["book_series"]).each do |entry|
      position = entry["position"].to_d
      next unless position.frac.zero? && position.between?(1, limit)
      book = entry["book"] or next
      next if book["title"].to_s.match?(COLLECTION_TITLE)
      current = best[position.to_i]
      best[position.to_i] = book if current.nil? || book["users_count"].to_i > current["users_count"].to_i
    end
    best.sort.map do |number, book|
      url = book.dig("image", "url")
      Listing.new(hardcover_id: book["id"], position: number, title: book["title"].to_s.squish, author: book.dig("contributions", 0, "author", "name"),
               year: book["release_year"], cover_url: (url if cover_url?(url)))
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
        found[edition["isbn_13"]] << Entry.new(series["name"], bs["position"]&.to_d, series["primary_books_count"], series["id"])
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
