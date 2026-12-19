class LibraryThingImportJob < ApplicationJob
  queue_as :default

  def perform(import_id)
    import = LibraryImport.find(import_id)
    Current.acting_member = import.member
    LibraryThing::Importer.new(import).run
    SeriesLookupJob.perform_later if import.reload.finished? && import.lookup_series?
  ensure
    Current.reset
  end
end
