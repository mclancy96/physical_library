require "rails_helper"

RSpec.describe SeriesLookup do
  E = Hardcover::Entry

  describe Hardcover, ".best" do
    it "prefers the biggest real series over reading orders and collections" do
      entries = [ E.new("Boys of Tommen: Chronological Order", 1, 21), E.new("Boys of Tommen", 6, 6), E.new("Complete Collection", 1, 40) ]
      expect(Hardcover.best(entries).name).to eq("Boys of Tommen")
    end

    it "falls back to a skipped name when nothing else exists, and returns nil for no series" do
      expect(Hardcover.best([ E.new("Hades x Persephone Reading Order", 1, 7) ])).to be_nil
      expect(Hardcover.best([])).to be_nil
    end
  end

  describe "#call" do
    let(:client) { instance_double(Hardcover) }

    before { Current.acting_member = create(:member, :admin) }
    after { Current.reset }

    def book(title, isbn, **attrs)
      Book.create!(title: title, isbn13: isbn, **attrs)
    end

    it "sets series, stamps every checked book, and never touches series already set" do
      hit = book("Red Rising", "9780345539786")
      miss = book("Obscure", "9781111111111")
      own = book("Mine", "9782222222222", series: Series.named("My Series"), series_position: 2)
      no_isbn = book("No ISBN", nil)
      allow(client).to receive(:series_for).with(%w[9780345539786 9781111111111]).and_return(
        "9780345539786" => [ E.new("Red Rising Saga", 1, 6) ]
      )

      expect(described_class.new(client: client).call).to eq(1)

      expect(hit.reload.series.name).to eq("Red Rising Saga")
      expect(hit.series_position).to eq(1)
      expect(hit.series_checked_at).to be_present
      expect(miss.reload.series).to be_nil
      expect(miss.series_checked_at).to be_present
      expect(own.reload.series.name).to eq("My Series")
      expect(own.series_checked_at).to be_nil
      expect(no_isbn.reload.series_checked_at).to be_nil
    end

    it "does not ask again about books already checked" do
      book("Checked", "9780345539786", series_checked_at: 1.day.ago)
      expect(client).not_to receive(:series_for)
      expect(described_class.new(client: client).call).to eq(0)
    end

    it "leaves books unchecked when the API fails, so they are retried" do
      b = book("Red Rising", "9780345539786")
      allow(client).to receive(:series_for).and_raise(Hardcover::Error, "boom")
      expect { described_class.new(client: client).call }.to raise_error(Hardcover::Error)
      expect(b.reload.series_checked_at).to be_nil
    end

    it "sends at most one batch of ISBNs per request" do
      120.times { |i| book("B#{i}", "97800000#{format('%05d', i)}") }
      sizes = []
      allow(client).to receive(:series_for) { |isbns| sizes << isbns.size; {} }
      described_class.new(client: client).call
      expect(sizes).to eq([ 50, 50, 20 ])
    end
  end
end

RSpec.describe Hardcover do
  it "refuses oversized batches and stays quiet without a token" do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("HARDCOVER_TOKEN").and_return(nil)
    expect(Hardcover.configured?).to be(false)
    expect { Hardcover.new.series_for(Array.new(51) { |i| i.to_s }) }.to raise_error(ArgumentError)
    expect { Hardcover.new.series_for([ "1" ]) }.to raise_error(Hardcover::Error, /not set/)
  end

  it "strips a pasted 'Bearer ' prefix from the token" do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("HARDCOVER_TOKEN").and_return("Bearer abc.def")
    expect(Hardcover.token).to eq("abc.def")
  end
end
