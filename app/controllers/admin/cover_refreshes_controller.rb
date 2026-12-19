class Admin::CoverRefreshesController < ApplicationController
  before_action :require_admin

  def create
    CoverRefreshJob.perform_later(replace: params[:replace] == "1")
    redirect_to admin_imports_path, notice: "Fetching covers in the background, about one book a second."
  end
end
