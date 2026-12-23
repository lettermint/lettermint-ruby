# frozen_string_literal: true

RSpec.describe Lettermint::Resources, order: :defined do
  api = ApiHelpers::API

  # Every operation of the API, except those of Emails and Client.
  def self.each_method
    client = Lettermint::Client.new(sending_token: ApiHelpers::SENDING, team_token: ApiHelpers::TEAM)
    walk = lambda do |resource, name|
      resource.public_methods(false).each { |method| yield resource, "#{name}.#{method}", method }
      resource.instance_variables.each do |ivar|
        child = resource.instance_variable_get(ivar)
        walk.call(child, "#{name}.#{ivar.to_s.delete("@")}") if child.is_a?(Lettermint::Resource)
      end
    end
    %i[domains messages projects routes stats suppressions team webhooks].each do |name|
      walk.call(client.public_send(name), name)
    end
  end

  called = {}

  each_method do |resource, label, method|
    parameters = resource.method(method).parameters
    next if parameters.empty? # a sub-resource

    it "#{label} sends its operation and returns the documented type" do
      transport = resource.instance_variable_get(:@transport)
      key = nil
      allow(transport).to receive(:prepare).and_wrap_original do |original, operation, **options|
        key = operation
        expect(options[:label]).to eq(label.sub("@", ""))
        original.call(operation, **options)
      end
      operation = nil
      stub_request(:any, /\A#{Regexp.escape(api)}/).to_return do
        operation = Lettermint::OPERATIONS.fetch(key)
        { status: operation.response[:status].first,
          body: operation.response[:type] == :text ? "text" : '{"data":[{}]}' }
      end
      ids = Array.new(parameters.count { |kind, _| kind == :req }) { |index| "id-#{index}" }
      result = resource.public_send(method, *ids)
      result = result.to_a if result.is_a?(Enumerator)
      called[key] = true

      path = ids.reduce(operation.path) { |text, id| text.sub(/\{\w+\}/, id) }
      expect(path).not_to include("{")
      bodiless = operation.request.nil? || %w[messages.resend webhooks.test].include?(label)
      header = operation.auth == :sending ? "X-Lettermint-Token" : "Authorization"
      expect(WebMock).to(have_requested(operation.http_method.downcase.to_sym, "#{api}#{path}").with do |request|
        request.headers.key?(header) && request.body.to_s.empty? == bodiless
      end)
      splat = parameters.assoc(:keyrest)
      expect(splat&.last).to eq(operation.query ? :query : (:params if operation.request))
      expect(parameters).to include(%i[key idempotency_key]) if operation.headers.include?("Idempotency-Key")

      case operation.response[:type]
      when :empty then expect(result).to be_nil
      when :text then expect(result).to eq("text")
      else
        type = method.start_with?("each") ? operation.pagination[:items] : operation.response[:cast]
        type = Lettermint::Types.const_get(type)
        expect(method.start_with?("each") ? result.first : result).to be_an_instance_of(type)
      end
    end
  end

  it "covers every operation of the API" do
    skip "needs the examples above" unless called.length > 50
    elsewhere = ["GET /blocked-file-types", "GET /ping", "POST /analytics", "POST /send", "POST /send/batch"]
    expect(Lettermint::OPERATIONS.keys - called.keys).to match_array(elsewhere)
  end

  it "has no field with the name of an option" do
    source = File.read(File.expand_path("../../lib/lettermint/generated/types.rb", __dir__))
    fields = source.scan(/^    # \* `(\w+)`/).flatten.uniq
    expect(fields).to include("from", "filter")
    expect(fields).not_to include("timeout")
    modules = source.scan(/((?:^    #.*\n)+)    module (\w+); end/).select do |doc, _|
      doc.include?("* `idempotency_key`")
    end
    expect(modules.map(&:last)).to eq(["SendBatchMailItem"]) # deliver_batch takes hashes
  end

  it "accepts blocked_file_types" do
    stub_api(:get, "/blocked-file-types", { extensions: ["exe"], mime_types: [] })
    expect(client.blocked_file_types).to be_a(Lettermint::Types::BlockedFileTypes)
  end

  it "rejects path parameters that would change the URL" do
    ["", ".", "..", nil, 5].each do |id|
      expect { client.domains.retrieve(id) }.to raise_error(
        Lettermint::ConfigError, 'domains.retrieve: domainId must be a non-empty string other than "." and "..".'
      )
    end
  end

  describe "query parameters" do
    def query_of(**query)
      url = nil
      stub_request(:get, /domains/).with { |request| url = request.uri }.to_return(body: '{"data":[]}')
      client.domains.list(**query)
      url.query
    end

    def raw(query)
      Lettermint::Wire.query_string(query)
    end

    it "uses the bracket syntax of the API" do
      expect(raw(page: { size: 30, cursor: "a+b/c=" }, sort: %w[-created_at domain])).to eq(
        "page%5Bsize%5D=30&page%5Bcursor%5D=a%2Bb%2Fc%3D&sort=-created_at%2Cdomain"
      )
      expect(raw(filter: { tags: [{ name: "a", value: "b" }], status: nil, on: true, off: false,
                           list: [false, nil] })).to eq(
                             "filter%5Btags%5D%5B0%5D%5Bname%5D=a&filter%5Btags%5D%5B0%5D%5Bvalue%5D=b&" \
                             "filter%5Bon%5D=1&filter%5Boff%5D=0&filter%5Blist%5D=0"
                           )
      expect(raw(a: 30.0, b: 1.5, c: "~ *-._é", d: [], e: [nil], f: :sym, "g[h]" => 1)).to eq(
        "a=30&b=1.5&c=%7E+*-._%C3%A9&f=sym&g%5Bh%5D=1"
      )
      expect(raw(from: Date.new(2030, 1, 2), at: Time.new(2030, 1, 2, 3, 4, 5, "+02:00"))).to eq(
        "from=2030-01-02&at=2030-01-02T03%3A04%3A05%2B02%3A00"
      )
    end

    it "leaves the query out when it is empty" do
      expect(query_of).to be_nil
      expect(query_of(filter: { status: nil })).to be_nil
      expect(query_of(page: { size: 1 })).not_to be_nil
    end
  end

  describe "pagination" do
    def page(items, cursor)
      { body: JSON.generate(data: items.map { |id| { id: } }, next_cursor: cursor) }
    end

    it "follows the cursor and keeps the query" do
      first = stub_request(:get,
                           "#{api}/domains").with(query: { "page[size]" => "2",
                                                           "sort" => "domain" }).to_return(page(%w[1 2], "c1"))
      second = stub_request(:get,
                            "#{api}/domains").with(query: { "page[size]" => "2", "sort" => "domain",
                                                            "page[cursor]" => "c1" })
               .to_return(page(%w[3], nil))
      ids = []
      expect(client.domains.each(page: { size: 2 }, sort: ["domain"]) do |domain|
        ids << domain.id
      end).to be(client.domains)
      expect(ids).to eq(%w[1 2 3])
      expect(first).to have_been_requested.once
      expect(second).to have_been_requested.once
    end

    it "requests pages lazily" do
      stub_request(:get, "#{api}/webhooks").to_return(page(%w[1 2], "c1"))
      expect(client.webhooks.each.first(2).map(&:id)).to eq(%w[1 2])
      expect(client.webhooks.each.next.id).to eq("1")
      expect(WebMock).not_to have_requested(:get, "#{api}/webhooks?cursor=c1")
    end

    it "stops when a cursor repeats" do
      stub_request(:get, /webhooks/).to_return(page(%w[1], "same"))
      expect(client.webhooks.each.to_a.length).to eq(2)
    end

    it "checks the arguments right away" do
      expect { client.routes.each("") }.to raise_error(Lettermint::ConfigError)
      expect { client.routes.each("1", timeout: 0) }.to raise_error(Lettermint::ConfigError)
    end

    it "reports a page without data" do
      ['{"message":"x"}', "[]"].each do |body|
        stub_request(:get, "#{api}/domains").to_return(body:)
        expect { client.domains.each.to_a }.to raise_error(
          Lettermint::UnexpectedResponseError, "domains.each: the API returned a page without a data array."
        )
      end
    end
  end
end
