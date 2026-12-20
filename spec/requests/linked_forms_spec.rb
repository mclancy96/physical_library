require "rails_helper"

RSpec.describe "Choosing records in forms", type: :request do
  let(:admin) { create(:member, :admin) }
  let(:member) { create(:member) }
  let!(:tolkien) { Author.create!(name: "J.R.R. Tolkien") }
  let!(:lewis) { Author.create!(name: "C.S. Lewis") }
  let!(:fantasy) { Genre.create!(name: "Fantasy") }
  let!(:arda) { Series.create!(name: "Middle-earth") }
  let!(:allen) { Publisher.create!(name: "Allen & Unwin") }
  let!(:hall) { Shelf.create!(name: "Hall") }

  describe "book form" do
    before { sign_in admin }

    it "offers dropdowns of real records, not text boxes" do
      get new_book_path, headers: ua
      body = response.body
      expect(body).not_to include("book[author_names]", "book[genre_names]", "book[series_name]", "book[publisher]\"", "book[shelf_location]")
      expect(body).not_to include("<select")
      authors = dropdown("book_author_ids")
      expect(authors).to have_attributes(name: "book[author_ids][]", multiple: true, creatable: true)
      expect(authors.options).to include(a_hash_including("id" => tolkien.id, "label" => "J.R.R. Tolkien"))
      expect(dropdown("book_genre_ids")).to have_attributes(name: "book[genre_ids][]", multiple: true, labels: [ "Fantasy" ])
      expect(dropdown("book_series_id")).to have_attributes(name: "book[series_id]", multiple: false, labels: [ "Middle-earth" ])
      expect(dropdown("book_publisher_id")).to have_attributes(name: "book[publisher_id]", labels: [ "Allen & Unwin" ])
      expect(dropdown("book_shelf_id")).to have_attributes(name: "book[shelf_id]", labels: [ "Hall" ])
    end

    it "builds each dropdown with search, a clear button and a height limit" do
      get new_book_path, headers: ua
      %w[book_author_ids book_genre_ids book_series_id book_publisher_id book_shelf_id].each do |id|
        el = Nokogiri::HTML(response.body).at_css("##{id}[data-pb-dropdown]")
        expect(el["data-pb-dropdown-clearable"]).to eq("true")
        expect(el.at_css("input[data-dropdown-autocomplete]")).to be_present
        expect(el.at_css(".pb_dropdown_container.constrain_height")).to be_present
      end
    end

    it "saves the chosen records, keeping author order" do
      post books_path, params: { book: { title: "The Hobbit", author_ids: [ "", lewis.id, tolkien.id ], genre_ids: [ "", fantasy.id ], series_id: arda.id,
                                         series_position: 1, publisher_id: allen.id, shelf_id: hall.id } }, headers: ua
      book = Book.find_by!(title: "The Hobbit")
      expect(response).to redirect_to(book_path(book))
      expect(book.authors).to eq([ lewis, tolkien ])
      expect(book).to have_attributes(series: arda, publisher: allen, shelf: hall)
      expect(book.genres).to eq([ fantasy ])
    end

    it "edits them, and clearing the dropdowns clears the links" do
      book = create(:book, author_ids: [ tolkien.id ], series: arda, publisher: allen, shelf: hall)
      get edit_book_path(book), headers: ua
      expect(dropdown("book_author_ids").selected).to eq([ tolkien.id.to_s ])
      expect(dropdown("book_series_id").selected).to eq([ arda.id.to_s ])
      expect(dropdown("book_publisher_id").selected).to eq([ allen.id.to_s ])
      expect(dropdown("book_shelf_id").selected).to eq([ hall.id.to_s ])
      patch book_path(book), params: { book: { title: book.title, author_ids: [ "" ], series_id: "", publisher_id: "", shelf_id: "" } }, headers: ua
      expect(book.reload).to have_attributes(series_id: nil, publisher_id: nil, shelf_id: nil)
      expect(book.authors).to be_empty
    end

    it "ignores ids that aren't records" do
      post books_path, params: { book: { title: "Odd", author_ids: [ 999_999, tolkien.id ] } }, headers: ua
      expect(Book.find_by!(title: "Odd").authors).to eq([ tolkien ])
    end
  end

  describe "adding a record from a dropdown" do
    it "makes the exact record and answers with its id" do
      sign_in admin
      post lookups_path, params: { kind: "author", name: "  Ursula  Le Guin " }, as: :json, headers: ua
      expect(response).to have_http_status(:ok)
      author = Author.find_by!(name: "Ursula Le Guin")
      expect(response.parsed_body).to eq("id" => author.id, "name" => "Ursula Le Guin")
      post lookups_path, params: { kind: "author", name: "ursula le guin" }, as: :json, headers: ua
      expect(response.parsed_body["id"]).to eq(author.id)
      expect(Author.where("name LIKE ?", "%Guin").count).to eq(1)
    end

    it "never turns a typed name into a lookalike" do
      sign_in admin
      Author.create!(name: "Steven King")
      post lookups_path, params: { kind: "author", name: "Stephen King" }, as: :json, headers: ua
      expect(response.parsed_body["name"]).to eq("Stephen King")
    end

    it "covers each kind, refuses unknown kinds and blanks, and needs a sign-in" do
      admin
      post lookups_path, params: { kind: "genre", name: "Horror" }, as: :json, headers: ua
      expect(response).to redirect_to(new_session_path)
      sign_in admin
      %w[genre series publisher shelf].each do |kind|
        post lookups_path, params: { kind: kind, name: "New #{kind}" }, as: :json, headers: ua
        expect(response).to have_http_status(:ok)
      end
      expect([ Genre, Series, Publisher, Shelf ].map { |m| m.exists?(name: "New #{m.name.downcase}") }).to all(be(true))
      post lookups_path, params: { kind: "member", name: "x" }, as: :json, headers: ua
      expect(response).to have_http_status(:unprocessable_content)
      post lookups_path, params: { kind: "author", name: " " }, as: :json, headers: ua
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "series form" do
    it "lets an admin add a series with several authors, in order" do
      sign_in admin
      get new_series_path, headers: ua
      expect(dropdown("series_author_ids")).to have_attributes(name: "series[author_ids][]", multiple: true, creatable: true)
      post series_index_path, params: { series: { name: "Inklings", author_ids: [ "", lewis.id, tolkien.id ] } }, headers: ua
      series = Series.find_by!(name: "Inklings")
      expect(response).to redirect_to(series_path(series))
      expect(series.authors).to eq([ lewis, tolkien ])
    end

    it "edits authors on the manage page, and leaves them alone when the field isn't sent" do
      sign_in admin
      arda.update!(author_ids: [ tolkien.id ])
      get edit_series_path(arda), headers: ua
      expect(dropdown("series_author_ids").selected).to eq([ tolkien.id.to_s ])
      patch series_path(arda), params: { series: { name: "Middle-earth" } }, headers: ua
      expect(arda.reload.authors).to eq([ tolkien ])
      patch series_path(arda), params: { series: { name: "Middle-earth", author_ids: [ "", lewis.id ] } }, headers: ua
      expect(arda.reload.authors).to eq([ lewis ])
      patch series_path(arda), params: { series: { name: "Middle-earth", author_ids: [ "" ] } }, headers: ua
      expect(arda.reload.authors).to be_empty
    end

    it "shows a series' authors, and keeps new/create away from ordinary members" do
      arda.update!(author_ids: [ tolkien.id ])
      sign_in member
      get series_path(arda), headers: ua
      expect(response.body).to include("J.R.R. Tolkien")
      expect { post series_index_path, params: { series: { name: "Sneaky" } }, headers: ua }.not_to change(Series, :count)
    end

    it "keeps a series that has no books yet when it is saved" do
      sign_in admin
      empty = Series.create!(name: "Not yet")
      patch series_path(empty), params: { series: { name: "Not yet", author_ids: [ lewis.id ] } }, headers: ua
      expect(response).to redirect_to(series_path(empty))
      expect(empty.reload.authors).to eq([ lewis ])
    end

    it "keeps an author's series when the author is deleted from a series' list" do
      arda.update!(author_ids: [ tolkien.id, lewis.id ])
      tolkien.destroy
      expect(arda.reload.authors).to eq([ lewis ])
    end
  end
end
