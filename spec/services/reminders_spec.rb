require "rails_helper"

RSpec.describe "Due-date reminders" do
  let(:member) { create(:member, reminder_time: "09:00") }
  let(:friend) { create(:member) }
  let(:today) { Date.new(2026, 6, 10) }

  def lend(book, to: member, due:) = Borrowing.create!(book: book, member: to, borrowed_on: due - 14, due_on: due)
  def subscribe(m = member, n = 1) = PushSubscription.create!(member: m, endpoint: "https://web.push.apple.com/#{m.id}-#{n}", p256dh: "k", auth: "a")
  def at(time) = Time.zone.parse("#{today} #{time}")

  describe Reminders::Message do
    it "has nothing to say when nothing is due" do
      lend(create(:book), due: today + 10)
      expect(described_class.for(member, today: today)).to be_nil
    end

    it "warns about overdue books first, naming them" do
      lend(create(:book, title: "Late One"), due: today - 3)
      lend(create(:book, title: "Also Late"), due: today - 1)
      lend(create(:book, title: "Soon"), due: today + 1)
      message = described_class.for(member, today: today)
      expect(message[:title]).to eq("2 books overdue")
      expect(message[:body]).to include("“Late One”", "“Also Late”", "1 more due soon")
      expect(message[:url]).to eq("/borrowings")
    end

    it "says when a single book is due today or tomorrow" do
      lend(create(:book, title: "Today Book"), due: today)
      expect(described_class.for(member, today: today)).to include(title: "A book is due today", body: "“Today Book”")
      Borrowing.delete_all
      lend(create(:book, title: "Tomorrow Book"), due: today + 1)
      expect(described_class.for(member, today: today)[:title]).to eq("A book is due tomorrow")
    end

    it "summarises several without a long list" do
      %w[A B C D].each { |t| lend(create(:book, title: t), due: today - 1) }
      expect(described_class.for(member, today: today)[:body]).to start_with("“A”, “B” and 2 more")
    end

    it "tells you when a book you reserved is back, but not while it's still out" do
      book = create(:book, title: "Waited For")
      loan = lend(book, to: friend, due: today + 5)
      Reservation.create!(book: book, member: member, reserved_on: today - 1, expires_on: today + 6)
      expect(described_class.for(member, today: today)).to be_nil
      loan.return!(on: today)
      expect(described_class.for(member, today: today)).to include(title: "A book you reserved is back", body: "“Waited For”")
    end

    it "ignores other people's loans and returned books" do
      lend(create(:book), to: friend, due: today - 5)
      done = lend(create(:book), due: today - 5)
      done.return!(on: today - 1)
      expect(described_class.for(member, today: today)).to be_nil
    end
  end

  describe Reminders::Dispatcher do
    let(:sender) { FakeSender.new }
    before { lend(create(:book), due: today - 2); subscribe }

    it "sends at the chosen time, once a day, to every device" do
      subscribe(member, 2)
      described_class.new(now: at("09:00"), sender: sender).call
      expect(sender.calls.size).to eq(2)
      described_class.new(now: at("09:05"), sender: sender).call
      expect(sender.calls.size).to eq(2)
      expect(member.reload.last_reminded_on).to eq(today)
    end

    it "waits for the time, and skips one that is hours late" do
      described_class.new(now: at("08:59"), sender: sender).call
      described_class.new(now: at("13:00"), sender: sender).call
      expect(sender.calls).to be_empty
    end

    it "stays quiet when there's nothing to say, and doesn't retry that day" do
      Borrowing.delete_all
      described_class.new(now: at("09:00"), sender: sender).call
      described_class.new(now: at("09:30"), sender: sender).call
      expect(sender.calls).to be_empty
      expect(member.reload.last_reminded_on).to eq(today)
    end

    it "only reminds members who turned notifications on" do
      lend(create(:book), to: friend, due: today - 2)
      described_class.new(now: at("09:00"), sender: sender).call
      expect(sender.calls.map { |s, _| s.member_id }.uniq).to eq([ member.id ])
    end
  end
end

