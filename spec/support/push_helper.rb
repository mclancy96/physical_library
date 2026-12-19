# Keep the generated push keys out of storage/ during tests.
RSpec.configure do |config|
  config.before(:suite) { ENV["VAPID_KEYS_FILE"] = Rails.root.join("tmp", "vapid_test.json").to_s }
  config.before(:each) { Push::Keys.reset! }
  config.after(:suite) { FileUtils.rm_f(ENV["VAPID_KEYS_FILE"]) }
end

# Stands in for the WebPush gem: records what would be sent and can be told to fail.
class FakePushClient
  attr_reader :sent
  def initialize(error: nil) = (@sent = []; @error = error)

  def payload_send(**args)
    raise @error if @error
    @sent << args
    Net::HTTPCreated.new("1.1", "201", "Created")
  end
end

# Collects what the dispatcher would send, without any network.
class FakeSender
  attr_reader :calls
  def initialize(result: :sent) = (@calls = []; @result = result)
  def call(subscription, payload) = (@calls << [ subscription, payload ]; @result)
end
