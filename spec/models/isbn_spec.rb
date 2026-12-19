require "rails_helper"

RSpec.describe Isbn do
  it "converts between ISBN-10 and ISBN-13" do
    expect(Isbn.to13("0-618-26030-7")).to eq("9780618260300")
    expect(Isbn.to10("9780618260300")).to eq("0618260307")
    expect(Isbn.to10("9798888888888")).to be_nil
  end

  it "validates check digits" do
    expect(Isbn.valid?("0306406152")).to be true
    expect(Isbn.valid?("0306406153")).to be false
    expect(Isbn.valid?("080442957X")).to be true
  end
end

RSpec.describe Book do
  it "fills in the other ISBN form and finds by either" do
    book = create(:book, isbn10: "0618260307")
    expect(book.isbn13).to eq("9780618260300")
    expect(Book.find_by_isbn("978-0-618-26030-0")).to eq(book)
    expect(Book.find_by_isbn("0618260307")).to eq(book)
  end

  it "searches titles, authors and ISBNs" do
    book = create(:book, title: "The Hobbit", author_names: "J.R.R. Tolkien")
    create(:book, title: "Other")
    expect(Book.search("tolkien")).to eq([ book ])
    expect(Book.search("hobb")).to eq([ book ])
  end

  it "parses author lists" do
    book = create(:book, author_names: "Terry Pratchett, Neil Gaiman")
    expect(book.authors.map(&:name)).to eq([ "Terry Pratchett", "Neil Gaiman" ])
    expect(Author.display_name("Pratchett, Terry")).to eq("Terry Pratchett")
  end
end

RSpec.describe DeweyCode do
  before do
    DeweyCode.create!(code: "800", level: 1, description: "Literature")
    DeweyCode.create!(code: "810", level: 2, description: "American literature in English")
    DeweyCode.create!(code: "813", level: 3)
    DeweyCode.create!(code: "813.5", level: 4, description: "20th Century")
    DeweyCode.create!(code: "813.54", level: 5, description: "1945-1999")
  end

  it "finds the most specific match and its ancestors" do
    code = DeweyCode.best_match("813.549")
    expect(code.code).to eq("813.54")
    expect(code.ancestors.map(&:code)).to eq(%w[800 810 813 813.5])
    expect(DeweyCode.find_by(code: "800").children.map(&:code)).to eq(%w[810])
    expect(DeweyCode.best_match("819").code).to eq("810")
  end
end
