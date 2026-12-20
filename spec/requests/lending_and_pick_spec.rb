require "rails_helper"

RSpec.describe "Lending to non-members and picking a book", type: :request do
  let(:admin) { create(:member, :admin) }
  let(:book) { create(:book, title: "Dune") }

  describe "lending to a name" do
    it "lets an admin lend to someone who isn't a member, and take it back" do
      sign_in admin
      post book_borrowings_path(book), params: { borrower_name: "  Aunt   Carol " }, headers: ua
      expect(response).to redirect_to(book_path(book))
      expect(flash[:notice]).to eq("Lent to Aunt Carol.")

      loan = book.borrowings.active.first
      expect(loan.member).to be_nil
      expect(loan.borrower_name).to eq("Aunt Carol")
      expect(loan.due_on).to eq(Date.current + AppSetting.current.loan_days.days)
      expect(book.reload).to be_borrowed

      get book_path(book), headers: ua
      expect(response.body).to include("Borrowed by").and include("Aunt Carol")
      get borrowings_path, headers: ua
      expect(response.body).to include("Aunt Carol")

      patch return_borrowing_path(loan), headers: ua
      expect(loan.reload.returned_on).to eq(Date.current)
      get book_path(book), headers: ua
      expect(response.body).to include("Aunt Carol") # in the lending history
    end

    it "won't lend a book that is already out, or without a name" do
      sign_in admin
      post book_borrowings_path(book), params: { borrower_name: "Carol" }, headers: ua
      post book_borrowings_path(book), params: { borrower_name: "Dave" }, headers: ua
      expect(flash[:alert]).to include("already borrowed")
      expect(book.borrowings.count).to eq(1)

      other = create(:book)
      post book_borrowings_path(other), params: { borrower_name: "   ", member_id: "" }, headers: ua
      expect(other.borrowings.count).to eq(1) # a blank name falls back to lending to the admin themself
    end

    it "is admin only" do
      sign_in create(:member)
      post book_borrowings_path(book), params: { borrower_name: "Carol" }, headers: ua
      expect(book.borrowings.where(borrower_name: "Carol")).to be_none
    end

    it "needs a member or a name, never both" do
      loan = Borrowing.new(book:, borrowed_on: Date.current, due_on: Date.current + 7)
      expect(loan).not_to be_valid
      loan.member = admin
      loan.borrower_name = "Carol"
      expect(loan).not_to be_valid
      loan.member = nil
      expect(loan).to be_valid
    end

    it "shows who has it in the offline catalog" do
      Borrowing.create!(book:, borrower_name: "Carol", borrowed_on: Date.current, due_on: Date.current + 14)
      entry = Offline::Catalog.new(member: admin).as_json[:books].find { |b| b[:id] == book.id }
      expect(entry[:borrowed_by]).to eq("Carol")
    end
  end

  describe "pick something for me" do
    it "offers a book you haven't started and can take off the shelf today" do
      me = create(:member)
      shelf = create(:book, title: "Fresh")
      started = create(:book, title: "Started")
      finished = create(:book, title: "Finished")
      out = create(:book, title: "Out")
      wish = create(:book, title: "Wished", owned: false)
      me.read_statuses.create!(book: started, status: :reading)
      me.read_statuses.create!(book: finished, status: :completed)
      Borrowing.create!(book: out, borrower_name: "Carol", borrowed_on: Date.current, due_on: Date.current + 14)
      sign_in me

      get pick_path, headers: ua
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Fresh")
      expect(response.body).not_to include("Started", "Finished", "Out</", "Wished")
      expect(response.body).to include("1 book matches")
    end

    it "narrows by genre, shelf and length, and says when nothing fits" do
      me = create(:member)
      short = create(:book, title: "Short Fantasy", page_count: 150)
      long = create(:book, title: "Long Fantasy", page_count: 900)
      fantasy = Genre.create!(name: "Fantasy")
      BookGenre.create!(book: short, genre: fantasy)
      BookGenre.create!(book: long, genre: fantasy)
      sign_in me

      get pick_path(genre_id: fantasy.id, max_pages: 200), headers: ua
      expect(response.body).to include("Short Fantasy")
      expect(response.body).not_to include("Long Fantasy")

      get pick_path(genre_id: fantasy.id, max_pages: 100), headers: ua
      expect(response.body).to include("Nothing matches")
    end

    it "gives a different book each time you say no, and starts over when it has run out" do
      me = create(:member)
      a = create(:book, title: "Alpha")
      b = create(:book, title: "Bravo")
      sign_in me

      get pick_path(skip: a.id), headers: ua
      expect(response.body).to include("Bravo")
      expect(response.body).not_to include("Alpha")

      get pick_path(skip: "#{a.id},#{b.id}"), headers: ua
      expect(response.body).to match(/Alpha|Bravo/)
    end

    it "can start the book you were offered" do
      me = create(:member)
      book = create(:book)
      sign_in me
      patch book_read_status_path(book), params: { read_status: { status: "reading" } }, headers: ua
      expect(me.reading_status_for(book)).to be_reading
    end
  end
end
