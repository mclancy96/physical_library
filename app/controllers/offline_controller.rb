# The offline view (cached by the service worker), the catalog it searches, and the sync endpoint
# that receives what was done offline.
class OfflineController < ApplicationController
  allow_unauthenticated_access only: :show
  skip_before_action :require_setup, only: :show
  skip_forgery_protection only: :token

  def show
    render layout: "offline"
  end

  def catalog
    render json: Offline::Catalog.new(member: current_member).as_json
  end

  # A fresh CSRF token for the offline view's cached page, whose own token may be stale.
  def token
    response.headers["Cache-Control"] = "no-store"
    render json: { token: form_authenticity_token, member_id: current_member.id }
  end

  def sync
    ops = params.require(:ops)
    ops = ops.map { |op| op.permit(:key, :type, :isbn, :book_id, :status, :last_page_read, :rating, :at, :member_id).to_h }
    render json: Offline::Sync.new(member: current_member).call(ops)
  end
end
