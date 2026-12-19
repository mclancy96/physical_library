class SeriesController < ApplicationController
  def index
    @query = params[:query].to_s.strip
    scope = Series.all
    scope = scope.where("LOWER(series.name) LIKE ?", "%#{Series.sanitize_sql_like(@query.downcase)}%") if @query.present?
    mine = "SELECT COUNT(*) FROM books JOIN read_statuses ON read_statuses.book_id = books.id AND read_statuses.member_id = #{current_member.id.to_i} AND read_statuses.status = #{ReadStatus.statuses[:completed]} WHERE books.series_id = series.id"
    @series = scope.select("series.*, (SELECT COUNT(*) FROM books WHERE books.series_id = series.id) AS books_count, (#{mine}) AS read_count")
                   .alphabetical.paginate(page: params[:page], per_page: 60, total_entries: scope.count)
  end

  def show
    @series = Series.find(params[:id])
    @books = @series.ordered_books.includes(:authors, :series, :read_statuses, :reservations, borrowings: :member, cover_image_attachment: :blob)
    @read = current_member.read_statuses.completed.where(book_id: @books.map(&:id)).distinct.count(:book_id)
  end
end
