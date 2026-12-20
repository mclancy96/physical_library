# One member's own label for books ("Cookbooks", "Kids"). Private to that member.
class Tag < ApplicationRecord
  belongs_to :member
  has_many :taggings, dependent: :destroy
  has_many :books, through: :taggings

  normalizes :name, with: ->(n) { n.to_s.squish }
  validates :name, presence: true, length: { maximum: 40 }, uniqueness: { scope: :member_id, case_sensitive: false }

  scope :alphabetical, -> { order(Arel.sql("LOWER(tags.name)")) }

  # The member's tag of this name, whatever its capitals; made if there isn't one yet.
  def self.for(member, name)
    name = name.to_s.squish
    return nil if name.blank?
    member.tags.where("LOWER(name) = ?", name.downcase).first || member.tags.create!(name:)
  end
end
