# "Pick something for me": a book you haven't started and could take off the shelf today, chosen to resemble what you
# have enjoyed (see BookPicker), narrowed by genre, shelf or length. "Not this one" asks again and skips the ones already shown.
class PicksController < ApplicationController
  LENGTHS = [ [ "Any length", "" ], [ "Under 200 pages", "200" ], [ "Under 350 pages", "350" ], [ "Under 500 pages", "500" ] ].freeze

  def show
    @genres = Genre.order(Arel.sql("LOWER(name)"))
    @shelves = Shelf.alphabetical
    @tags = current_member.tags.alphabetical
    @skipped = params[:skip].to_s.split(",").map(&:to_i).first(200)
    candidates = scope
    @count = candidates.count
    pick = BookPicker.new(current_member, candidates:, skip: @skipped).call
    # Everything matching has been shown: start over rather than dead-end.
    pick ||= BookPicker.new(current_member, candidates:).call.tap { @skipped = [] } if @count.positive?
    @book, @reason, @personal = pick&.book, pick&.reason, pick&.personal
  end

  private

  def scope
    started = ReadStatus.where(member: current_member, status: %i[reading completed abandoned]).select(:book_id)
    books = Book.owned.where.not(id: started).where.not(id: Borrowing.active.select(:book_id))
                .includes(:authors, :series, :genres, :shelf, cover_image_attachment: :blob)
    books = books.joins(:book_genres).where(book_genres: { genre_id: params[:genre_id] }) if params[:genre_id].present?
    books = books.where(shelf_id: params[:shelf_id]) if params[:shelf_id].present?
    books = books.where(id: Tagging.where(tag_id: current_member.tags.where(id: params[:tag_id]).select(:id)).select(:book_id)) if params[:tag_id].present?
    books = books.where(page_count: 1..params[:max_pages].to_i) if params[:max_pages].to_i.positive?
    books
  end
end
