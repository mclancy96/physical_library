require "rails_helper"

RSpec.describe BookPicker do
  let(:me) { create(:member) }
  let(:fantasy) { Genre.create!(name: "Fantasy") }
  let(:cooking) { Genre.create!(name: "Cooking") }
  let(:tolkien) { Author.create!(name: "Tolkien") }

  def book(title, genres: [], authors: [], **attrs)
    create(:book, title:, genres:, authors:, **attrs)
  end

  def read(book, status: :completed, rating: nil)
    me.read_statuses.create!(book:, status:, rating:)
  end

  def pick(skip: [], seed: 1)
    described_class.new(me, candidates: Book.owned.where.not(id: me.read_statuses.select(:book_id)), skip:, random: Random.new(seed)).call
  end

  it "picks at random, saying so, when there is nothing read yet" do
    book("Anything")
    result = pick
    expect(result.book.title).to eq("Anything")
    expect(result.personal).to be(false)
    expect(result.reason).to be_nil
  end

  it "prefers books like the ones you finished and loved" do
    read(book("The Hobbit", genres: [ fantasy ], authors: [ tolkien ]), rating: 5)
    book("Fantasy Novel", genres: [ fantasy ])
    book("Pasta", genres: [ cooking ])
    result = pick
    expect(result.book.title).to eq("Fantasy Novel")
    expect(result.reason).to include("The Hobbit")
    expect(result.personal).to be(true)
  end

  it "puts more by an author you enjoyed first, and says why" do
    read(book("The Hobbit", genres: [ fantasy ], authors: [ tolkien ]), rating: 5)
    book("Other Fantasy", genres: [ fantasy ])
    book("The Silmarillion", genres: [ fantasy ], authors: [ tolkien ])
    result = pick
    expect(result.book.title).to eq("The Silmarillion")
    expect(result.reason).to eq("More by Tolkien — you enjoyed The Hobbit")
  end

  it "steers away from what you rated low or gave up on" do
    read(book("Dry Cookbook", genres: [ cooking ]), rating: 1)
    read(book("Gave Up", genres: [ cooking ]), status: :abandoned)
    read(book("Liked Fantasy", genres: [ fantasy ]), rating: 4)
    book("More Cooking", genres: [ cooking ])
    book("More Fantasy", genres: [ fantasy ])
    expect(pick.book.title).to eq("More Fantasy")
  end

  it "offers the next book in a series you're reading" do
    saga = Series.create!(name: "The Saga")
    read(book("Saga 1", series: saga, series_position: 1), rating: 5)
    book("Saga 3", series: saga, series_position: 3)
    book("Saga 2", series: saga, series_position: 2)
    result = pick
    expect(result.book.title).to eq("Saga 2")
    expect(result.reason).to eq("Next in The Saga")
  end

  it "counts a like like a good rating, and never repeats a skipped book" do
    liked = book("Liked", genres: [ fantasy ])
    read(liked)
    me.likes.create!(book: liked)
    first = book("Fantasy A", genres: [ fantasy ])
    second = book("Fantasy B", genres: [ fantasy ])
    book("Pasta", genres: [ cooking ])
    shown = pick.book
    expect([ first, second ]).to include(shown)
    expect(pick(skip: [ shown.id ]).book).to eq(([ first, second ] - [ shown ]).first)
    expect(pick(skip: [ first.id, second.id ]).book.title).to eq("Pasta")
    expect(pick(skip: Book.pluck(:id))).to be_nil
  end
end
