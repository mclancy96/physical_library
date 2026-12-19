# Dewey Decimal classes. Level 1 "800" Literature → 2 "810" American literature → 3 "813" →
# 4 "813.5" → 5 "813.54" and so on. Levels 1–2 come from db/seeds/dewey_summaries.yml, 4+ from
# dewey_codes.json; level 3 rows are created on seed (their wording fills in from imports).
class DeweyCode < ApplicationRecord
  has_many :books, dependent: :nullify

  validates :code, presence: true, uniqueness: true

  scope :top_level, -> { where(level: 1).order(:code) }

  def label = [ code, description ].compact_blank.join(" – ")

  def parent
    case level
    when ..1 then nil
    when 2 then DeweyCode.find_by(level: 1, code: "#{code[0]}00")
    when 3 then DeweyCode.find_by(level: 2, code: "#{code[0, 2]}0")
    when 4 then DeweyCode.find_by(level: 3, code: code[0, 3])
    else DeweyCode.find_by(level: level - 1, code: code[0...-1])
    end
  end

  def children
    scope = case level
    when 1 then DeweyCode.where(level: 2).where("code LIKE ?", "#{code[0]}_0")
    when 2 then DeweyCode.where(level: 3).where("code LIKE ?", "#{code[0, 2]}_")
    else DeweyCode.where(level: level + 1).where("code LIKE ?", "#{self.class.sanitize_sql_like(code)}%")
    end
    scope.order(:code)
  end

  def ancestors
    list = []
    node = self
    list.unshift(node) while (node = node.parent)
    list
  end

  def path = ancestors + [ self ]

  # Most specific known class for a number like "813.54" (falls back to "813.5", "813", "810", "800").
  def self.best_match(number)
    number = number.to_s.strip[/\d{3}(\.\d+)?/]
    return nil if number.blank?
    candidates = [ number ]
    candidates << candidates.last.chop.delete_suffix(".") while candidates.last.length > 3
    candidates += [ "#{number[0, 2]}0", "#{number[0]}00" ]
    candidates.each do |c|
      found = find_by(code: c)
      return found if found
    end
    nil
  end
end
