class ApplicationController < ActionController::Base
  include Authentication

  helper Playbook::PbKitHelper

  allow_browser versions: :modern
  prepend_before_action :require_setup
  helper_method :current_member, :admin?

  private

  def current_member = Current.member
  def admin? = current_member&.admin?

  def require_admin
    redirect_back fallback_location: root_path, alert: "Only an admin can do that." unless admin?
  end

  # Until the first account exists, everything goes to the setup screen.
  def require_setup
    redirect_to new_setup_path if Member.setup_required?
  end
end
