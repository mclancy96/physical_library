require "rails_helper"

RSpec.describe "ISBN audit", type: :request do
  let(:member) { create(:member, :admin) }
  let!(:none) { create(:book, title: "No Number Book", author_names: "Some Author") }
  let!(:blank) { create(:book, title: "Blank Number Book", isbn10: "", isbn13: "") }
  let!(:bad) { create(:book, title: "Typo Book", isbn13: "9780306406158") }
  let!(:good) { create(:book, title: "Fine Book", isbn13: "9780306406157") }
  let!(:good10) { create(:book, title: "Fine Ten Book", isbn10: "0140449132") }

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
    body = response.body
    expect(body).to include("No Number Book", "Blank Number Book", "Typo Book")
    expect(body).not_to include("Fine Book", "Fine Ten Book")
    expect(body).to include(edit_book_path(none), edit_book_path(blank), edit_book_path(bad))
    expect(body).not_to include(edit_book_path(good))
  end

  it "says so when everything is fine" do
    Book.where(id: [ none.id, blank.id, bad.id ]).destroy_all
    sign_in_as(member)
    get audit_path, headers: ua
    expect(response.body).to include("Every book has an ISBN", "All ISBNs pass")
  end
end

RSpec.describe "ISBN audit access", type: :request do
  it "is for admins only" do
    create(:member, :admin)
    sam = create(:member)
    post session_path, params: { login: sam.email, password: "password123" }, headers: ua
    get audit_path, headers: ua
    expect(response).to redirect_to(root_path)
  end
end
