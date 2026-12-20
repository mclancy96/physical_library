require "rails_helper"

# The record dropdowns outside the book and series forms: filters, merge forms and the lend form.
RSpec.describe "Playbook dropdowns on other pages", type: :request do
  let(:admin) { create(:member, :admin) }
  let!(:other) { create(:member, name: "Zoe Reader") }
  let!(:genre) { Genre.create!(name: "Fantasy") }
  let!(:shelf) { Shelf.create!(name: "Hall") }
  let!(:tolkien) { Author.create!(name: "J.R.R. Tolkien") }
  let!(:lewis) { Author.create!(name: "C.S. Lewis") }
  let!(:arda) { Series.create!(name: "Middle-earth") }
  let!(:narnia) { Series.create!(name: "Narnia") }

  before { sign_in admin }

  it "filters Pick something for me by genre, shelf and collection, keeping what was chosen" do
    tag = Tag.create!(name: "Cozy", member: admin)
    get pick_path, params: { genre_id: genre.id }, headers: ua
    expect(dropdown("genre_id")).to have_attributes(name: "genre_id", placeholder: "Any genre", labels: [ "Fantasy" ], selected: [ genre.id.to_s ])
    expect(dropdown("shelf_id")).to have_attributes(name: "shelf_id", placeholder: "Any shelf", selected: [])
    expect(dropdown("tag_id")).to have_attributes(name: "tag_id", labels: [ tag.name ])
    expect(response.body).not_to include('name="genre_id"><option')
  end

  it "merges an author into another with a searchable dropdown that leaves out the author itself" do
    get edit_author_path(tolkien), headers: ua
    merge = dropdown("into_id")
    expect(merge).to have_attributes(name: "into_id", labels: [ "C.S. Lewis" ])
    expect(merge.option_ids).to eq([ lewis.id.to_s ])
  end

  it "merges a series into another, leaving out the series itself" do
    get edit_series_path(arda), headers: ua
    expect(dropdown("target_id")).to have_attributes(name: "target_id", labels: [ "Narnia" ], placeholder: "Choose a series…")
  end

  it "offers every record of each kind on the merge-any-two form" do
    get admin_duplicates_path, headers: ua
    expect(dropdown("any_from_author").labels).to match_array([ "J.R.R. Tolkien", "C.S. Lewis" ])
    expect(dropdown("any_from_author").name).to eq("from_ids[]")
    expect(dropdown("any_into_author").name).to eq("into_id")
    expect(dropdown("any_into_genre").labels).to eq([ "Fantasy" ])
    expect(dropdown("any_into_shelf").labels).to eq([ "Hall" ])
  end

  it "lends to another member from a dropdown that leaves out the lender" do
    book = create(:book)
    get book_path(book), headers: ua
    expect(dropdown("member_id")).to have_attributes(name: "member_id", labels: [ "Zoe Reader" ])
  end

  it "keeps the native select for short fixed lists" do
    get pick_path, headers: ua
    expect(response.body).to include('<select name="max_pages"')
  end

  it "loads Playbook's styles and script, and never ships the old dropdown library" do
    get new_book_path, headers: ua
    expect(response.body).to match(%r{<link[^>]+href="/assets/playbook-[^"]+\.css"})
    expect(response.body).to match(%r{<script[^>]+src="/assets/playbook-[^"]+\.js"})
    expect(response.body).not_to include("tom-select", "ts-wrapper")
  end

  it "shows Playbook's icons rather than empty boxes (the icon files exist locally)" do
    get new_book_path, headers: ua
    el = Nokogiri::HTML(response.body).at_css("#book_series_id")
    expect(el.at_css("svg[data-dropdown-clear-icon]")).to be_present
    expect(el.at_css("svg[data-dropdown-open-icon]")).to be_present
    expect(el.at_css("svg[data-dropdown-close-icon]")).to be_present
    expect(el.at_css("i.fa-times")).to be_nil
  end
end
