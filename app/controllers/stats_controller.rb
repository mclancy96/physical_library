# Reading stats for the signed-in member, and a short overview of the whole library.
class StatsController < ApplicationController
  def show
    done = current_member.read_statuses.completed.where.not(finished_on: nil)
    @year = (params[:year] || Date.current.year).to_i
    @years = done.group("strftime('%Y', finished_on)").count.transform_keys(&:to_i).sort.to_h
    in_year = done.where(finished_on: Date.new(@year, 1, 1)..Date.new(@year, 12, 31))
    @finished = in_year.count
    @by_month = in_year.group("CAST(strftime('%m', finished_on) AS INTEGER)").count
    @pages = Book.where(id: in_year.select(:book_id)).sum(:page_count)
    @average_rating = in_year.where.not(rating: nil).average(:rating)&.round(1)
    @ratings = in_year.where.not(rating: nil).group(:rating).count
    book_ids = in_year.select(:book_id)
    @top_authors = Author.joins(:author_books).where(author_books: { book_id: book_ids }).group("authors.id", "authors.name").order(Arel.sql("COUNT(*) DESC"), "authors.name").limit(5).count
    @top_genres = Genre.joins(:book_genres).where(book_genres: { book_id: book_ids }).group("genres.id", "genres.name").order(Arel.sql("COUNT(*) DESC"), "genres.name").limit(5).count
    @reading_now = current_member.read_statuses.reading.count
    @goal = current_member.reading_goal

    owned = Book.owned
    @library = { books: owned.count, authors: Author.count, series: Series.count, pages: owned.sum(:page_count), wishlist: Book.wishlisted.count,
                 unread: owned.where.not(id: current_member.read_statuses.where(status: %i[reading completed abandoned]).select(:book_id)).count }
  end
end
