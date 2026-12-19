require "rails_helper"

RSpec.describe Lending do
  let(:alice) { create(:member) }
  let(:bob) { create(:member) }
  let(:book) { create(:book) }

  it "borrows, starts a read, and returns" do
    result = Lending.new(member: alice).borrow(book)
    expect(result).to be_success
    expect(result.record.due_on).to eq(Date.current + 30)
    expect(alice.reading_status_for(book)).to be_reading
    expect(Lending.new(member: bob).borrow(book).error).to match(/already borrowed/)

    Lending.new(member: alice).return(result.record)
    expect(book.reload).to be_available
  end

  it "enforces the borrowing limit from settings" do
    AppSetting.current.update!(max_borrowings: 1)
    Lending.new(member: alice).borrow(create(:book))
    expect(Lending.new(member: alice).borrow(book).error).to match(/up to 1/)
  end

  it "reserves borrowed books and gives the first in line priority" do
    loan = Lending.new(member: alice).borrow(book).record
    expect(Lending.new(member: bob).reserve(create(:book)).error).to match(/available/)
    reservation = Lending.new(member: bob).reserve(book).record
    expect(reservation).to be_active
    Lending.new(member: alice).return(loan)

    carol = create(:member)
    expect(Lending.new(member: carol).borrow(book).error).to match(/reserved this book first/)
    expect(Lending.new(member: bob).borrow(book)).to be_success
    expect(reservation.reload).to be_fulfilled
  end

  it "expires old reservations" do
    Lending.new(member: alice).borrow(book)
    r = Lending.new(member: bob).reserve(book).record
    Lending.expire_reservations!(r.expires_on + 1)
    expect(r.reload).to be_expired
  end
end
