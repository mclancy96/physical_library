# ISBN helpers: clean up scanned/typed values and convert between ISBN-10 and ISBN-13.
module Isbn
  module_function

  def clean(value) = value.to_s.upcase.gsub(/[^0-9X]/, "")

  def valid10?(isbn)
    isbn = clean(isbn)
    return false unless isbn.match?(/\A\d{9}[\dX]\z/)
    sum = isbn.chars.each_with_index.sum { |c, i| (c == "X" ? 10 : c.to_i) * (10 - i) }
    (sum % 11).zero?
  end

  def valid13?(isbn)
    isbn = clean(isbn)
    return false unless isbn.match?(/\A97[89]\d{10}\z/)
    sum = isbn.chars.each_with_index.sum { |c, i| c.to_i * (i.even? ? 1 : 3) }
    (sum % 10).zero?
  end

  def valid?(isbn) = valid10?(isbn) || valid13?(isbn)

  def to13(isbn)
    isbn = clean(isbn)
    return isbn if valid13?(isbn)
    return nil unless valid10?(isbn)
    core = "978#{isbn[0, 9]}"
    check = (10 - core.chars.each_with_index.sum { |c, i| c.to_i * (i.even? ? 1 : 3) } % 10) % 10
    "#{core}#{check}"
  end

  def to10(isbn)
    isbn = clean(isbn)
    return isbn if valid10?(isbn)
    return nil unless valid13?(isbn) && isbn.start_with?("978")
    core = isbn[3, 9]
    check = (11 - core.chars.each_with_index.sum { |c, i| c.to_i * (10 - i) } % 11) % 11
    "#{core}#{check == 10 ? 'X' : check}"
  end
end
