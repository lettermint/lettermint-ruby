# frozen_string_literal: true

RSpec.describe Lettermint::APIObject do
  let(:json) do
    { "id" => "1", "domain" => "example.com", "dkim_mode" => "brand_new_mode", "future" => { "a" => [1] },
      "dns_records" => [{ "id" => "r1", "hostname" => "x" }] }
  end
  let(:domain) { Lettermint::Types::DomainData.new(json) }

  it "reads known fields, nested objects and unknown fields" do
    expect(domain).to have_attributes(id: "1", dkim_mode: "brand_new_mode")
    expect(domain.dns_records.first).to be_an_instance_of(Lettermint::Types::DomainDnsRecordData)
    expect(domain["future"]).to eq("a" => [1])
    expect(domain[:domain]).to eq("example.com")
    expect(domain.dig(:dns_records, 0, :hostname)).to eq("x")
    expect(domain.dig(:missing, :a)).to be_nil
    expect(domain.key?(:future)).to be(true)
    expect(domain.key?(:projects)).to be(false)
  end

  it "converts back to plain data" do
    expect(domain.to_h).to eq(json)
    expect(domain.to_h).not_to be_frozen
    expect(JSON.parse(JSON.generate([domain]))).to eq([json])
    expect(domain.to_json).to eq(JSON.generate(json))
    expect(domain.as_json(only: [])).to eq(json)
  end

  it "compares by value and is immutable" do
    copy = Lettermint::Types::DomainData.new(json)
    expect(domain).to eq(copy).and be_frozen
    expect({ domain => 1 }[copy]).to eq(1)
    expect(domain).not_to eq(Lettermint::Types::DomainListData.new(json))
  end

  it "supports pattern matching" do
    result = case domain
             in { dkim_mode: "managed_cname" } then :managed
             in { domain: String => name, dns_records: [{ hostname: "x" }] } then name
             end
    expect(result).to eq("example.com")
  end

  it "keeps values of an unexpected shape" do
    expect(Lettermint::Types::DomainData.new(dns_records: "none").dns_records).to eq("none")
    expect(Lettermint::Types::DomainData.new(dns_records: [nil, "x"]).dns_records).to eq([nil, "x"])
  end

  it "does not print secrets" do
    created = Lettermint::Types::ProjectCreatedData.new("id" => "1", "api_token" => "lm_x",
                                                        "smtp" => { "password" => "lm_y" })
    smtp = { "password" => "[redacted]" }.inspect # Ruby 3.4 prints a Hash differently
    expect(created.inspect).to eq(
      %(#<Lettermint::Types::ProjectCreatedData id="1", api_token="[redacted]", smtp=#{smtp}>)
    )
    expect(created.api_token).to eq("lm_x")
  end

  it "has a reader for every generated field that does not hide a method of Object" do
    classes = Lettermint::Types.constants.map { |name| Lettermint::Types.const_get(name) }.grep(Class)
    expect(classes.length).to be > 100
    clashes = classes.flat_map { |type| type.casts.keys.map(&:to_sym) & Lettermint::APIObject.instance_methods }
    expect(clashes).to be_empty
  end

  it "resolves every generated cast" do
    check = lambda do |cast|
      case cast
      when nil then nil
      when Array then check.call(cast.last)
      else expect(Lettermint::Types.const_get(cast, false)).to be < described_class
      end
    end
    Lettermint::Types.constants.map { |name| Lettermint::Types.const_get(name) }.grep(Class).each { |type| type.casts.each_value(&check) }
    Lettermint::OPERATIONS.each_value { |operation| check.call(operation.response[:cast]) }
  end

  it "documents enums as constants" do
    expect(Lettermint::Types::MessageStatus::DELIVERED).to eq("delivered")
    expect(Lettermint::Types::MessageStatus::VALUES).to include("hard_bounced").and be_frozen
  end
end
