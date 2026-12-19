class Like < ApplicationRecord
  belongs_to :member
  belongs_to :book
  validates :book_id, uniqueness: { scope: :member_id }
end
