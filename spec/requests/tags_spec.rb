require "rails_helper"

RSpec.describe "Personal collections", type: :request do
  let(:me) { create(:member) }
  let(:other) { create(:member) }
  let(:book) { create(:book, title: "Salt Fat Acid Heat") }

  it "lets any member add a book to a collection, made on the spot, whatever the capitals" do
    sign_in me
    post book_taggings_path(book), params: { name: "  Cook   books " }, headers: ua
    expect(response).to redirect_to(book_path(book))
    expect(flash[:notice]).to eq("Added to Cook books.")

    post book_taggings_path(create(:book)), params: { name: "cook BOOKS" }, headers: ua
    expect(me.tags.count).to eq(1)
    expect(me.tags.first.books.count).to eq(2)

    get book_path(book), headers: ua
    expect(response.body).to include("My collections").and include("Cook books")
  end

  it "keeps collections private to the person who made them" do
    mine = Tag.for(me, "Kids")
    Tagging.create!(tag: mine, book:)
    sign_in other
    get book_path(book), headers: ua
    expect(response.body).not_to include("Kids")
    get books_path(tag_id: mine.id), headers: ua
    expect(response.body).not_to include("Salt Fat Acid Heat") # someone else's collection id shows you nothing of theirs
  end

  it "filters the book list by one of your collections" do
    kids = Tag.for(me, "Kids")
    Tagging.create!(tag: kids, book:)
    create(:book, title: "Grown Up Book")
    sign_in me
    get books_path(tag_id: kids.id), headers: ua
    expect(response.body).to include("Salt Fat Acid Heat")
    expect(response.body).not_to include("Grown Up Book")
  end

  it "removes a book from a collection but not someone else's" do
    mine = Tag.for(me, "Kids")
    tagging = Tagging.create!(tag: mine, book:)
    theirs = Tagging.create!(tag: Tag.for(other, "Theirs"), book:)
    sign_in me
    delete book_tagging_path(book, theirs), headers: ua
    expect(response).to have_http_status(:not_found)
    expect(Tagging.exists?(theirs.id)).to be(true)
    delete book_tagging_path(book, tagging), headers: ua
    expect(response).to redirect_to(book_path(book))
    expect(Tagging.exists?(tagging.id)).to be(false)
    expect(Tag.exists?(mine.id)).to be(true)
  end

  it "lists, renames and deletes your collections, leaving the books alone" do
    kids = Tag.for(me, "Kids")
    Tagging.create!(tag: kids, book:)
    Tag.for(other, "Not mine")
    sign_in me

    get tags_path, headers: ua
    expect(response.body).to include("Kids").and include(">1<")
    expect(response.body).not_to include("Not mine")

    patch tag_path(kids), params: { tag: { name: "Little ones" } }, headers: ua
    expect(kids.reload.name).to eq("Little ones")

    delete tag_path(kids), headers: ua
    expect(Tag.exists?(kids.id)).to be(false)
    expect(Book.exists?(book.id)).to be(true)
    expect(Tagging.count).to eq(0)
  end

  it "won't touch somebody else's collection" do
    theirs = Tag.for(other, "Theirs")
    sign_in me
    patch tag_path(theirs), params: { tag: { name: "Mine now" } }, headers: ua
    expect(response).to have_http_status(:not_found)
    expect(theirs.reload.name).to eq("Theirs")
  end

  it "refuses a blank or duplicate name" do
    Tag.for(me, "Kids")
    other_tag = Tag.for(me, "Cooking")
    sign_in me
    post book_taggings_path(book), params: { name: "   " }, headers: ua
    expect(flash[:alert]).to include("Type a name")
    patch tag_path(other_tag), params: { tag: { name: "kids" } }, headers: ua
    expect(flash[:alert]).to include("already been taken")
  end

  it "narrows 'pick something for me' to a collection" do
    tagged = create(:book, title: "In The Pile")
    create(:book, title: "Not In The Pile")
    pile = Tag.for(me, "To read")
    Tagging.create!(tag: pile, book: tagged)
    sign_in me
    get pick_path(tag_id: pile.id), headers: ua
    expect(response.body).to include("In The Pile")
    expect(response.body).not_to include("Not In The Pile")
  end

  it "puts your collections in the offline catalog so they can be searched there" do
    Tagging.create!(tag: Tag.for(me, "Kids"), book:)
    Tagging.create!(tag: Tag.for(other, "Theirs"), book:)
    entry = Offline::Catalog.new(member: me).as_json[:books].find { |b| b[:id] == book.id }
    expect(entry[:tags]).to eq([ "Kids" ])
  end

  it "is deleted along with its member" do
    Tagging.create!(tag: Tag.for(other, "Theirs"), book:)
    expect { other.destroy }.to change(Tag, :count).by(-1).and change(Tagging, :count).by(-1)
  end
end
