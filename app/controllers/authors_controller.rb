class AuthorsController < ApplicationController
  before_action :require_admin, only: %i[edit update]
  before_action :set_author, only: %i[show edit update]

  def index
    @query = params[:query].to_s.strip
    scope = Author.all
    scope = scope.where("LOWER(authors.name) LIKE ?", "%#{Author.sanitize_sql_like(@query.downcase)}%") if @query.present?
    @authors = scope.select("authors.*, (SELECT COUNT(*) FROM author_books WHERE author_books.author_id = authors.id) AS books_count")
                    .order(Arel.sql("LOWER(authors.name)")).paginate(page: params[:page], per_page: 60, total_entries: scope.count)
  end

  def show
    @books = @author.books.includes(:authors, cover_image_attachment: :blob).alphabetical
  end

  def edit; end

  def update
    if @author.update(params.expect(author: %i[name biography born_on]))
      redirect_to @author, notice: "Saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  private

  def set_author = @author = Author.find(params[:id])
end
