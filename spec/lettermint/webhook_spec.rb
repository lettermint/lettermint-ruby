# frozen_string_literal: true

RSpec.describe Lettermint::Webhook do
  let(:secret) { "whsec_test" }
  let(:webhook) { described_class.new(secret) }
  let(:body) do
    '{"id":"1","event":"message.delivered","timestamp":"2030-01-01T00:00:00Z","data":{"message_id":"m"},"test":true}'
  end
  let(:now) { Time.now.to_i }

  def sign(body, timestamp, key = secret)
    "t=#{timestamp},v1=#{OpenSSL::HMAC.hexdigest("SHA256", key, "#{timestamp}.#{body}")}"
  end

  def headers(signature = sign(body, now), delivery = now.to_s)
    { "X-Lettermint-Signature" => signature, "X-Lettermint-Delivery" => delivery }
  end

  def reason
    yield
    :none
  rescue Lettermint::WebhookVerificationError => e
    e.reason
  end

  it "returns the payload" do
    payload = webhook.verify(body, headers)
    expect(payload).to be_a(Lettermint::WebhookPayload)
    expect(payload).to have_attributes(id: "1", event: "message.delivered", data: { "message_id" => "m" })
    expect(payload["test"]).to be(true)
  end

  it "reads headers in every common form" do
    rack = { "HTTP_X_LETTERMINT_SIGNATURE" => sign(body, now), "HTTP_X_LETTERMINT_DELIVERY" => now.to_s,
             "rack.input" => 1 }
    [headers.transform_keys(&:downcase), headers.transform_keys(&:to_sym), headers.transform_values { |value| [value] },
     headers.to_a, rack].each { |form| expect(webhook.verify(body, form).id).to eq("1") }
  end

  it "accepts any matching v1 signature, in upper case too" do
    old = "v1=#{"0" * 64}"
    expect(webhook.verify(body, headers("#{old},#{sign(body, now)},v2=x")).id).to eq("1")
    signature = sign(body, now).sub(/v1=(\h+)/) { "v1=#{Regexp.last_match(1).upcase}" }
    expect(webhook.verify(body, headers(signature)).id).to eq("1")
  end

  it "rejects a delivery that is not genuine" do
    signature = sign(body, now)
    {
      ["#{body} ", headers] => :signature_mismatch,
      [body, headers(sign(body, now, "other"))] => :signature_mismatch,
      [body, {}] => :signature_header_missing,
      [body, headers("")] => :signature_header_missing,
      [body, headers.merge("x-lettermint-signature" => "x")] => :signature_header_malformed,
      [body, { "X-Lettermint-Signature" => signature }] => :delivery_header_missing,
      [body, headers(signature, "1")] => :delivery_timestamp_mismatch,
      [body, headers.merge("x-lettermint-delivery" => "1")] => :delivery_timestamp_mismatch,
      ["", headers] => :body_invalid,
      [{}, headers] => :body_invalid
    }.each { |arguments, expected| expect(reason { webhook.verify(*arguments) }).to eq(expected) }
  end

  it "rejects malformed signature headers" do
    hex = "0" * 64
    ["v1=#{hex}", "t=1", "t=1,v1=abc", "t=1,t=1,v1=#{hex}", "t=x,v1=#{hex}", "t=,v1=#{hex}", "t,v1=#{hex}",
     "t=1é,v1=#{hex}",
     "t=99999999999999999,v1=#{hex}", "t=9999999999999999,v1=#{hex}", "t=1,v1=#{hex}\n0"].each do |signature|
      expect(reason { webhook.verify_signature(body, signature) }).to eq(:signature_header_malformed), signature
    end
  end

  it "checks the age in both directions" do
    [-301, 301].each do |offset|
      expect(reason { webhook.verify_signature(body, sign(body, now + offset)) }).to eq(:timestamp_out_of_tolerance)
    end
    allow(Time).to receive(:now).and_return(Time.at(1000))
    expect(described_class.new(secret, tolerance: 0).verify_signature(body, sign(body, 1000), 1000).id).to eq("1")
    expect(webhook.verify_signature(body, sign(body, 1300)).id).to eq("1")
  end

  it "rejects a signed body that is not a JSON object" do
    ["not json", "[]", "\xFF"].each do |text|
      error = error_of { webhook.verify_signature(text, sign(text.b, now)) }
      expect(error).to have_attributes(reason: :payload_invalid, cause: nil)
    end
  end

  it "rejects invalid arguments" do
    expect { described_class.new("") }.to raise_error(Lettermint::ConfigError)
    expect { described_class.new(nil) }.to raise_error(Lettermint::ConfigError)
    [-1, 1.5, nil].each { |tolerance| expect { described_class.new("a", tolerance:) }.to raise_error(Lettermint::ConfigError) }
    expect { webhook.verify(body, sign(body, now)) }.to raise_error(Lettermint::ConfigError, /verify_signature/)
    expect { webhook.verify(body, nil) }.to raise_error(Lettermint::ConfigError)
  end

  it "does not show the secret" do
    expect(webhook.inspect).to eq("#<Lettermint::Webhook tolerance=300>")
    expect { Marshal.dump(webhook) }.to raise_error(TypeError)
  end
end
