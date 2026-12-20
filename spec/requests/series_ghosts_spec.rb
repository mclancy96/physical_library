require "rails_helper"

RSpec.describe "Missing books in a series", type: :request do
  let(:admin) { create(:member, :admin) }
  let(:series) { Series.create!(name: "Dune", hardcover_id: 1150, entries_checked_at: Time.current) }
  let!(:have) { create(:book, title: "Dune", series:, series_position: 1) }
  let!(:entry) { series.entries.create!(hardcover_book_id: 20, position: 2, title: "Dune Messiah", author_name: "Frank Herbert", release_year: 1969, cover_url: "https://assets.hardcover.app/m.jpg") }
  let!(:upcoming) { series.entries.create!(hardcover_book_id: 30, position: 3, title: "Dune Future", release_year: Date.current.year + 1) }

  it "shows missing books as dotted cards after the ones you have, with the count" do
    sign_in create(:member)
    get series_path(series), headers: ua
    expect(response.body).to include("book-ghost", "Dune Messiah", "2 missing", "Book 2", "Coming #{Date.current.year + 1}")
    expect(response.body).not_to include("Add to wishlist")
    expect(response.body.index("Dune Messiah")).to be > response.body.index("book-item-title\"><a")
  end

  it "adds a missing book to the wishlist, with its author and series place, and then stops listing it as missing" do
    sign_in admin
    get series_path(series), headers: ua
    expect(response.body).to include("Add to wishlist", "Hide")

    expect { post wishlist_series_entry_path(entry), headers: ua }.to change(Book, :count).by(1)
    book = Book.find_by!(title: "Dune Messiah")
    expect(book).to have_attributes(owned: false, series:, series_position: 2, publication_year: 1969)
    expect(book.authors.map(&:name)).to eq([ "Frank Herbert" ])
    expect(series.missing_entries.map(&:title)).to eq([ "Dune Future" ])

    post wishlist_series_entry_path(entry), headers: ua
    expect(flash[:alert]).to include("already in your library")
    expect(Book.where(title: "Dune Messiah").count).to eq(1)
  end

  it "reuses an existing author rather than making a lookalike" do
    Author.create!(name: "Frank Herbert")
    sign_in admin
    post wishlist_series_entry_path(entry), headers: ua
    expect(Author.where("name LIKE ?", "%Herbert%").count).to eq(1)
  end

  it "hides an entry you don't want" do
    sign_in admin
    post dismiss_series_entry_path(upcoming), headers: ua
    expect(upcoming.reload).to be_dismissed
    expect(series.missing_entries.map(&:title)).to eq([ "Dune Messiah" ])
  end

  after { ActiveJob::Base.queue_adapter = :async }

  it "keeps all of that to admins" do
    sign_in create(:member)
    post wishlist_series_entry_path(entry), headers: ua
    post dismiss_series_entry_path(entry), headers: ua
    expect(Book.where(title: "Dune Messiah")).to be_none
    expect(entry.reload).not_to be_dismissed
  end

  it "asks for a series check only when Hardcover is set up" do
    sign_in admin
    post check_missing_series_path(series), headers: ua
    expect(flash[:alert]).to include("HARDCOVER_TOKEN")
    allow(Hardcover).to receive(:configured?).and_return(true)
    ActiveJob::Base.queue_adapter = :test
    expect { post check_missing_series_path(series), headers: ua }.to have_enqueued_job(SeriesGapsJob).with(series.id)
  end

  it "offers the admin a way to look up missing books, with the counts" do
    Series.create!(name: "Never Checked") # the Dune series above already has its list
    sign_in admin
    get admin_imports_path, headers: ua
    expect(response.body).to include("Missing books in series (Hardcover)", "Find missing books (1)")
  end

  it "draws wishlist books like the missing ones" do
    create(:book, title: "Wished For", series:, series_position: 5, owned: false)
    sign_in admin
    get series_path(series), headers: ua
    expect(Nokogiri::HTML(response.body).css("article.book-ghost").size).to eq(3) # two entries and the wishlist book
  end
end
