class SeriesAuthor < ApplicationRecord
  belongs_to :series
  belongs_to :author
end
