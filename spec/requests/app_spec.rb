require "rails_helper"

RSpec.describe "Library app", type: :request do
  let(:admin) { create(:member, :admin, name: "Mike") }
  let(:member) { create(:member, name: "Sam") }

  describe "first run" do
    it "sends everything to setup, and the first account becomes admin" do
      get root_path, headers: ua
      expect(response).to redirect_to(new_setup_path)
      post setup_path, params: { member: { name: "Mike", email: "mike@example.com", password: "password123", password_confirmation: "password123" } }, headers: ua
      expect(response).to redirect_to(root_path)
      expect(Member.sole).to be_admin
    end
  end

  describe "signing in" do
    before { admin }

    it "accepts name or email" do
      post session_path, params: { login: admin.email.upcase, password: "password123" }, headers: ua
      expect(response).to redirect_to(root_url)
    end

    it "requires a session" do
      get books_path, headers: ua
      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "pages" do
    before do
      admin
      book = create(:book, title: "The Hobbit", author_names: "J.R.R. Tolkien", genre_names: "Fantasy", isbn13: "9780618260300", series_name: "Middle-earth", series_position: 1)
      Current.acting_member = admin
      Lending.new(member: member).borrow(book)
      sign_in admin
    end

    it "finds books by series name" do
      get books_path(query: "middle-earth"), headers: ua
      expect(response.body).to include("The Hobbit")
      get books_path(series_id: Book.first.series_id), headers: ua
      expect(response.body).to include("Middle-earth, book 1")
    end

    it "renders every main page" do
      book = Book.first
      [ root_path, books_path, books_path(query: "tolkien", filter: "borrowed", sort: "author"), book_path(book), edit_book_path(book), new_book_path,
        scan_books_path, authors_path, author_path(book.authors.first), genres_path, genre_path(book.genres.first), series_index_path, series_path(book.series), series_index_path(query: "middle"), dewey_codes_path,
        borrowings_path, members_path, member_path(member), new_member_path, edit_member_path(member), account_path,
        admin_settings_path, admin_imports_path, new_admin_import_path ].each do |path|
        get path, headers: ua
        expect(response).to have_http_status(:ok), "#{path} → #{response.status}"
      end
    end

    it "lets a member update reading progress and like a book" do
      book = Book.first
      patch book_read_status_path(book), params: { read_status: { status: "reading", last_page_read: 50 } }, headers: ua
      expect(admin.reading_status_for(book).progress_percent).to eq(25)
      post book_like_path(book, format: :json), headers: ua
      expect(response.parsed_body).to include("liked" => true)
    end

    it "redirects lookups of owned ISBNs to the book" do
      post lookup_books_path, params: { isbn: "0618260307" }, headers: ua
      expect(response).to redirect_to(book_path(Book.first))
    end

    it "keeps non-admins out of admin pages" do
      delete session_path, headers: ua
      sign_in member
      get admin_settings_path, headers: ua
      expect(response).to redirect_to(root_path)
      delete book_path(Book.first), headers: ua
      expect(Book.count).to eq(1)
    end
  end

  describe "offline" do
    let(:book) { create(:book, title: "Dune", isbn13: "9780441172719", page_count: 400) }

    before do
      admin
      book
      sign_in admin
    end

    it "serves the offline view without signing in" do
      delete session_path, headers: ua
      get "/offline", headers: ua
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("offline-app")
    end

    it "serves the catalog with the member's reading status" do
      admin.read_statuses.create!(book: book, status: :reading, last_page_read: 10)
      get offline_catalog_path, headers: ua
      entry = response.parsed_body["books"].sole
      expect(entry).to include("title" => "Dune", "isbn13" => "9780441172719")
      expect(entry["mine"]).to include("status" => "reading", "last_page_read" => 10)
    end

    it "applies queued ISBNs and reading progress" do
      allow(OpenLibraryService).to receive(:by_isbn).and_return(nil)
      allow(OpenLibraryService).to receive(:by_isbn).with("9780316769488").and_return(
        { title: "The Catcher in the Rye", authors: [ "J. D. Salinger" ], genres: [], isbn13: "9780316769488", page_count: 277, publication_year: 1951 }
      )
      ops = [
        { key: "add_isbn:9780316769488", type: "add_isbn", isbn: "9780316769488", at: 1.day.ago.iso8601 },
        { key: "add_isbn:9780441172719", type: "add_isbn", isbn: "9780441172719", at: 1.day.ago.iso8601 },
        { key: "add_isbn:9780306406157", type: "add_isbn", isbn: "9780306406157", at: 1.day.ago.iso8601 },
        { key: "read_status:#{book.id}", type: "read_status", book_id: book.id, status: "reading", last_page_read: 120, rating: nil, at: 1.hour.ago.iso8601 }
      ]
      get offline_token_path, headers: ua
      token = response.parsed_body["token"]
      post offline_sync_path, params: { ops: ops }, as: :json, headers: ua.merge("X-CSRF-Token" => token)
      expect(response).to have_http_status(:ok)
      body = response.parsed_body
      expect(body["done"].size).to eq(4)
      expect(body["results"].map { |r| r["status"] }).to eq(%w[added exists added_without_details saved])
      expect(Book.find_by_isbn("9780316769488").author_names).to eq("J. D. Salinger")
      expect(Book.find_by_isbn("9780306406157")).to be_needs_details
      expect(admin.reading_status_for(book)).to have_attributes(status: "reading", last_page_read: 120)

      # An older offline change doesn't overwrite a newer one.
      post offline_sync_path, params: { ops: [ ops.last.merge(last_page_read: 5, at: 2.days.ago.iso8601) ] }, as: :json, headers: ua.merge("X-CSRF-Token" => token)
      expect(response.parsed_body["results"].first["status"]).to eq("stale")
      expect(admin.reading_status_for(book).last_page_read).to eq(120)
    end
  end
end

RSpec.describe OpenLibraryService do
  it "parses the Books API response" do
    json = { "ISBN:9780618260300" => {
      "title" => "The Hobbit", "authors" => [ { "name" => "J.R.R. Tolkien" } ], "publishers" => [ { "name" => "Houghton Mifflin" } ],
      "publish_date" => "September 1997", "number_of_pages" => 300, "subjects" => [ { "name" => "Fantasy" } ],
      "identifiers" => { "isbn_10" => [ "0618260307" ], "isbn_13" => [ "9780618260300" ], "openlibrary" => [ "OL7353617M" ] },
      "classifications" => { "dewey_decimal_class" => [ "823.912" ] }, "cover" => { "large" => "https://covers.openlibrary.org/b/id/1-L.jpg" }
    } }.to_json
    details = described_class.parse("ISBN:9780618260300", json)
    expect(details).to include(title: "The Hobbit", authors: [ "J.R.R. Tolkien" ], publisher: "Houghton Mifflin", publication_year: 1997,
                               page_count: 300, isbn13: "9780618260300", dewey: "823.912", openlibrary_id: "OL7353617M")
    expect(described_class.parse("ISBN:1", "{}")).to be_nil
  end
end
