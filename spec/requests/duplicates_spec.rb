require "rails_helper"

RSpec.describe "Merging duplicates", type: :request do
  let(:admin) { create(:member, :admin) }

  describe Merger do
    it "moves an author's books and series to the one you keep, without linking a book twice" do
      keep = Author.create!(name: "J.R.R. Tolkien", biography: nil)
      dupe = Author.create!(name: "JRR Tolkien", biography: "Wrote The Hobbit.", born_on: Date.new(1892, 1, 3))
      shared = create(:book, authors: [ keep, dupe ])
      only = create(:book, authors: [ dupe ])
      series = Series.create!(name: "Middle-earth", author_ids: [ dupe.id ])

      expect(Merger.call(kind: "author", into_id: keep.id, from_ids: [ dupe.id ])).to eq(1)

      expect(Author.exists?(dupe.id)).to be(false)
      expect(shared.reload.authors).to eq([ keep ])
      expect(only.reload.authors).to eq([ keep ])
      expect(series.reload.authors).to eq([ keep ])
      expect(keep.reload.biography).to eq("Wrote The Hobbit.")
      expect(keep.born_on).to eq(Date.new(1892, 1, 3))
    end

    it "merges genres, publishers and shelves" do
      a, b = Genre.create!(name: "Sci-Fi"), Genre.create!(name: "SciFi")
      book = create(:book)
      BookGenre.create!(book:, genre: b)
      Merger.call(kind: "genre", into_id: a.id, from_ids: [ b.id ])
      expect(book.reload.genres).to eq([ a ])

      p1, p2 = Publisher.create!(name: "Penguin"), Publisher.create!(name: "Penguin Books")
      book.update!(publisher: p2)
      Merger.call(kind: "publisher", into_id: p1.id, from_ids: [ p2.id ])
      expect(book.reload.publisher).to eq(p1)

      s1, s2 = Shelf.create!(name: "Den"), Shelf.create!(name: "The Den")
      book.update!(shelf: s2)
      Merger.call(kind: "shelf", into_id: s1.id, from_ids: [ s2.id ])
      expect(book.reload.shelf).to eq(s1)
    end

    it "rolls everything back and says why when it can't" do
      keep = Author.create!(name: "A")
      expect { Merger.call(kind: "author", into_id: keep.id, from_ids: [ keep.id ]) }.to raise_error(Merger::Error, /at least one other/)
      expect { Merger.call(kind: "nonsense", into_id: 1, from_ids: [ 2 ]) }.to raise_error(Merger::Error)
    end
  end

  describe DuplicateFinder do
    it "suggests lookalike names, most-used first, and skips unrelated ones" do
      a1 = Author.create!(name: "J.R.R. Tolkien")
      a2 = Author.create!(name: "Tolkien, John Ronald Reuel")
      Author.create!(name: "Ursula Le Guin")
      create(:book, authors: [ a1 ])
      create(:book, authors: [ a1 ])
      create(:book, authors: [ a2 ])
      Genre.create!(name: "Sci-Fi"); Genre.create!(name: "SciFi"); Genre.create!(name: "Cooking")

      found = DuplicateFinder.call
      expect(found["author"].map { |g| g.records.map(&:name) }).to eq([ [ "J.R.R. Tolkien", "Tolkien, John Ronald Reuel" ] ])
      expect(found["genre"].map { |g| g.records.map(&:name).sort }).to eq([ %w[Sci-Fi SciFi] ])
      expect(found["publisher"]).to be_empty
    end

    it "finds books with the same title and author, whatever the capitals or punctuation" do
      tolkien = Author.create!(name: "J.R.R. Tolkien")
      create(:book, title: "The Hobbit", authors: [ tolkien ])
      create(:book, title: "the hobbit!", authors: [ tolkien ])
      create(:book, title: "The Hobbit", authors: [ Author.create!(name: "Someone Else") ])
      create(:book, title: "The Silmarillion", authors: [ tolkien ])
      expect(DuplicateFinder.new.books.map { |l| l.map(&:title).sort }).to eq([ [ "The Hobbit", "the hobbit!" ] ])
    end
  end

  describe "the page" do
    it "is admin only" do
      sign_in create(:member)
      get admin_duplicates_path, headers: ua
      expect(response).to redirect_to(root_path)
      post admin_duplicates_path, params: { kind: "genre", into_id: 1, from_ids: [ 2 ] }, headers: ua
      expect(response).to redirect_to(root_path)
    end

    it "lists suggestions and merges the chosen group" do
      keep = Genre.create!(name: "Sci-Fi")
      dupe = Genre.create!(name: "SciFi")
      sign_in admin
      get admin_duplicates_path, headers: ua
      expect(response.body).to include("Sci-Fi").and include("SciFi").and include("Merge into the selected")

      post admin_duplicates_path, params: { kind: "genre", into_id: keep.id, from_ids: [ keep.id, dupe.id ] }, headers: ua
      expect(response).to redirect_to(admin_duplicates_path)
      expect(flash[:notice]).to eq("Merged 1 duplicate.")
      expect(Genre.pluck(:name)).to eq([ "Sci-Fi" ])
    end

    it "explains a bad merge instead of failing" do
      sign_in admin
      post admin_duplicates_path, params: { kind: "genre", into_id: "", from_ids: [ 1 ] }, headers: ua
      expect(flash[:alert]).to include("Choose")
    end

    it "offers a merge on an author's edit page" do
      author = Author.create!(name: "Someone")
      sign_in admin
      get edit_author_path(author), headers: ua
      expect(response.body).to include("Same author listed twice?")
    end
  end
end
