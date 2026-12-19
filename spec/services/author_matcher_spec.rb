require "rails_helper"

RSpec.describe AuthorMatcher do
  def match(name, *existing)
    Author.delete_all
    existing.each { |n| Author.create!(name: n) }
    described_class.new.match(name)&.name
  end

  it "matches the same person written differently" do
    expect(match("Tolkien, J.R.R.", "J.R.R. Tolkien")).to eq("J.R.R. Tolkien")
    expect(match("J. R. R. Tolkien", "J.R.R. Tolkien")).to eq("J.R.R. Tolkien")
    expect(match("JRR Tolkien", "J.R.R. Tolkien")).to eq("J.R.R. Tolkien")
    expect(match("J.K. Rowling", "Joanne Kathleen Rowling")).to eq("Joanne Kathleen Rowling")
    expect(match("Emile Zola", "Émile Zola")).to eq("Émile Zola")
    expect(match("Ludwig van Beethoven", "Beethoven, Ludwig van")).to eq("Beethoven, Ludwig van")
    expect(match("Terry Pratchett", "Terry J. Pratchett")).to eq("Terry J. Pratchett")
    expect(match("Martin Luther King Jr.", "Martin Luther King")).to eq("Martin Luther King")
  end

  it "forgives a typo in a long surname or an extra letter in a first name" do
    expect(match("Fyodor Dostoyevski", "Fyodor Dostoyevsky")).to eq("Fyodor Dostoyevsky")
    expect(match("Sarah Gruen", "Sara Gruen")).to eq("Sara Gruen")
  end

  it "does not merge different people" do
    expect(match("Stephen King", "Steven King")).to be_nil
    expect(match("Anne Rice", "Anne Tyler")).to be_nil
    expect(match("John Smith", "Jane Smith")).to be_nil
    expect(match("Ann Lee", "Ann Leo")).to be_nil # short surnames get no typo allowance
  end

  it "matches nothing when more than one author fits" do
    expect(match("J. Smith", "John Smith", "Jane Smith")).to be_nil
    expect(match("J. Smith", "John Smith")).to eq("John Smith")
  end

  it "leaves single names and blanks alone" do
    expect(described_class.new.match("")).to be_nil
    expect(match("Voltaire", "Voltaire")).to eq("Voltaire")
    expect(match("Plato", "Voltaire")).to be_nil
  end

  describe "Author.named" do
    before { Current.fuzzy_author_matches = nil }

    it "reuses a close match, notes it, and otherwise makes a new author" do
      tolkien = Author.create!(name: "J.R.R. Tolkien")
      expect(Author.named("Tolkien, J. R. R.")).to eq(tolkien)
      expect(Current.fuzzy_author_matches).to eq([ "J. R. R. Tolkien -> J.R.R. Tolkien" ])
      expect { Author.named("Ursula K. Le Guin") }.to change(Author, :count).by(1)
      expect(Author.named("ursula k. le guin").name).to eq("Ursula K. Le Guin")
    end

    it "Author.exact never uses a lookalike" do
      Author.create!(name: "Steven King")
      expect { Author.exact("Stephen King") }.to change(Author, :count).by(1)
    end
  end
end
