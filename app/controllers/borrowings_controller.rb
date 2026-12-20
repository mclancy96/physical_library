class BorrowingsController < ApplicationController
  def index
    @active = Borrowing.active.includes(:book, :member).order(:due_on)
    @active = @active.where(member: current_member) unless admin? || params[:all].present?
    @returned = Borrowing.returned.includes(:book, :member).order(returned_on: :desc).limit(50)
    @returned = @returned.where(member: current_member) unless admin? || params[:all].present?
  end

  # Admins can lend a book to anyone, a member or a name; members borrow for themselves.
  def create
    book = Book.find(params[:book_id])
    if admin? && params[:borrower_name].present?
      result = Lending.new.lend_to_name(book, params[:borrower_name])
      return redirect_to book, (result.success? ? { notice: "Lent to #{result.record.borrower_name}." } : { alert: result.error })
    end
    member = admin? && params[:member_id].present? ? Member.find(params[:member_id]) : current_member
    result = Lending.new(member:).borrow(book)
    if result.success?
      redirect_to book, notice: member == current_member ? "Borrowed until #{result.record.due_on.to_fs(:long)}." : "Lent to #{member.name}."
    else
      redirect_to book, alert: result.error
    end
  end

  def return
    borrowing = Borrowing.find(params[:id])
    return redirect_back(fallback_location: borrowings_path, alert: "Only the borrower or an admin can return this.") unless admin? || borrowing.member == current_member
    Lending.new(member: borrowing.member).return(borrowing)
    redirect_back fallback_location: borrowing.book, notice: "Returned #{borrowing.book.title}."
  end
end
