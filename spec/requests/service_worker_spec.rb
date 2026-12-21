require "rails_helper"
require "open3"
require "tempfile"

# A service worker that doesn't parse is skipped by the browser without any error on the page, which silently turns off
# offline mode and push reminders. Parse the served script with Node so a bad edit fails here instead.
RSpec.describe "Service worker", type: :request do
  it "is served as JavaScript that parses" do
    skip "node isn't installed" unless system("node --version", out: File::NULL, err: File::NULL)

    get "/service-worker", headers: { "Accept" => "*/*" } # what a browser sends for a service worker script
    expect(response).to have_http_status(:ok)

    Tempfile.create([ "sw", ".mjs" ]) do |file|
      file.write(response.body)
      file.flush
      _out, err, status = Open3.capture3("node", "--check", file.path)
      expect(status).to be_success, err
    end
  end
end
