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

  it "imports a UTF-16 tab-delimited export, skipping the wishlist" do
    result = import("librarything.tsv")
    expect(result).to be_finished
    expect(result.created_count).to eq(2)
    hobbit = Book.find_by!(librarything_id: "101")
    expect(hobbit).to have_attributes(title: "The Hobbit", isbn13: "9780618260300", publisher: "Houghton Mifflin",
                                      publication_year: 1937, page_count: 300, shelf_location: "Living room")
    expect(hobbit.author_names).to eq("J.R.R. Tolkien")
    expect(hobbit.genre_names).to eq("fantasy, classics")
    expect(hobbit.dewey_code.code).to eq("823.912")
    expect(DeweyCode.find_by(code: "823.912").description).to eq("Fiction")
    expect(admin.reading_status_for(hobbit)).to have_attributes(status: "completed", rating: 5, finished_on: Date.new(2023, 2, 20))
    expect(admin.reading_status_for(Book.find_by!(title: "Origin"))).to be_reading
    expect(Book.where(title: "Wish Book")).to be_empty
  end

  it "imports JSON and matches books already in the library" do
    import("librarything.tsv")
    result = import("librarything.json")
    expect(result.created_count).to eq(1)
    expect(result.updated_count).to eq(1)
    expect(Book.where(title: "The Hobbit").count).to eq(1)
    expect(Book.find_by!(title: "Dune").author_names).to eq("Frank Herbert")
  end
end
