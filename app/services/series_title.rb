# Many catalogs put the series in the title: "Final Offer (Dreamland Billionaires, 3)",
# "Love Redesigned (Lakefront Billionaires Book 1)", "The Drawing of the Three: (The Dark Tower #2)".
# Only numbered forms are treated as series, since "(Penguin Classics)" or "(Spanish Edition)" aren't.
module SeriesTitle
  Result = Struct.new(:title, :series, :position)

  NUMBER = '(?<pos>\d+(?:\.\d+)?)'.freeze
  PATTERNS = [
    /\A(?<title>.+?)\s*:?\s*\((?<series>[^()]+?),\s*(?:book\s*|vol\.?\s*|volume\s*)?#?#{NUMBER}\)\s*\z/i,
    /\A(?<title>.+?)\s*:?\s*\((?<series>[^()]+?)\s*(?:#\s*|book\s+|vol\.?\s+|volume\s+)#{NUMBER}\)\s*\z/i
  ].freeze
  REPEATED_NUMBER = /\s*\((?:volume\s+|book\s+|vol\.?\s+)?\d+\)\s*\z/i
  NOT_A_SERIES = /edition|movie|tie-in|annotated|illustrated|reprint|large print|paperback|hardcover/i

  module_function

  # Result when the title ends with a numbered series, otherwise nil.
  def split(raw)
    text = raw.to_s.strip
    # "(Series, Book 2) (2)" and "(Series Book 4) (Volume 4)" repeat the number at the end.
    [ text, text.sub(REPEATED_NUMBER, "") ].uniq.each do |candidate|
      PATTERNS.each do |pattern|
        m = pattern.match(candidate)
        next unless m
        series = clean_series(m[:series])
        position = BigDecimal(m[:pos])
        next if series.blank? || series.match?(NOT_A_SERIES) || position > 500 || m[:title].strip.blank?
        return Result.new(m[:title].strip, series, position)
      end
    end
    nil
  end

  def clean_series(name) = name.to_s.squish.sub(/\s+series\z/i, "").presence
end
