require "rails_helper"

RSpec.describe "Modern layout", type: :request do
  let(:member) { create(:member) }
  before { sign_in member }

  def titles = Nokogiri::HTML(response.body).css(".book-item-title").map(&:text)

  it "lists books with filter chips and a layout switch" do
    create(:book, title: "Alpha")
    get books_path, headers: ua
    doc = Nokogiri::HTML(response.body)
    expect(doc.css(".chips .chip").map(&:text)).to include("All", "Reading", "Read", "Unread", "Liked", "Lent out", "No cover")
    expect(doc.css("[data-books-view-mode-param]").size).to eq(2)
    expect(titles).to eq([ "Alpha" ])
  end

  it "filters to books with no cover" do
    with_cover = create(:book, title: "Has cover")
    with_cover.cover_image.attach(io: StringIO.new(File.binread(Rails.root.join("spec/fixtures/files/cover.png"))), filename: "c.png", content_type: "image/png") if File.exist?(Rails.root.join("spec/fixtures/files/cover.png"))
    create(:book, title: "Bare")
    get books_path(filter: "no_cover"), headers: ua
    expect(titles).to include("Bare")
  end

  it "sends links and forms in the list out of the results frame, so a book opens as a full page" do
    book = create(:book, title: "Linked")
    get books_path, headers: ua
    item = Nokogiri::HTML(response.body).at_css("turbo-frame#books-results .book-item")
    expect(item.css("a[href='#{book_path(book)}']")).not_to be_empty
    expect(item.css("a, form").map { |el| el["data-turbo-frame"] }).to all(eq("_top"))
  end

  it "loads the next page inside a Turbo frame for 'load more'" do
    create_list(:book, BooksController::PER_PAGE + 3)
    get books_path, headers: ua
    frame = Nokogiri::HTML(response.body).at_css("turbo-frame.books-more")
    expect(frame["id"]).to eq("books-page-2")
    expect(frame["src"]).to include("page=2")

    get frame["src"], headers: ua.merge("Turbo-Frame" => "books-page-2")
    doc = Nokogiri::HTML(response.body)
    expect(doc.at_css("turbo-frame#books-page-2")).to be_present
    expect(doc.css(".book-item").size).to eq(3)
    expect(doc.at_css("nav.ui-topbar")).to be_nil
    expect(doc.at_css("turbo-frame.books-more")).to be_nil
  end

  it "draws a cover from the title when there is no art" do
    create(:book, title: "Plain Book")
    get books_path, headers: ua
    cover = Nokogiri::HTML(response.body).at_css(".book-cover-generated")
    expect(cover.text).to include("Plain Book")
    expect(cover["style"]).to match(/--cover-hue: \d+/)
  end

  it "shows a book's place in its series with previous and next" do
    series = Series.create!(name: "Saga")
    one, two, three = [ 1, 2, 3 ].map { |n| create(:book, title: "Saga #{n}", series: series, series_position: n) }
    get book_path(two), headers: ua
    doc = Nokogiri::HTML(response.body)
    expect(doc.at_css(".book-head-info").text).to include("Book 2 of 3")
    expect(doc.css(".series-nav a").map { |a| a["href"] }).to eq([ book_path(one), book_path(three) ])
    get book_path(one), headers: ua
    links = Nokogiri::HTML(response.body).css(".series-nav a").map(&:text).join
    expect(links).to include("Next")
    expect(links).not_to include("Previous")
  end

  it "has the theme switch on the account page and applies the saved theme before paint" do
    get account_path, headers: ua
    expect(response.body).to include('data-controller="theme"')
    expect(response.body).to include("library.theme", "data-bs-theme")
  end

  it "puts the admin actions in a menu on the book page" do
    admin = create(:member, admin: true)
    sign_in admin
    get book_path(create(:book)), headers: ua
    menu = Nokogiri::HTML(response.body).at_css("button[aria-label='Book actions']").parent.at_css(".ui-menu-panel")
    expect(menu.text).to include("Edit book", "Delete book")
    sign_in member
    get book_path(Book.last), headers: ua
    expect(response.body).not_to include("Delete book")
  end
end
