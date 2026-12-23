# frozen_string_literal: true

require "zlib"

RSpec.describe Lettermint::Transport do
  around do |example|
    WebMock.disable!
    example.run
  ensure
    WebMock.enable!
    @server&.stop
  end

  def serve(answer = nil, &handler)
    handler ||= ->(_request, socket) { socket.write(answer) }
    @server = TestServer.new(&handler)
  end

  def server_client(**)
    @server_client ||= Lettermint::Client.new(team_token: ApiHelpers::TEAM, base_url: @server.url, proxy: false, **)
  end

  it "sends exactly one request with the right headers" do
    serve(TestServer.json('{"message":"ok"}'))
    server_client.domains.verify_dns_records("a b/ü")
    server_client.domains.create(domain: "exämple.com")
    server_client.webhooks.test("1")
    server_client.webhooks.test("1", event: "message.sent")
    bodyless, create, test, test_event = @server.requests
    expect(bodyless).to start_with("POST /v1/domains/a%20b%2F%C3%BC/dns-records/verify HTTP/1.1\r\n")
    expect(bodyless).to match(/^Content-Length: 0\r$/i).and match(/^Host: 127.0.0.1:#{@server.port}\r$/i)
    expect(bodyless).not_to match(/^Content-Type/i)
    expect(create.force_encoding("UTF-8")).to end_with('{"domain":"exämple.com"}')
    expect(test).to end_with("\r\n\r\n")
    expect(test_event).to end_with('{"event":"message.sent"}')
  end

  it "reuses the connection" do
    serve(TestServer.json("{}"))
    3.times { server_client.team.retrieve }
    expect(@server.connections).to eq(1)
  end

  it "can be shared between threads" do
    serve do |request, socket|
      sleep(0.01)
      socket.write(TestServer.json(JSON.generate(id: request[%r{/domains/(\w+)}, 1])))
    end
    ids = Array.new(8) { |i| Thread.new { Array.new(5) { |j| server_client.domains.retrieve("#{i}x#{j}").id } } }
    expect(ids.flat_map(&:value)).to eq(Array.new(8) { |i| Array.new(5) { |j| "#{i}x#{j}" } }.flatten)
    expect(@server.connections).to be <= 8
  end

  it "opens a new connection after a fork" do
    skip "needs fork" unless Process.respond_to?(:fork)
    serve(TestServer.json("{}"))
    server_client.team.retrieve
    status = Process.wait2(fork { exit!(server_client.team.retrieve.is_a?(Lettermint::Types::TeamData)) }).last
    expect(status).to be_success
    expect(@server.connections).to eq(2)
  end

  it "limits the whole exchange, also when the body arrives slowly" do
    serve do |_request, socket|
      socket.write("HTTP/1.1 200 OK\r\nContent-Length: 1000\r\n\r\n")
      100.times { socket.write(" ") && sleep(0.05) }
    end
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    error = error_of { server_client.team.retrieve(timeout: 0.3) }
    expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).to be < 1
    expect(error).to be_a(Lettermint::TimeoutError).and have_attributes(
      timeout: 0.3, cause: nil, message: "The request to the Lettermint API timed out after 0.3 seconds."
    )
    expect(@server.requests.length).to eq(1)
  end

  it "does not reuse a connection after a timeout" do
    count = 0
    serve do |_request, socket|
      sleep(0.3) if (count += 1) == 1
      socket.write(TestServer.json(JSON.generate(name: count.to_s)))
    end
    expect { server_client.team.retrieve(timeout: 0.1) }.to raise_error(Lettermint::TimeoutError)
    sleep(0.4)
    expect(server_client.team.retrieve.name).to eq("2")
    expect(@server.connections).to eq(2)
  end

  it "leaves a timeout of the caller alone" do
    serve { sleep }
    error = begin
      Timeout.timeout(0.1) { server_client.team.retrieve }
    rescue Timeout::Error => e
      e
    end
    expect(error).to be_an_instance_of(Timeout::Error)
    custom = Class.new(StandardError)
    expect { Timeout.timeout(0.1, custom) { server_client.team.retrieve } }.to raise_error(custom)
  end

  it "reports a failed connection without repeating the request" do
    serve { |_request, socket| socket.close }
    error = error_of { server_client.team.retrieve }
    expect(error).to be_a(Lettermint::ConnectionError).and have_attributes(cause: nil)
    expect(error.message).to start_with("team.retrieve: could not reach the Lettermint API (")
    expect(@server.requests.length).to eq(1)
  end

  it "reports a refused connection and an unknown host" do
    port = TCPServer.open("127.0.0.1", 0) { |server| server.addr[1] }
    ["http://127.0.0.1:#{port}", "http://lettermint.invalid"].each do |base_url|
      client = Lettermint::Client.new("lm_a", base_url:, proxy: false)
      expect { client.ping }.to raise_error(Lettermint::ConnectionError)
    end
  end

  it "reports a truncated or broken response" do
    ["HTTP/1.1 200 OK\r\nContent-Length: 50\r\n\r\n{}", "nonsense\r\n\r\n",
     "HTTP/1.1 200 OK\r\nContent-Encoding: gzip\r\nContent-Length: 4\r\n\r\nabcd"].each do |answer|
      server = TestServer.new { |_request, socket| socket.write(answer) && socket.close }
      client = Lettermint::Client.new(team_token: ApiHelpers::TEAM, base_url: server.url, proxy: false)
      expect { client.team.retrieve }.to raise_error(Lettermint::ConnectionError)
      server.stop
    end
  end

  it "decodes gzip and other charsets" do
    body = Zlib.gzip("Grüße".encode("ISO-8859-1"))
    serve("HTTP/1.1 200 OK\r\nContent-Type: text/plain; charset=iso-8859-1\r\nContent-Encoding: gzip\r\n" \
          "Content-Length: #{body.bytesize}\r\n\r\n".b + body)
    expect(server_client.messages.text("1")).to eq("Grüße").and have_attributes(encoding: Encoding::UTF_8)
  end

  it "uses the given proxy" do
    serve(TestServer.json("pong"))
    client = Lettermint::Client.new("lm_a", base_url: "http://api.example/v1", proxy: "http://us%40er:pw@127.0.0.1:#{@server.port}")
    expect(client.ping).to eq("pong")
    expect(@server.requests.first).to start_with("GET http://api.example/v1/ping HTTP/1.1\r\n")
      .and include("Basic #{["us@er:pw"].pack("m0")}")
  end

  it "never shows a token in an error message" do
    serve(TestServer.json(""))
    allow(TCPSocket).to receive(:open).and_raise(SocketError, "bad header Bearer #{ApiHelpers::TEAM}")
    expect(error_of { server_client.ping }.message).to include("bad header Bearer [redacted]")
  end
end
