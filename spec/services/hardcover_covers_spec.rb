require "rails_helper"

RSpec.describe "Hardcover cover fallback" do
  let(:image) { "\xFF\xD8\xFF#{'x' * 2000}".b }
  let(:hc_url) { "https://assets.hardcover.app/edition/1/cover.jpeg" }

  before { Current.acting_member = create(:member, :admin) }

  def book(isbn = "9780345539786") = create(:book, isbn13: isbn)

  def stub_downloads(&blk)
    allow_any_instance_of(CoverFetcher).to receive(:download) { |_, url| blk.call(url) }
  end

  describe Hardcover do
    it "reads cover URLs, preferring the edition's picture, and accepts only Hardcover's own host" do
      client = Hardcover.new
      allow(client).to receive(:post).and_return("editions" => [
        { "isbn_13" => "1", "image" => { "url" => "https://assets.hardcover.app/e.jpg" }, "book" => { "image" => { "url" => "https://assets.hardcover.app/b.jpg" } } },
        { "isbn_13" => "2", "image" => nil, "book" => { "image" => { "url" => "https://assets.hardcover.app/b2.jpg" } } },
        { "isbn_13" => "3", "image" => { "url" => "https://evil.example.com/x.jpg" }, "book" => nil },
        { "isbn_13" => "4", "image" => { "url" => "http://assets.hardcover.app/plain.jpg" }, "book" => nil },
        { "isbn_13" => "5", "image" => nil, "book" => { "image" => nil } }
      ])
      expect(client.cover_urls(%w[1 2 3 4 5])).to eq("1" => "https://assets.hardcover.app/e.jpg", "2" => "https://assets.hardcover.app/b2.jpg")
    end

    it "refuses oversized batches and looks lookalike hosts up as foreign" do
      expect { Hardcover.new.cover_urls(Array.new(51) { |i| i.to_s }) }.to raise_error(ArgumentError)
      expect(Hardcover.cover_url?("https://nothardcover.app/x.jpg")).to be(false)
      expect(Hardcover.cover_url?("https://assets.hardcover.app.evil.com/x.jpg")).to be(false)
      expect(Hardcover.cover_url?("not a url")).to be(false)
    end
  end

  describe CoverFetcher do
    before { allow(Hardcover).to receive(:configured?).and_return(true) }

    it "uses Open Library when it has a cover, and never asks Hardcover" do
      stub_downloads { |url| url.include?("openlibrary") ? [ image, "image/jpeg" ] : nil }
      expect(Hardcover).not_to receive(:new)
      expect(described_class.new(book).call).to be(true)
    end

    it "asks Hardcover only when Open Library has nothing, and attaches that cover" do
      b = book
      client = instance_double(Hardcover, cover_urls: { b.isbn13 => hc_url })
      allow(Hardcover).to receive(:new).and_return(client)
      stub_downloads { |url| url == hc_url ? [ image, "image/jpeg" ] : nil }
      expect(described_class.new(b).call).to be(true)
      expect(b.cover_image).to be_attached
      expect(client).to have_received(:cover_urls).with([ b.isbn13 ])
    end

    it "does not ask Hardcover without a token" do
      stub_downloads { nil }
      allow(Hardcover).to receive(:configured?).and_return(false)
      expect(Hardcover).not_to receive(:new)
      expect(described_class.new(book).call).to be(false)
    end

    it "does not ask Hardcover when the caller turns the fallback off" do
      stub_downloads { nil }
      expect(Hardcover).not_to receive(:new)
      expect(described_class.new(book).call(fallback: false)).to be(false)
    end

    it "treats a Hardcover error as no cover found" do
      stub_downloads { nil }
      client = instance_double(Hardcover)
      allow(client).to receive(:cover_urls).and_raise(Hardcover::Error, "boom")
      allow(Hardcover).to receive(:new).and_return(client)
      expect(described_class.new(book).call).to be(false)
    end

    it "does not touch a cover you have unless forced" do
      b = book
      b.cover_image.attach(io: StringIO.new(image), filename: "mine.jpg", content_type: "image/jpeg")
      expect(Hardcover).not_to receive(:new)
      expect(described_class.new(b).call).to be(true)
    end

    it "keeps your cover when a forced refresh can't download anything" do
      b = book
      b.cover_image.attach(io: StringIO.new(image), filename: "mine.jpg", content_type: "image/jpeg")
      stub_downloads { nil }
      allow(Hardcover).to receive(:new).and_return(instance_double(Hardcover, cover_urls: { b.isbn13 => hc_url }))
      described_class.new(b).call(force: true)
      expect(b.reload.cover_image).to be_attached
      expect(b.cover_image.filename.to_s).to eq("mine.jpg")
    end

    it "downloads only from https, and ignores a non-Hardcover URL handed to the bulk path" do
      expect(described_class.new(book).from_hardcover("https://evil.example.com/x.jpg")).to be(false)
    end
  end

  describe CoverRefreshJob do
    before { allow(Hardcover).to receive(:configured?).and_return(true) }

    it "asks Hardcover in batches, only for books Open Library left without a cover" do
      have_ol = book("9780000000001")
      need_hc = Array.new(60) { |i| create(:book, isbn13: Isbn.clean("978000000#{format('%04d', i + 100)}0")) } rescue nil
      books = Book.where.not(id: have_ol.id)
      stub_downloads { |url| url.include?("openlibrary") && url.include?(have_ol.isbn13) ? [ image, "image/jpeg" ] : (url.start_with?("https://assets.hardcover.app") ? [ image, "image/jpeg" ] : nil) }
      sizes = []
      client = instance_double(Hardcover)
      allow(client).to receive(:cover_urls) { |isbns| sizes << isbns.size; isbns.to_h { |i| [ i, "https://assets.hardcover.app/#{i}.jpg" ] } }

      described_class.perform_now(pause: 0, hardcover: client)

      expect(have_ol.reload.cover_image).to be_attached
      expect(sizes).to eq([ 50, books.count - 50 ].reject(&:zero?))
      expect(books.reload.all? { |b| b.cover_image.attached? }).to be(true)
    end

    it "does not use Hardcover to replace covers when replacing, only to fill gaps" do
      has = book("9780000000002")
      has.cover_image.attach(io: StringIO.new(image), filename: "mine.jpg", content_type: "image/jpeg")
      client = instance_double(Hardcover)
      expect(client).not_to receive(:cover_urls)
      stub_downloads { nil }
      described_class.perform_now(replace: true, pause: 0, hardcover: client)
      expect(has.reload.cover_image.filename.to_s).to eq("mine.jpg")
    end

    it "stops quietly if Hardcover errors partway" do
      b = book("9780000000003")
      stub_downloads { nil }
      client = instance_double(Hardcover)
      allow(client).to receive(:cover_urls).and_raise(Hardcover::Error, "daily limit")
      expect { described_class.perform_now(pause: 0, hardcover: client) }.not_to raise_error
      expect(b.reload.cover_image).not_to be_attached
    end
  end

  describe CoverFetchJob do
    it "does not ask Hardcover unless told to (an import must not send a request per book)" do
      b = book
      fetcher = instance_double(CoverFetcher, call: true)
      allow(CoverFetcher).to receive(:new).and_return(fetcher)
      described_class.perform_now(b.id)
      expect(fetcher).to have_received(:call).with(fallback: false)
      described_class.perform_now(b.id, fallback: true)
      expect(fetcher).to have_received(:call).with(fallback: true)
    end
  end
end
