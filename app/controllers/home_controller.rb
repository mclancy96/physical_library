class HomeController < ApplicationController
  def show
    Lending.expire_reservations!
    reads = current_member.read_statuses.includes(book: [ :authors, { cover_image_attachment: :blob } ])
    @reading = reads.reading.order(updated_at: :desc)
    @recently_finished = reads.completed.order(finished_on: :desc).limit(6)
    @borrowings = current_member.borrowings.active.includes(:book).order(:due_on)
    @reservations = current_member.reservations.active.includes(:book).order(:reserved_on)
    @recent_likes = Like.includes(:member, book: { cover_image_attachment: :blob }).order(created_at: :desc).limit(6)
    @recently_added = Book.includes(:authors, cover_image_attachment: :blob).order(created_at: :desc).limit(6)
    @stats = { books: Book.count, authors: Author.count, read: current_member.read_statuses.completed.count, lent: Borrowing.active.count }
  end
end
