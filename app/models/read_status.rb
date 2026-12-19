# One member's reading of one book: status, progress, dates and their own rating.
class ReadStatus < ApplicationRecord
  include Auditable

  belongs_to :member
  belongs_to :book

  enum :status, { unread: 0, reading: 1, completed: 2, abandoned: 3 }

  validates :rating, inclusion: { in: 1..5 }, allow_nil: true
  validates :last_page_read, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true

  before_save :stamp_dates

  def progress_percent
    return 100 if completed?
    pages = book.page_count.to_i
    return nil unless pages.positive? && last_page_read
    [ (last_page_read * 100.0 / pages).round, 100 ].min
  end

  private

  def stamp_dates
    self.started_on ||= Date.current if reading?
    self.finished_on ||= Date.current if completed?
    self.finished_on = nil if reading? || unread?
  end
end
