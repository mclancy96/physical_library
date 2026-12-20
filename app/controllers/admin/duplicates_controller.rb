# Suggests records that probably mean the same thing, and merges the ones an admin picks.
class Admin::DuplicatesController < ApplicationController
  before_action :require_admin

  def show
    finder = DuplicateFinder.new
    @groups = finder.call
    @books = finder.books
    @kinds = Merger::KINDS.keys
    @all = Merger::KINDS.transform_values { |model| model.order(Arel.sql("LOWER(name)")).pluck(:name, :id) }
  end

  def create
    count = Merger.call(kind: params[:kind], into_id: params[:into_id], from_ids: params[:from_ids])
    redirect_to admin_duplicates_path, notice: "Merged #{count} #{count == 1 ? 'duplicate' : 'duplicates'}.", status: :see_other
  rescue Merger::Error, ActiveRecord::RecordInvalid => e
    redirect_to admin_duplicates_path, alert: e.message, status: :see_other
  end
end
