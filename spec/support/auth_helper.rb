module AuthHelper
  IPHONE_UA = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1".freeze

  def ua = { "HTTP_USER_AGENT" => IPHONE_UA }

  def sign_in(member, password: "password123")
    post session_path, params: { login: member.name, password: password }, headers: ua
    expect(response).to redirect_to(root_url)
  end
end

RSpec.configure do |config|
  config.include AuthHelper, type: :request
  config.include FactoryBot::Syntax::Methods
end
