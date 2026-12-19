require "rails_helper"

RSpec.describe "Records linked by id" do
  before { Current.acting_member = create(:member, :admin) }

  it "keeps authors in the order they were chosen" do
    a, b, c = %w[Aaron Bea Cy].map { |n| Author.create!(name: n) }
    book = create(:book, author_ids: [ c.id, a.id, b.id ])
    expect(book.reload.authors).to eq([ c, a, b ])
    book.update!(author_ids: [ "", b.id.to_s, c.id.to_s ])
    expect(book.reload.authors).to eq([ b, c ])
  end

  it "gives a new series the authors of its first book, once" do
    tolkien = Author.create!(name: "Tolkien")
    other = Author.create!(name: "Someone Else")
    series = Series.create!(name: "Middle-earth")
    create(:book, author_ids: [ tolkien.id ], series: series)
    expect(series.reload.authors).to eq([ tolkien ])
    create(:book, author_ids: [ other.id ], series: series)
    expect(series.reload.authors).to eq([ tolkien ])
  end

  it "finds names regardless of case, including accented capitals that SQLite's LOWER ignores" do
    publisher = Publisher.create!(name: "Öteki Adam")
    expect(Publisher.named("öteki adam")).to eq(publisher)
    expect { Publisher.named("ÖTEKI ADAM") }.not_to change(Publisher, :count)
    genre = Genre.create!(name: "Édition")
    expect(Genre.named("édition")).to eq(genre)
  end

  it "resolves publisher and shelf names to shared records for importers" do
    a = create(:book, publisher_name: "Penguin", shelf_name: "Hall")
    b = create(:book, publisher_name: "penguin", shelf_name: "hall")
    expect(b.publisher).to eq(a.publisher)
    expect(b.shelf).to eq(a.shelf)
    expect(a.attributes.keys).not_to include("publisher", "shelf_location", "author", "series")
  end

  it "deleting a publisher or shelf keeps its books" do
    book = create(:book, publisher_name: "Penguin", shelf_name: "Hall")
    book.publisher.destroy
    book.shelf.destroy
    expect(book.reload).to have_attributes(publisher_id: nil, shelf_id: nil)
  end
end
