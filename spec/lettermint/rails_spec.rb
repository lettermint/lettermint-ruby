# frozen_string_literal: true

require "open3"
require "rbconfig"

RSpec.describe "The :lettermint delivery method in a Rails app" do
  let(:server) do
    TestServer.new do |_, socket|
      socket.write(TestServer.json('{"message_id":"m1","status":"pending"}', status: "202 Accepted"))
    end
  end

  after { server.stop }

  it "sends the emails of a mailer over one connection" do
    root = File.expand_path("../..", __dir__)
    output, errors, status = Open3.capture3(
      { "LETTERMINT_TEST_URL" => server.url }, RbConfig.ruby, "-I", "lib", "spec/fixtures/rails_app.rb", chdir: root
    )
    expect(status).to be_success, errors
    result = JSON.parse(output)
    expect(result["message_ids"]).to eq(%w[m1 m1])

    welcome, plain = server.requests.map { |request| JSON.parse(request.split("\r\n\r\n", 2).last) }
    expect(welcome).to include(
      "from" => "Acme <hello@acme.com>", "to" => ["jane@example.com"], "subject" => "Welcome", "text" => "Hi Jane",
      "html" => "<img src=\"cid:#{result["cid"]}\">", "route" => "outgoing", "metadata" => { "user_id" => "7" },
      "scheduled_at" => /\A\d{4}-\d\d-\d\dT/, "headers" => { "X-Ticket" => "12" }
    )
    expect(welcome["attachments"]).to match([include("filename" => "logo.png", "content_id" => result["cid"])])
    expect(plain).to include("text" => "Hello", "route" => "broadcast")
    expect(server.requests).to all(match(/^x-lettermint-token: lm_rails\r$/i))
    expect(server.connections).to eq(1)
  end
end
