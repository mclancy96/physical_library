# Looks up the books each series should have (see SeriesGaps), in the background: about three seconds a series.
class SeriesGapsJob < ApplicationJob
  queue_as :default

  def perform(series_id = nil, recheck: false)
    return unless Hardcover.configured?
    SeriesGaps.new.call(only: (Series.find_by(id: series_id) if series_id), recheck:)
  rescue Hardcover::Error => e
    Rails.logger.warn("[series gaps] stopped: #{e.message}")
  end
end
