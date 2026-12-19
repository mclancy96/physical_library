# One run of importing a LibraryThing export file.
class LibraryImport < ApplicationRecord
  belongs_to :member, optional: true
  has_one_attached :file

  enum :status, { queued: 0, running: 1, finished: 2, failed: 3 }

  def append_log(line)
    self.log = [ log, line ].compact_blank.join("\n").last(20_000)
  end

  def summary = "#{created_count} added, #{updated_count} updated, #{failed_count} failed of #{total_count}"
end
