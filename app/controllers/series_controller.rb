# Browsing is open to everyone; renaming, merging, reordering and deleting is admin-only.
class SeriesController < ApplicationController
  before_action :require_admin, except: %i[index show]
  before_action :set_series, only: %i[show edit update destroy merge check_missing]

  def index
    @query = params[:query].to_s.strip
    scope = Series.all
    scope = scope.where("LOWER(series.name) LIKE ?", "%#{Series.sanitize_sql_like(@query.downcase)}%") if @query.present?
    mine = "SELECT COUNT(*) FROM books JOIN read_statuses ON read_statuses.book_id = books.id AND read_statuses.member_id = #{current_member.id.to_i} AND read_statuses.status = #{ReadStatus.statuses[:completed]} WHERE books.series_id = series.id"
    @series = scope.select("series.*, (SELECT COUNT(*) FROM books WHERE books.series_id = series.id) AS books_count, (#{mine}) AS read_count")
                   .alphabetical.paginate(page: params[:page], per_page: 60, total_entries: scope.count)
  end

  def show
    @books = @series.ordered_books.includes(:authors, :series, :read_statuses, :reservations, borrowings: :member, cover_image_attachment: :blob)
    @read = current_member.read_statuses.completed.where(book_id: @books.map(&:id)).distinct.count(:book_id)
  end

  def new
    @series = Series.new
  end

  def create
    @series = Series.new(series_params)
    if @series.save
      redirect_to series_path(@series), notice: "Added #{@series.name}. Put books in it from each book's edit page."
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit; end

  # Renames the series, sets each book's number, and takes ticked books out of it.
  def update
    Series.transaction do
      @series.update!(series_params)
      @series.books.where(id: Array(params[:positions].try(:keys))).find_each do |book|
        book.update!(series_position: params[:positions][book.id.to_s].presence)
      end
      @series.books.where(id: Array(params[:remove])).find_each { |book| book.update!(series: nil, series_position: nil) }
    end
    if params[:remove].present? && @series.books.reload.none?
      @series.destroy
      redirect_to series_index_path, notice: "Saved. That series has no books left, so it was removed."
    else
      redirect_to series_path(@series), notice: "Saved."
    end
  rescue ActiveRecord::RecordInvalid => e
    @series.restore_attributes
    flash.now[:alert] = e.record.is_a?(Series) && e.record.errors.of_kind?(:name, :taken) ? "Another series is already called that. Use “Merge into another series” to combine them." : e.message
    render :edit, status: :unprocessable_content
  end

  # Asks Hardcover which books this series should have (in the background, a few seconds).
  def check_missing
    return redirect_to @series, alert: "Set HARDCOVER_TOKEN first (see the README)." unless Hardcover.configured?
    SeriesGapsJob.perform_later(@series.id)
    redirect_to @series, notice: "Checking Hardcover. Reload in a few seconds."
  end

  # Moves every book into another series (keeping their numbers) and removes this one.
  def merge
    target = Series.find_by(id: params[:target_id])
    return redirect_to edit_series_path(@series), alert: "Choose a series to merge into." if target.nil? || target == @series

    Series.transaction do
      target.update_columns(hardcover_id: @series.hardcover_id) if target.hardcover_id.nil? && @series.hardcover_id
      @series.books.find_each { |book| book.update!(series: target) }
      Series.where(id: @series.id).destroy_all # already gone if moving its last book removed it
    end
    redirect_to series_path(target), notice: "Merged into “#{target.name}”."
  end

  # The books stay in the library; they just lose their series.
  def destroy
    name = @series.name
    @series.destroy
    redirect_to series_index_path, notice: "Deleted “#{name}”. Its books are still in your library."
  end

  private

  def set_series
    @series = Series.find(params[:id])
  end

  # Authors are chosen by id from the dropdown (several allowed); leaving the key out leaves them alone.
  def series_params
    params.fetch(:series, {}).permit(:name, author_ids: [])
  end
end
