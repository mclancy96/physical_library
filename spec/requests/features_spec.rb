require "rails_helper"

RSpec.describe "Wishlist, reading goal, stats and export", type: :request do
  let(:member) { create(:member) }
  let(:admin) { create(:member, admin: true) }
  before { sign_in member }

  def titles = Nokogiri::HTML(response.body).css(".book-item-title").map(&:text)

  describe "wishlist" do
    let!(:owned) { create(:book, title: "On my shelf") }
    let!(:wanted) { create(:book, title: "Want this one", owned: false) }

    it "keeps wishlist books out of the library until you ask for them" do
      get books_path, headers: ua
      expect(titles).to eq([ "On my shelf" ])
      get books_path(filter: "wishlist"), headers: ua
      expect(titles).to eq([ "Want this one" ])
    end

    it "still finds a wishlist book when searching, marked as wishlist" do
      get books_path(query: "Want this"), headers: ua
      expect(titles).to eq([ "Want this one" ])
      expect(response.body).to include("Wishlist")
    end

    it "doesn't count them as books you own or offer to borrow them" do
      get root_path, headers: ua
      expect(Nokogiri::HTML(response.body).css(".stat-strip-item").first.text).to include("1")
      get book_path(wanted), headers: ua
      expect(response.body).to include("Wishlist")
      expect(response.body).not_to include(">Borrow<")
    end

    it "flags them in the offline catalog so a scan can say 'on your wishlist'" do
      books = Offline::Catalog.new(member: member).as_json[:books]
      expect(books.find { |b| b[:title] == "Want this one" }[:owned]).to be(false)
      expect(books.find { |b| b[:title] == "On my shelf" }).not_to have_key(:owned)
    end

    it "lets an admin move a book between wishlist and shelf" do
      sign_in admin
      patch book_path(wanted), params: { book: { owned: "true" } }, headers: ua
      expect(wanted.reload).to be_owned
      patch book_path(wanted), params: { book: { owned: "false" } }, headers: ua
      expect(wanted.reload).not_to be_owned
    end

    it "tells a scan the book is already wanted" do
      wanted.update!(isbn13: "9780306406157")
      sign_in admin
      post lookup_books_path, params: { isbn: "9780306406157" }, headers: ua
      expect(response).to redirect_to(book_path(wanted))
      expect(flash[:notice]).to include("wishlist")
    end
  end

  describe "reading goal" do
    it "is saved on the account page and shown on Home" do
      patch account_path, params: { member: { reading_goal: "12" } }, headers: ua
      expect(member.reload.reading_goal).to eq(12)
      book = create(:book)
      member.read_statuses.create!(book: book, status: :completed, finished_on: Date.current)
      get root_path, headers: ua
      expect(response.body).to include("reading goal", "1 of 12 books")
    end

    it "refuses a nonsense goal" do
      patch account_path, params: { member: { reading_goal: "-3" } }, headers: ua
      expect(member.reload.reading_goal).to be_nil
    end
  end

  describe "stats" do
    it "summarises the year" do
      a = create(:book, title: "Alpha", page_count: 100, author_names: "Ann Author")
      b = create(:book, title: "Beta", page_count: 250, author_names: "Ann Author")
      member.read_statuses.create!(book: a, status: :completed, finished_on: Date.current, rating: 4)
      member.read_statuses.create!(book: b, status: :completed, finished_on: Date.current, rating: 5)
      member.read_statuses.create!(book: create(:book), status: :completed, finished_on: Date.current - 2.years)
      get stats_path, headers: ua
      expect(response).to have_http_status(:ok)
      doc = Nokogiri::HTML(response.body)
      strip = doc.css(".stat-strip-item").map { |e| e.text.squish }
      expect(strip.first).to start_with("2")
      expect(strip).to include(a_string_starting_with("350"), a_string_starting_with("4.5"))
      expect(doc.css("ol li").first.text).to include("Ann Author").and include("× 2")
      get stats_path(year: Date.current.year - 2), headers: ua
      expect(Nokogiri::HTML(response.body).css(".stat-strip-item").first.text.squish).to start_with("1")
    end

    it "works with no reading at all" do
      get stats_path, headers: ua
      expect(response).to have_http_status(:ok)
    end
  end

  describe "export" do
    it "downloads the catalog with your reading, and protects against spreadsheet formulas" do
      book = create(:book, title: "=1+1", author_names: "Ann Author", isbn13: "9780306406157")
      member.read_statuses.create!(book: book, status: :completed, rating: 5, finished_on: Date.new(2026, 1, 2))
      get export_path(format: :csv), headers: ua
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/csv")
      rows = CSV.parse(response.body.delete_prefix("\uFEFF"), headers: true)
      row = rows.first
      expect(row["Title"]).to eq("'=1+1")
      expect(row.to_h).to include("Authors" => "Ann Author", "ISBN13" => "9780306406157", "MyStatus" => "completed", "MyRating" => "5", "MyFinished" => "2026-01-02", "Owned" => "yes")
    end
  end
end
