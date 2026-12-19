require "rails_helper"

RSpec.describe "Refreshing covers and series", type: :request do
  let(:admin) { create(:member, :admin) }
  let(:member) { create(:member) }
  let!(:book) { create(:book, title: "Red Rising", isbn13: "9780345539786") }

  around do |example|
    adapter = ActiveJob::Base.queue_adapter
    ActiveJob::Base.queue_adapter = :test
    example.run
  ensure
    ActiveJob::Base.queue_adapter = adapter
  end

  describe "admin buttons" do
    before { sign_in admin }

    it "queues a series re-check, only when a token is set" do
      allow(Hardcover).to receive(:configured?).and_return(true)
      expect { post admin_series_lookup_path(recheck: 1), headers: ua }.to have_enqueued_job(SeriesLookupJob).with(nil, recheck: true)
      allow(Hardcover).to receive(:configured?).and_return(false)
      expect { post admin_series_lookup_path, headers: ua }.not_to have_enqueued_job(SeriesLookupJob)
    end

    it "queues a cover refresh, replacing covers only when asked" do
      expect { post admin_cover_refresh_path, headers: ua }.to have_enqueued_job(CoverRefreshJob).with(replace: false)
      expect { post admin_cover_refresh_path(replace: 1), headers: ua }.to have_enqueued_job(CoverRefreshJob).with(replace: true)
    end

    it "shows the buttons with counts" do
      get admin_imports_path, headers: ua
      expect(response.body).to include("Fetch missing covers (1)", "Re-check books without a series or number (1)", "Replace all covers")
    end

    it "refreshes one book's cover and series, overwriting the series" do
      book.update!(series_name: "Wrong")
      allow(Hardcover).to receive(:configured?).and_return(true)
      fetcher = instance_double(CoverFetcher, call: true)
      allow(CoverFetcher).to receive(:new).with(book).and_return(fetcher)
      lookup = instance_double(SeriesLookup)
      allow(SeriesLookup).to receive(:new).with(overwrite: true).and_return(lookup)
      allow(lookup).to receive(:call) { book.update!(series: Series.named("Red Rising Saga"), series_position: 1) }

      post refresh_book_path(book), headers: ua
      expect(response).to redirect_to(book_path(book))
      expect(flash[:notice]).to include("cover updated", "series: Red Rising Saga, book 1")
      expect(fetcher).to have_received(:call).with(force: true)
    end

    it "reports a Hardcover failure without losing the cover result" do
      allow(Hardcover).to receive(:configured?).and_return(true)
      allow(CoverFetcher).to receive(:new).and_return(instance_double(CoverFetcher, call: false))
      allow(SeriesLookup).to receive(:new).and_return(instance_double(SeriesLookup).tap { |l| allow(l).to receive(:call).and_raise(Hardcover::Error, "token rejected") })
      post refresh_book_path(book), headers: ua
      expect(flash[:notice]).to include("no cover found", "series lookup failed (token rejected)")
    end
  end

  it "keeps all of it away from ordinary members" do
    sign_in member
    expect { post admin_series_lookup_path, headers: ua; post admin_cover_refresh_path, headers: ua; post refresh_book_path(book), headers: ua }
      .not_to have_enqueued_job
    expect(CoverFetcher).not_to receive(:new)
  end

  describe CoverRefreshJob do
    it "fetches covers only for books that lack one, unless replacing" do
      Current.acting_member = admin
      with_cover = create(:book, title: "Has cover", isbn13: "9780618260300")
      with_cover.cover_image.attach(io: StringIO.new("x" * 2000), filename: "c.jpg", content_type: "image/jpeg")
      fetched = []
      allow(CoverFetcher).to receive(:new) { |b| instance_double(CoverFetcher).tap { |f| allow(f).to receive(:call) { |force: false, **| fetched << [ b.id, force ] } } }

      described_class.perform_now(pause: 0)
      expect(fetched).to eq([ [ book.id, false ] ])

      fetched.clear
      described_class.perform_now(replace: true, pause: 0)
      expect(fetched.map(&:first)).to contain_exactly(book.id, with_cover.id)
      expect(fetched.map(&:last).uniq).to eq([ true ])
    end
  end
end
