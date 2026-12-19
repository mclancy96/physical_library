class Admin::SeriesLookupsController < ApplicationController
  before_action :require_admin

  def create
    return redirect_to admin_imports_path, alert: "Set HARDCOVER_TOKEN first (see the README)." unless Hardcover.configured?

    SeriesLookupJob.perform_later
    redirect_to admin_imports_path, notice: "Looking up series in the background. Refresh in a minute or two."
  end
end
