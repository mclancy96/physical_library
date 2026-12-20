require "rails_helper"

RSpec.describe "Series gaps" do
  def listing(position, title, id: position * 10, author: "Frank Herbert", year: 1965, cover: nil)
    Hardcover::Listing.new(hardcover_id: id, position:, title:, author:, year:, cover_url: cover)
  end

  describe Hardcover, ".main_books" do
    def entry(position, title, users: 1, id: nil, image: "https://assets.hardcover.app/x.jpg")
      { "position" => position, "book" => { "id" => id || (position.to_f * 100).to_i + users, "title" => title, "release_year" => 2000, "users_count" => users,
                                           "image" => { "url" => image }, "contributions" => [ { "author" => { "name" => "An Author" } } ] } }
    end

    it "keeps one book per whole number, the one most readers have, and drops novellas, box sets and extras" do
      series = { "primary_books_count" => 3, "book_series" => [
        entry(0.5, "A Prequel Novella"), entry(1, "Book One (rare printing)", users: 5), entry(1, "Book One", users: 500),
        entry(2, "Book Two", users: 300), entry(2, "Books 1-3 Box Set", users: 9000), entry(3, "Book Three", users: 200),
        entry(4, "Book Four (a late extra)", users: 50), entry(9, "A Far Off Thing", users: 50)
      ] }

      books = described_class.main_books(series)
      expect(books.map { |b| [ b.position, b.title ] }).to eq([ [ 1, "Book One" ], [ 2, "Book Two" ], [ 3, "Book Three" ], [ 4, "Book Four (a late extra)" ] ])
      expect(books.first.author).to eq("An Author")
    end

    it "only trusts cover images served by Hardcover" do
      series = { "primary_books_count" => 1, "book_series" => [ entry(1, "Book One", image: "https://evil.example.com/x.jpg") ] }
      expect(described_class.main_books(series).first.cover_url).to be_nil
    end
  end

  describe SeriesGaps do
    let(:client) { instance_double(Hardcover) }
    let(:dune) { Series.create!(name: "Dune") }
    before do
      Current.acting_member = create(:member, :admin)
      Book.create!(title: "Dune", isbn13: "9780441172719", series: dune, series_position: 1)
    end
    after { Current.reset }

    it "links a series to Hardcover by name, then stores its books, once" do
      allow(client).to receive(:series_for).with([ "9780441172719" ]).and_return(
        "9780441172719" => [ Hardcover::Entry.new("Dune Universe (Publication Order)", 1, 23, 168_882), Hardcover::Entry.new("Dune", 1, 6, 1150) ]
      )
      allow(client).to receive(:series_books).with(1150).and_return([ listing(1, "Dune"), listing(2, "Dune Messiah") ])

      expect(described_class.new(client:).call).to eq(1)
      expect(dune.reload.hardcover_id).to eq(1150)
      expect(dune.entries.map(&:title)).to eq([ "Dune", "Dune Messiah" ])
      expect(dune.entries_checked_at).to be_within(1.minute).of(Time.current)

      expect(described_class.new(client:).call).to eq(0) # already checked; nothing more is asked
      expect(client).to have_received(:series_books).once
    end

    it "leaves a series alone when Hardcover's name for it doesn't match" do
      allow(client).to receive(:series_for).and_return("9780441172719" => [ Hardcover::Entry.new("Something Else", 1, 3, 5) ])
      expect(described_class.new(client:).call).to eq(0)
      expect(dune.reload.hardcover_id).to be_nil
    end

    it "refreshes one series on request, keeping what you hid and dropping what Hardcover no longer lists" do
      dune.update_columns(hardcover_id: 1150, entries_checked_at: 1.day.ago)
      kept = dune.entries.create!(hardcover_book_id: 20, position: 2, title: "Dune Messiah", dismissed: true)
      gone = dune.entries.create!(hardcover_book_id: 99, position: 9, title: "Removed Upstream")
      allow(client).to receive(:series_books).with(1150).and_return([ listing(2, "Dune Messiah (new title)", id: 20), listing(3, "Children of Dune", id: 30) ])

      expect(described_class.new(client:).call(only: dune)).to eq(1)
      expect(kept.reload).to have_attributes(title: "Dune Messiah (new title)", dismissed: true)
      expect(SeriesEntry.exists?(gone.id)).to be(false)
      expect(dune.entries.pluck(:title)).to contain_exactly("Dune Messiah (new title)", "Children of Dune")
    end

    it "stops and keeps what it had when Hardcover fails part way" do
      other = Series.create!(name: "Other", hardcover_id: 7)
      dune.update_columns(hardcover_id: 1150)
      allow(client).to receive(:series_books).with(1150).and_return([ listing(1, "Dune") ])
      allow(client).to receive(:series_books).with(7).and_raise(Hardcover::RateLimited, "slow down")
      expect { described_class.new(client:).call }.to raise_error(Hardcover::RateLimited)
      expect(dune.reload.entries_checked_at).to be_present
      expect(other.reload.entries_checked_at).to be_nil
    end
  end

  describe Series, "#missing_entries" do
    let(:series) { Series.create!(name: "Dune") }

    before do
      series.entries.create!(hardcover_book_id: 1, position: 1, title: "Dune")
      series.entries.create!(hardcover_book_id: 2, position: 2, title: "Dune Messiah")
      series.entries.create!(hardcover_book_id: 3, position: 3, title: "Children of Dune")
      series.entries.create!(hardcover_book_id: 4, position: 4, title: "God Emperor of Dune", dismissed: true)
    end

    it "lists the entries no book matches, by number or by title, ignoring hidden ones" do
      create(:book, title: "Dune", series:, series_position: 1)
      create(:book, title: "Children of Dune: Deluxe Edition", series:) # no number: matched by title
      expect(series.missing_entries.map(&:title)).to eq([ "Dune Messiah" ])
    end

    it "counts a wishlist book as having it" do
      create(:book, title: "Dune Messiah", series:, series_position: 2, owned: false)
      expect(series.missing_entries.map(&:title)).to eq([ "Dune", "Children of Dune" ])
    end
  end
end
