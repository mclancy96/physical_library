class Admin::SeriesGapsController < ApplicationController
  before_action :require_admin

  # recheck=1 asks again about series whose list is over a month old; otherwise only series never asked about.
  def create
    return redirect_to admin_imports_path, alert: "Set HARDCOVER_TOKEN first (see the README)." unless Hardcover.configured?

    SeriesGapsJob.perform_later(nil, recheck: params[:recheck] == "1")
    redirect_to admin_imports_path, notice: "Looking up the books in each series in the background, about three seconds a series."
  end
end
