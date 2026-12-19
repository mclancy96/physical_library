class ReservationsController < ApplicationController
  def create
    book = Book.find(params[:book_id])
    result = Lending.new(member: current_member).reserve(book)
    if result.success?
      redirect_to book, notice: "Reserved. You're number #{book.reservations.active.count} in line."
    else
      redirect_to book, alert: result.error
    end
  end

  def destroy
    reservation = Reservation.find(params[:id])
    if admin? || reservation.member == current_member
      reservation.cancel!
      redirect_back fallback_location: reservation.book, notice: "Reservation cancelled."
    else
      redirect_back fallback_location: reservation.book, alert: "That isn't your reservation."
    end
  end
end
