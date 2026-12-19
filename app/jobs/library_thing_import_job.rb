class LibraryThingImportJob < ApplicationJob
  queue_as :default

  def perform(import_id)
    import = LibraryImport.find(import_id)
    Current.acting_member = import.member
    LibraryThing::Importer.new(import).run
    import.reload
    # Covers for the whole import in one paced pass (Open Library, then Hardcover in batches), not a burst of
    # one request per book.
    CoverRefreshJob.perform_later if import.finished? && import.fetch_covers?
    SeriesLookupJob.perform_later if import.finished? && import.lookup_series?
  ensure
    Current.reset
  end
end
