require "rails_helper"

RSpec.describe "Needs attention", type: :request do
  let(:member) { create(:member, :admin) }
  let!(:none) { create(:book, title: "No Number Book", author_names: "Some Author") }
  let!(:blank) { create(:book, title: "Blank Number Book", isbn10: "", isbn13: "") }
  let!(:bad) { create(:book, title: "Typo Book", isbn13: "9780306406158") }
  let!(:good) { create(:book, title: "Fine Book", isbn13: "9780306406157") }
  let!(:good10) { create(:book, title: "Fine Ten Book", isbn10: "0140449132") }

  # The HTML of one section's rows, so a book in another section can't make a check pass.
  def section(key) = Nokogiri::HTML(response.body).css("[data-section=#{key}]").to_html

  def sign_in_as(who)
    post session_path, params: { login: who.email, password: "password123" }, headers: ua
  end

  it "requires signing in" do
    member
    get audit_path, headers: ua
    expect(response).to redirect_to(new_session_path)
  end

  it "lists books without an ISBN and with an invalid one, linking to their edit pages" do
    sign_in_as(member)
    get audit_path, headers: ua
    expect(response).to have_http_status(:ok)
    isbn = section("no_isbn") + section("bad_isbn")
    expect(isbn).to include("No Number Book", "Blank Number Book", "Typo Book")
    expect(isbn).not_to include("Fine Book", "Fine Ten Book")
    expect(isbn).to include(edit_book_path(none), edit_book_path(blank), edit_book_path(bad))
    expect(isbn).not_to include(edit_book_path(good))
  end

  it "lists books with no cover, page count, author or Dewey class, and links their edit pages" do
    shelved = create(:book, title: "Has Everything", page_count: 300)
    shelved.update!(authors: [ Author.create!(name: "Someone Real") ], dewey_code: DeweyCode.create!(code: "813", level: 3))
    shelved.cover_image.attach(io: StringIO.new("img"), filename: "c.jpg", content_type: "image/jpeg")
    wish = create(:book, title: "Wished For", owned: false)
    none.update!(page_count: nil)
    sign_in_as(member)
    get audit_path, headers: ua

    expect(section("no_pages")).to include("No Number Book", edit_book_path(none))
    expect(section("no_pages")).not_to include("Fine Book", "Has Everything")
    expect(section("no_cover")).to include("No Number Book", "Fine Book")
    expect(section("no_cover")).not_to include("Has Everything", "Wished For")
    expect(section("no_author")).to include("Fine Book")
    expect(section("no_author")).not_to include("Has Everything")
    expect(section("no_dewey")).to include("No Number Book")
    expect(section("no_dewey")).not_to include("Has Everything")
    expect(wish).to be_persisted
  end

  it "shows the first fifty of a long list and the rest on request" do
    60.times { |i| create(:book, title: "Pageless #{format('%02d', i)}", page_count: nil) }
    sign_in_as(member)
    get audit_path, headers: ua
    expect(Nokogiri::HTML(response.body).css("[data-section=no_pages] .list-group-item").size).to eq(50)
    expect(response.body).to include("Show all 60")
    get audit_path(all: [ "no_pages" ]), headers: ua
    expect(Nokogiri::HTML(response.body).css("[data-section=no_pages] .list-group-item").size).to eq(60)
  end

  it "offers to find a missing cover when the book has an ISBN" do
    sign_in_as(member)
    get audit_path, headers: ua
    expect(section("no_cover")).to include(fetch_cover_book_path(bad))
  end

  it "says so when everything is fine" do
    Book.where(id: [ none.id, blank.id, bad.id ]).destroy_all
    sign_in_as(member)
    get audit_path, headers: ua
    expect(response.body).to include("Every book has an ISBN", "All ISBNs pass")
  end
end

RSpec.describe "Needs attention access", type: :request do
  it "is for admins only" do
    create(:member, :admin)
    sam = create(:member)
    post session_path, params: { login: sam.email, password: "password123" }, headers: ua
    get audit_path, headers: ua
    expect(response).to redirect_to(root_path)
  end
end
