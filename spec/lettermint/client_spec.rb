# frozen_string_literal: true

require "yaml"

RSpec.describe Lettermint::Client do
  describe "tokens" do
    it "detects a team token and a sending token" do
      expect(described_class.new("lm_team_abc123").inspect).to include("sending_token=nil team_token=[redacted]")
      expect(described_class.new("lm_abc123").inspect).to include("sending_token=[redacted] team_token=nil")
    end

    it "rejects an unknown token format without showing the token" do
      ["secret-value", "lm_", "lm_a b", "LM_abc", "lm_abc\n", 5].each do |token|
        error = error_of { described_class.new(token) }
        expect(error).to be_a(Lettermint::ConfigError)
        expect(error.message).to eq("Unrecognised token format; pass sending_token: or team_token: instead.")
      end
    end

    it "needs a token" do
      expect { described_class.new }.to raise_error(Lettermint::ConfigError, "Pass sending_token, team_token or both.")
      expect { described_class.new("lm_a", team_token: "x") }.to raise_error(Lettermint::ConfigError, /not both/)
      expect { described_class.new(team_token: "") }.to raise_error(Lettermint::ConfigError, /non-empty string/)
    end

    it "rejects a token that is not a valid header value" do
      ["lm_a\r\nX: y", "lm a", "lm_é", "lm_\xFF"].each do |token|
        error = error_of { described_class.new(sending_token: token) }
        expect(error.message).to eq(
          "sending_token contains whitespace or characters that are not allowed in an HTTP header."
        )
      end
    end

    it "never uses the token of the other kind" do
      sending = described_class.new(sending_token: ApiHelpers::SENDING)
      team = described_class.new(team_token: ApiHelpers::TEAM)
      expect { sending.domains.list }.to raise_error(
        Lettermint::ConfigError, "domains.list needs team_token; pass Lettermint::Client.new(team_token: ...)."
      )
      expect do
        team.emails.deliver(from: "a@b.co")
      end.to raise_error(Lettermint::ConfigError, /emails.deliver needs sending/)
      expect { team.emails.ping }.to raise_error(Lettermint::ConfigError, /emails.ping needs sending_token/)
      expect { team.emails.compose }.to raise_error(Lettermint::ConfigError, /emails.compose needs sending_token/)
    end

    it "sends each token in its own header" do
      stub_api(:post, "/send", { message_id: "1", status: "pending" })
      stub_api(:get, "/domains", { data: [] })
      client.emails.deliver(from: "a@b.co", to: "c@d.co", subject: "Hi")
      client.domains.list
      expect(WebMock).to(have_requested(:post, "#{ApiHelpers::API}/send").with do |request|
        request.headers["X-Lettermint-Token"] == ApiHelpers::SENDING && !request.headers.key?("Authorization")
      end)
      expect(WebMock).to(have_requested(:get, "#{ApiHelpers::API}/domains").with do |request|
        request.headers["Authorization"] == "Bearer #{ApiHelpers::TEAM}" && !request.headers.key?("X-Lettermint-Token")
      end)
    end

    it "uses the team token for operations that accept both, and else the sending token" do
      stub_api(:get, "/ping", "pong\n")
      expect(client.ping).to eq("pong")
      expect(WebMock).to have_requested(:get, "#{ApiHelpers::API}/ping").with(headers: { "Authorization" => /Bearer/ })
      expect(described_class.new(sending_token: ApiHelpers::SENDING).ping).to eq("pong")
      expect(client.emails.ping).to eq("pong")
      expect(WebMock).to have_requested(:get, "#{ApiHelpers::API}/ping")
        .with(headers: { "X-Lettermint-Token" => ApiHelpers::SENDING }).twice
    end
  end

  describe "options" do
    it "rejects an invalid base_url" do
      ["", "api.lettermint.co", "ftp://a.co", "https://", 5, "https://a b.co"].each do |url|
        expect { described_class.new("lm_a", base_url: url) }.to raise_error(Lettermint::ConfigError, /absolute http/)
      end
      ["https://u:p@a.co", "https://a.co?x=1", "https://a.co#x"].each do |url|
        expect do
          described_class.new("lm_a", base_url: url)
        end.to raise_error(Lettermint::ConfigError, /must not contain/)
      end
    end

    it "accepts a base_url with a trailing slash" do
      stub = stub_request(:get, "https://proxy.example/lm/v1/ping").to_return(body: "pong")
      described_class.new("lm_a", base_url: "https://proxy.example/lm/v1/").ping
      expect(stub).to have_been_requested
    end

    it "rejects an invalid timeout, also for one call" do
      [0, -1, "5", nil, Float::NAN, Float::INFINITY].each do |timeout|
        expect { described_class.new("lm_a", timeout:) }.to raise_error(Lettermint::ConfigError, /timeout must be/)
      end
      expect { client.ping(timeout: 0) }.to raise_error(Lettermint::ConfigError, /timeout must be/)
    end

    it "accepts an ActiveSupport duration as timeout" do
      duration = Class.new { define_method(:in_seconds) { 10 } && define_method(:to_f) { 10.0 } }.new
      expect(described_class.new("lm_a", timeout: duration).inspect).to include("timeout=10.0")
    end

    it "rejects an invalid proxy" do
      ["proxy.example", "socks5://a.co", true].each do |proxy|
        expect { described_class.new("lm_a", proxy:) }.to raise_error(Lettermint::ConfigError, /proxy must be/)
      end
    end
  end

  it "does not show credentials when it is printed or dumped" do
    client = described_class.new(sending_token: "lm_topsecret", team_token: "lm_team_topsecret",
                                 proxy: "http://user:topsecret@proxy.example:8080")
    objects = [client, client.emails, client.domains, client.team.members, client.emails.compose,
               client.instance_variable_get(:@transport), client.instance_variable_get(:@transport).config,
               client.instance_variable_get(:@transport).instance_variable_get(:@pool)]
    objects.each do |object|
      ivars = object.instance_variables.map { |name| object.instance_variable_get(name).inspect }
      expect([object.inspect, object.to_s, ivars, JSON.generate(object)].join).not_to include("topsecret")
      expect { Marshal.dump(object) }.to raise_error(TypeError)
    end
    expect(YAML.dump(client.instance_variable_get(:@transport).config)).not_to include("topsecret")
  end

  it "raises after it was closed" do
    client.close
    expect { client.ping }.to raise_error(Lettermint::ConfigError, "ping: the client is closed.")
  end

  describe "#analytics" do
    let(:query) { { metrics: ["delivered"], include: ["breakdown"], group_by: ["tag"] } }

    it "posts the query" do
      stub = stub_api(:post, "/analytics", { data: { summary: nil }, meta: {}, pagination: nil }).with(body: query)
      expect(client.analytics(**query)).to be_a(Lettermint::Types::AnalyticsResponse)
      expect(stub).to have_been_requested
    end

    it "follows the cursor" do
      page = ->(cursor) { { body: JSON.generate(data: {}, pagination: { next_cursor: cursor }) } }
      stub_request(:post, "#{ApiHelpers::API}/analytics").to_return(page.call("a"), page.call("b"), page.call("a"))
      cursors = client.each_analytics_page(**query).map { |response| response.pagination.next_cursor }
      expect(cursors).to eq(%w[a b a])
      expect(WebMock).to have_requested(:post, "#{ApiHelpers::API}/analytics").with(body: query)
      expect(WebMock).to have_requested(:post, "#{ApiHelpers::API}/analytics").with(body: query.merge(cursor: "b"))
    end

    it "checks the arguments before the first page" do
      expect { client.each_analytics_page(timeout: -1) }.to raise_error(Lettermint::ConfigError)
      expect { client.each_analytics_page(metrics: [Object.new]) }.to raise_error(Lettermint::ClientValidationError)
    end
  end
end