RSpec.describe PushSubscription do
  let(:member) { create(:member) }
  def build_sub(endpoint) = described_class.new(member: member, endpoint: endpoint, p256dh: "k", auth: "a")

  it "accepts the real push services and nothing else" do
    %w[https://web.push.apple.com/a https://fcm.googleapis.com/fcm/send/a https://updates.push.services.mozilla.com/a].each { |u| expect(build_sub(u)).to be_valid, u }
    [ "http://web.push.apple.com/a", "https://192.168.1.10/hook", "https://nas.local:8096/x", "https://evilpush.apple.com.example.com/x", "not a url" ].each do |u|
      expect(build_sub(u)).not_to be_valid, u
    end
  end

  it "forgets a device after repeated failures but not after one" do
    sub = build_sub("https://web.push.apple.com/two").tap(&:save!)
    sub.record_failure!
    expect(described_class.exists?(sub.id)).to be(true)
    4.times { sub.record_failure! }
    expect(described_class.exists?(sub.id)).to be(false)
  end
end

RSpec.describe Push::Sender do
  let(:member) { create(:member) }
  let!(:subscription) { PushSubscription.create!(member: member, endpoint: "https://web.push.apple.com/xyz", p256dh: "pk", auth: "au") }

  it "sends the message with our VAPID keys and a generic contact" do
    client = FakePushClient.new
    expect(described_class.new(client: client).call(subscription, { title: "Hi", body: "There", url: "/borrowings" })).to eq(:sent)
    sent = client.sent.first
    expect(JSON.parse(sent[:message])).to include("title" => "Hi")
    expect(sent[:vapid][:public_key]).to eq(Push::Keys.pair.public_key)
    expect(sent[:vapid][:subject]).not_to include(member.email)
  end

  it "forgets a phone the push service says is gone, and survives other failures" do
    gone = FakePushClient.new(error: WebPush::ExpiredSubscription.new(Struct.new(:code, :body, :message).new("410", "gone", "Gone"), "web.push.apple.com"))
    expect(described_class.new(client: gone).call(subscription, {})).to eq(:gone)
    expect(PushSubscription.exists?(subscription.id)).to be(false)
    other = PushSubscription.create!(member: member, endpoint: "https://web.push.apple.com/two", p256dh: "pk", auth: "au")
    expect(described_class.new(client: FakePushClient.new(error: Timeout::Error.new("slow"))).call(other, {})).to eq(:failed)
    expect(other.reload.failures_count).to eq(1)
  end
end

RSpec.describe "Push subscriptions", type: :request do
  let(:member) { create(:member) }
  let(:json) { { "Content-Type" => "application/json", "Accept" => "application/json" }.merge(ua) }
  let(:body) { { subscription: { endpoint: "https://web.push.apple.com/abc123", keys: { p256dh: "BPk", auth: "au" } } }.to_json }
  before { sign_in member }

  it "registers a device for the signed-in member, once" do
    2.times { post push_subscriptions_path, params: body, headers: json }
    expect(response).to have_http_status(:created)
    expect(PushSubscription.sole).to have_attributes(member_id: member.id, endpoint: "https://web.push.apple.com/abc123")
  end

  it "refuses an address that isn't a push service" do
    post push_subscriptions_path, params: { subscription: { endpoint: "http://192.168.1.5/x", keys: { p256dh: "x", auth: "y" } } }.to_json, headers: json
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "removes only your own device, and can send a test" do
    mine = PushSubscription.create!(member: member, endpoint: "https://web.push.apple.com/mine", p256dh: "k", auth: "a")
    theirs = PushSubscription.create!(member: create(:member), endpoint: "https://web.push.apple.com/theirs", p256dh: "k", auth: "a")
    sender = FakeSender.new
    allow(Push::Sender).to receive(:new).and_return(sender)
    post test_push_subscriptions_path, headers: json
    expect(response.parsed_body).to include("ok" => true, "sent" => 1)
    delete push_subscriptions_path, params: { endpoint: theirs.endpoint }.to_json, headers: json
    expect(PushSubscription.exists?(theirs.id)).to be(true)
    delete push_subscriptions_path, params: { endpoint: mine.endpoint }.to_json, headers: json
    expect(PushSubscription.exists?(mine.id)).to be(false)
  end

  it "saves the reminder time from the account page, and shows the card" do
    patch account_path, params: { member: { reminder_time: "07:45" } }, headers: ua
    expect(member.reload.reminder_time).to eq("07:45")
    patch account_path, params: { member: { reminder_time: "25:99" } }, headers: ua
    expect(member.reload.reminder_time).to eq("07:45")
    get account_path, headers: ua
    expect(Nokogiri::HTML(response.body).at_css("[data-controller=push]")["data-push-key-value"]).to eq(Push::Keys.pair.public_key)
    get "/service-worker.js", headers: ua
    expect(response.body).to include('addEventListener("push"', 'addEventListener("notificationclick"')
  end
end
