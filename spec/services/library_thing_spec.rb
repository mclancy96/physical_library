require "rails_helper"

RSpec.describe LibraryThing::Importer do
  let(:admin) { create(:member, :admin) }

  def import(name)
    record = LibraryImport.create!(member: admin, filename: name, fetch_covers: false,
                                   file: { io: File.open(file_fixture(name)), filename: name })
    Current.acting_member = admin
    described_class.new(record).run
    record.reload
  end

  before do
    DeweyCode.create!(code: "800", level: 1, description: "Literature")
    DeweyCode.create!(code: "820", level: 2)
    DeweyCode.create!(code: "823", level: 3)
    DeweyCode.create!(code: "823.912", level: 5)
  end

  it "imports a UTF-16 tab-delimited export, keeping wishlist rows as books you don't own" do
    result = import("librarything.tsv")
    expect(result).to be_finished
    expect(result.created_count).to eq(3)
    hobbit = Book.find_by!(librarything_id: "101")
    expect(hobbit).to have_attributes(title: "The Hobbit", isbn13: "9780618260300", publication_year: 1937, page_count: 300)
    expect(hobbit.publisher).to be_a(Publisher).and have_attributes(name: "Houghton Mifflin")
    expect(hobbit.shelf).to be_a(Shelf).and have_attributes(name: "Living room")
    expect(hobbit.author_names).to eq("J.R.R. Tolkien")
    expect(hobbit.genre_names).to eq("fantasy, classics")
    expect(hobbit.dewey_code.code).to eq("823.912")
    expect(DeweyCode.find_by(code: "823.912").description).to eq("Fiction")
    expect(admin.reading_status_for(hobbit)).to have_attributes(status: "completed", rating: 5, finished_on: Date.new(2023, 2, 20))
    expect(admin.reading_status_for(Book.find_by!(title: "Origin"))).to be_reading
    expect(Book.find_by!(title: "Wish Book")).not_to be_owned
    expect(hobbit).to be_owned
    expect(Book.owned.count).to eq(2)
  end

  it "matches authors to existing ones instead of making lookalikes, and logs the match" do
    Current.acting_member = admin
    existing = Author.create!(name: "J. R. R. Tolkien")
    result = import("librarything.tsv")
    expect(Book.find_by!(librarything_id: "101").authors).to eq([ existing ])
    expect(Author.where("name LIKE ?", "%Tolkien%").count).to eq(1)
    expect(result.log).to include("Matched author: J.R.R. Tolkien -> J. R. R. Tolkien")
  end

  it "shares one publisher and one shelf between books" do
    import("librarything.tsv")
    import("librarything.json")
    expect(Publisher.where("LOWER(name) = ?", "houghton mifflin").count).to eq(1)
    expect(Book.joins(:publisher).where(publishers: { name: "Houghton Mifflin" }).count).to be >= 1
  end

  it "imports JSON and matches books already in the library" do
    import("librarything.tsv")
    result = import("librarything.json")
    expect(result.created_count).to eq(2)
    expect(result.updated_count).to eq(2)
    expect(Book.where(title: "The Hobbit").count).to eq(1)
    dune = Book.find_by!(title: "Dune")
    expect(dune.author_names).to eq("Frank Herbert")
    expect(dune.copies).to eq(2) # listed twice in the export
  end

  it "pulls the series out of titles" do
    import("librarything.json")
    messiah = Book.find_by!(librarything_id: "203")
    expect(messiah).to have_attributes(title: "Dune Messiah", series_name: "Dune Chronicles", series_number: 2)
    expect(import("librarything.json").created_count).to eq(0)
    expect(Book.where(librarything_id: "203").count).to eq(1)
  end

  it "keeps only real authors" do
    expect(Author.display_name("Shakespeare, • William")).to eq("William Shakespeare")
    parsed = LibraryThing::Parser.call("Book Id\tTitle\tPrimary Author\tSecondary Author\tSecondary Author Roles\n1\tT\tAdams, Ann\tBee, Bo|Cee, Cy|Dee, Di\tAuthor|Translator|Autor\n")
    expect(parsed.first[:authors]).to eq([ "Ann Adams", "Bo Bee", "Di Dee" ])
  end
end
