require "rails_helper"

# Members browse, like, read, rate and borrow. Everything that writes books, authors,
# series, or other members belongs to admins.
RSpec.describe "Member permissions", type: :request do
  let(:admin) { create(:member, :admin) }
  let(:member) { create(:member, name: "Sam") }
  let!(:book) do
    Current.acting_member = admin
    create(:book, title: "The Hobbit", author_names: "J.R.R. Tolkien", series_name: "Middle-earth", series_position: 1, isbn13: "9780306406157")
  end
  let(:author) { book.authors.first }

  def sign_in_as(who)
    post session_path, params: { login: who.email, password: "password123" }, headers: ua
  end

  context "as a member" do
    before { sign_in_as(member) }

    it "can still view books, authors and series" do
      [ books_path, book_path(book), authors_path, author_path(author), series_index_path, series_path(book.series), scan_books_path ].each do |path|
        get path, headers: ua
        expect(response).to have_http_status(:ok), "#{path} → #{response.status}"
      end
    end

    it "can like, read-track and borrow a book" do
      post book_like_path(book, format: :json), headers: ua
      expect(response.parsed_body).to include("liked" => true)
      patch book_read_status_path(book), params: { read_status: { status: "reading", last_page_read: 10, rating: 4 } }, headers: ua
      expect(member.reading_status_for(book)).to be_reading
      post book_borrowings_path(book), headers: ua
      expect(book.reload.active_borrowing.member).to eq(member)
    end

    it "can check whether a scanned book is owned, but cannot add one" do
      post lookup_books_path, params: { isbn: "9780306406157" }, headers: ua
      expect(response).to redirect_to(book_path(book))
      expect { post lookup_books_path, params: { isbn: "9780441172719" }, headers: ua }.not_to change(Book, :count)
      expect(response).to redirect_to(scan_books_path)
    end

    it "cannot add, edit, or delete books" do
      get new_book_path, headers: ua
      expect(response).to redirect_to(root_path)
      get edit_book_path(book), headers: ua
      expect(response).to redirect_to(root_path)
      expect { post books_path, params: { book: { title: "Sneaky" } }, headers: ua }.not_to change(Book, :count)
      patch book_path(book), params: { book: { title: "Changed" } }, headers: ua
      expect(book.reload.title).to eq("The Hobbit")
      expect { delete book_path(book), headers: ua }.not_to change(Book, :count)
      post fetch_cover_book_path(book), headers: ua
      post refresh_book_path(book), headers: ua
      expect(response).to redirect_to(root_path)
    end

    it "cannot edit authors" do
      get edit_author_path(author), headers: ua
      expect(response).to redirect_to(root_path)
      patch author_path(author), params: { author: { name: "Nobody" } }, headers: ua
      expect(author.reload.name).not_to eq("Nobody")
    end

    it "cannot create, edit, merge or delete series" do
      series = book.series
      other = Series.create!(name: "Other", created_by: admin, updated_by: admin)
      expect { post series_index_path, params: { series: { name: "New" } }, headers: ua }.not_to change(Series, :count)
      patch series_path(series), params: { series: { name: "Renamed" } }, headers: ua
      expect(series.reload.name).to eq("Middle-earth")
      post merge_series_path(series), params: { into_id: other.id }, headers: ua
      expect(book.reload.series).to eq(series)
      expect { delete series_path(series), headers: ua }.not_to change(Series, :count)
    end

    it "cannot create records from the form dropdowns" do
      expect { post lookups_path, params: { kind: "author", name: "Brand New" }, headers: ua }.not_to change(Author, :count)
      expect(response).to have_http_status(:forbidden)
    end

    it "cannot manage other members, import, change settings, or see the ISBN audit" do
      expect { post members_path, params: { member: { name: "X", email: "x@example.com", password: "password123", password_confirmation: "password123" } }, headers: ua }.not_to change(Member, :count)
      patch member_path(admin), params: { member: { admin: false } }, headers: ua
      expect(admin.reload).to be_admin
      expect { delete member_path(admin), headers: ua }.not_to change(Member, :count)
      [ audit_path, admin_settings_path, admin_imports_path, new_admin_import_path ].each do |path|
        get path, headers: ua
        expect(response).to redirect_to(root_path), path
      end
    end

    it "does not show edit controls" do
      get book_path(book), headers: ua
      expect(response.body).not_to include(edit_book_path(book), "Add book", "Find cover")
      get books_path, headers: ua
      expect(response.body).not_to include("New book")
    end

    it "can still change their own name and password" do
      patch account_path, params: { member: { name: "Samantha" } }, headers: ua
      expect(member.reload.name).to eq("Samantha")
    end

    it "cannot add books through the offline queue, but reading progress still syncs" do
      ops = [ { key: "add_isbn:9780441172719", type: "add_isbn", isbn: "9780441172719", at: 1.hour.ago.iso8601 },
              { key: "read_status:#{book.id}", type: "read_status", book_id: book.id, status: "reading", last_page_read: 5, at: 1.hour.ago.iso8601 } ]
      expect { post "/offline/sync", params: { ops: ops }, headers: ua, as: :json }.not_to change(Book, :count)
      results = response.parsed_body["results"].to_h { |r| [ r["key"], r["status"] ] }
      expect(results).to include("add_isbn:9780441172719" => "forbidden", "read_status:#{book.id}" => "saved")
    end
  end

  context "as an admin" do
    before { sign_in_as(admin) }

    it "can do all of the above" do
      get edit_book_path(book), headers: ua
      expect(response).to have_http_status(:ok)
      get audit_path, headers: ua
      expect(response).to have_http_status(:ok)
      expect { post lookups_path, params: { kind: "author", name: "Brand New" }, headers: ua }.to change(Author, :count).by(1)
      patch book_path(book), params: { book: { title: "The Hobbit, Revised" } }, headers: ua
      expect(book.reload.title).to eq("The Hobbit, Revised")
    end
  end
end
