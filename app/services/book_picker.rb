# Chooses a book for someone from a set of candidates, by how much it resembles what they have enjoyed: the same
# author, the next book in a series they're reading, the same genres, the same Dewey area. Books they finished and rated
# highly (or liked) count for most; ones they rated low or gave up on count against. With nothing read yet it simply
# picks at random.
class BookPicker
  Pick = Struct.new(:book, :reason, :personal, keyword_init: true)

  # How much a shared author, series, genre or Dewey area matters.
  FEATURE_WEIGHT = { author: 3.0, series: 2.5, genre: 1.5, dewey3: 1.5, dewey2: 0.5 }.freeze
  # How a finished book counts, by the member's own rating (no rating: they finished it, so mildly positive).
  RATING_WEIGHT = { 1 => -1.5, 2 => -0.5, 3 => 0.5, 4 => 1.5, 5 => 2.0 }.freeze
  LIKED_BONUS = 1.0
  ABANDONED_WEIGHT = -1.0
  JITTER = 0.4

  def initialize(member, candidates:, skip: [], random: Random.new)
    @member = member
    @candidates = candidates
    @skip = skip
    @random = random
  end

  # The best-matching book not already shown, or nil when nothing is left to offer.
  def call
    pool = @candidates.where.not(id: @skip).includes(:authors, :genres, :series, :dewey_code).to_a
    return nil if pool.empty?
    return Pick.new(book: pool.sample(random: @random), reason: nil, personal: false) if profile.empty?

    scored = pool.map { |book| [ book, *score(book) ] }
    book, _total, reason = scored.max_by { |_, total, _| total + @random.rand * JITTER }
    Pick.new(book:, reason:, personal: true)
  end

  private

  # feature => weight, built from everything the member has finished, rated, liked or given up on.
  def profile
    @profile ||= begin
      weights = Hash.new(0.0)
      @sources = Hash.new { |h, k| h[k] = [] } # feature => [[weight, book]], for the "because you read…" line
      liked = @member.likes.pluck(:book_id).to_set
      reads.each do |read|
        weight = weight_of(read, liked.include?(read.book_id))
        next if weight.zero?
        features(read.book).each do |feature|
          weights[feature] += weight
          @sources[feature] << [ weight, read.book ] if weight.positive?
        end
      end
      weights.reject { |_, w| w.zero? }
    end
  end

  def reads
    @reads ||= @member.read_statuses.where(status: %i[completed abandoned])
                      .includes(book: [ :authors, :genres, :series, :dewey_code ]).to_a.select(&:book)
  end

  def weight_of(read, liked)
    return ABANDONED_WEIGHT if read.abandoned?
    (RATING_WEIGHT[read.rating] || 1.0) + (liked ? LIKED_BONUS : 0)
  end

  def features(book)
    list = book.authors.map { |a| [ :author, a.id ] } + book.genres.map { |g| [ :genre, g.id ] }
    list << [ :series, book.series_id ] if book.series_id
    if (code = book.dewey_code&.code.to_s[/\A\d{3}/])
      list << [ :dewey3, code ] << [ :dewey2, code[0, 2] ]
    end
    list
  end

  # [total score, reason] for one candidate.
  def score(book)
    parts = Hash.new(0.0)
    genres = book.genres.map { |g| [ :genre, g.id ] }
    (features(book) - genres).each { |f| parts[f] += profile.fetch(f, 0.0) * FEATURE_WEIGHT.fetch(f.first) }
    # Genres are averaged, so a book tagged with ten of them doesn't beat one that fits closely.
    genres.each { |f| parts[f] += profile.fetch(f, 0.0) * FEATURE_WEIGHT[:genre] / [ genres.size, 1 ].max }
    parts[[ :series, book.series_id ]] += 1.5 if next_in_series?(book)

    total = parts.values.sum
    [ total, total.positive? ? reason_for(book, parts) : nil ]
  end

  def next_in_series?(book)
    return false unless book.series_id && book.series_position && profile.fetch([ :series, book.series_id ], 0).positive?
    furthest = reads.select { |r| r.completed? && r.book.series_id == book.series_id }.filter_map { |r| r.book.series_position }.max
    furthest && book.series_position > furthest && book.series_position <= furthest + 1.1
  end

  def reason_for(book, parts)
    feature, = parts.max_by { |_, value| value }
    return nil unless parts[feature].positive?
    source = @sources[feature].max_by(&:first)&.last
    case feature.first
    when :author then "More by #{book.authors.find { |a| a.id == feature.last }&.name}#{" — you enjoyed #{source.title}" if source}"
    when :series then next_in_series?(book) ? "Next in #{book.series.name}" : "Part of #{book.series.name}, which you've been reading"
    when :genre then "Like #{source&.title || 'books you enjoyed'} — #{book.genres.find { |g| g.id == feature.last }&.name}"
    else "On the same shelf area as #{source&.title || 'books you enjoyed'}"
    end
  end
end
