# Import a LibraryThing export (Your books → More → Export: CSV, tab-delimited or JSON).
class Admin::ImportsController < ApplicationController
  before_action :require_admin

  def index
    @imports = LibraryImport.order(created_at: :desc).limit(20)
    @pending_series = SeriesLookup.pending.count
    @recheck_series = SeriesLookup.pending(recheck: true).count
    @series_unlinked = SeriesGaps.unlinked.count
    @series_to_check = Series.where(entries_checked_at: nil).count
    @series_stale = SeriesGaps.due(recheck: true).count - SeriesGaps.due.count
    @missing_covers = Book.where("isbn13 IS NOT NULL OR isbn10 IS NOT NULL").where.missing(:cover_image_attachment).count
  end

  def new
    @import = LibraryImport.new
  end

  def create
    file = params.dig(:library_import, :file)
    return redirect_to new_admin_import_path, alert: "Choose your LibraryThing export file." if file.blank?

    @import = LibraryImport.create!(member: current_member, filename: file.original_filename, file: file, status: :queued,
                                    fetch_covers: params.dig(:library_import, :fetch_covers) != "0",
                                    lookup_series: params.dig(:library_import, :lookup_series) != "0")
    LibraryThingImportJob.perform_later(@import.id)
    redirect_to admin_import_path(@import)
  end

  def show
    @import = LibraryImport.find(params[:id])
  end
end
