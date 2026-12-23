# frozen_string_literal: true

require "json"
require "openssl"

require_relative "api_object"
require_relative "errors"
require_relative "secret"

module Lettermint
  # A verified webhook delivery. Read fields that are newer than this SDK with `[]`.
  class WebhookPayload < APIObject
    # @!attribute [r] id
    #   @return [String, nil] the ID of the delivery
    field :id
    # @!attribute [r] event
    #   @return [String] the event, for example `message.delivered`; see {Types::WebhookEvent}
    field :event
    # @!attribute [r] timestamp
    #   @return [String, nil] when the event occurred, in ISO 8601
    field :timestamp
    # @!attribute [r] data
    #   @return [Hash{String => Object}] the data of the event
    field :data
  end

  # Verifies webhook deliveries.
  #
  #     webhook = Lettermint::Webhook.new(ENV.fetch("LETTERMINT_WEBHOOK_SECRET"))
  #     event = webhook.verify(request.raw_post, request.headers) # Rails
  #     event = webhook.verify(request.body.read, request.env)    # Rack, Sinatra
  #
  # The signature is an HMAC-SHA256 of the signed timestamp and the raw body, so pass the body
  # exactly as it was received.
  class Webhook
    DEFAULT_TOLERANCE = 300
    SIGNATURE_HEADER = "x-lettermint-signature"
    DELIVERY_HEADER = "x-lettermint-delivery"
    MAX_TIMESTAMP = (2**53) - 1
    private_constant :MAX_TIMESTAMP

    # @return [Integer] the maximum age of a delivery in seconds
    attr_reader :tolerance

    # @param secret [String] the signing secret of the webhook, with its `whsec_` prefix
    # @param tolerance [Integer] the maximum difference in seconds between the signed timestamp and
    #   the current time, in either direction. `0` accepts only the current second; it does not
    #   disable the check.
    # @raise [ConfigError] when an argument is invalid
    def initialize(secret, tolerance: DEFAULT_TOLERANCE)
      unless secret.is_a?(String) && !secret.empty?
        raise ConfigError, "The webhook signing secret must be a non-empty string."
      end
      unless tolerance.is_a?(Integer) && !tolerance.negative?
        raise ConfigError, "tolerance must be a non-negative whole number of seconds."
      end

      @secret = Secret.new(secret)
      @tolerance = tolerance.to_i
      freeze
    end

    # Verifies a delivery from its raw body and request headers.
    #
    # @param raw_body [String]
    # @param headers [Hash, #each] the request headers, or a Rack environment. Names are case-insensitive.
    # @return [WebhookPayload]
    # @raise [WebhookVerificationError] when the delivery is not genuine
    def verify(raw_body, headers)
      signatures = header_values(headers, SIGNATURE_HEADER)
      reject(:signature_header_missing, "The X-Lettermint-Signature header is missing.") if signatures.empty?
      if signatures.length > 1
        reject(:signature_header_malformed, "The request has more than one X-Lettermint-Signature header.")
      end
      deliveries = header_values(headers, DELIVERY_HEADER)
      reject(:delivery_header_missing, "The X-Lettermint-Delivery header is missing.") if deliveries.empty?
      if deliveries.length > 1
        reject(:delivery_timestamp_mismatch, "The request has more than one X-Lettermint-Delivery header.")
      end
      verify_signature(raw_body, signatures.first, deliveries.first)
    end

    # Verifies a raw body against the value of the `X-Lettermint-Signature` header, for when the
    # other headers are not at hand.
    #
    # @param raw_body [String]
    # @param signature_header [String]
    # @param timestamp [String, Integer, nil] the value of `X-Lettermint-Delivery`. When given, it must
    #   equal the signed timestamp.
    # @return [WebhookPayload]
    # @raise [WebhookVerificationError] when the delivery is not genuine
    def verify_signature(raw_body, signature_header, timestamp = nil)
      if !signature_header.is_a?(String) || signature_header.strip.empty?
        reject(:signature_header_missing, "The X-Lettermint-Signature header is missing.")
      end
      signed_at, candidates = parse_signature(signature_header)
      if timestamp && timestamp.to_s.strip != signed_at
        reject(:delivery_timestamp_mismatch, "The X-Lettermint-Delivery header does not match the signed timestamp.")
      end
      body = check_body(raw_body)
      if (Time.now.to_i - signed_at.to_i).abs > tolerance
        reject(:timestamp_out_of_tolerance, "The signed timestamp is outside the allowed tolerance.")
      end
      reject(:signature_mismatch, "The webhook signature does not match.") unless genuine?(signed_at, body, candidates)
      parse_payload(body)
    end

    # @return [String] without the secret
    def inspect
      "#<#{self.class} tolerance=#{tolerance}>"
    end

    private

    def reject(reason, message)
      raise WebhookVerificationError.new(reason, message), cause: nil
    end

    def header_values(headers, name)
      unless headers.respond_to?(:each) && !headers.is_a?(String)
        raise ConfigError, "Webhook#verify takes the request headers; " \
                           "use Webhook#verify_signature for the value of the signature header."
      end

      values = []
      headers.each do |key, value|
        values.concat(Array(value)) if header_name(key) == name
      end
      values.map(&:to_s)
    end

    # `HTTP_X_LETTERMINT_SIGNATURE` is the name in a Rack environment.
    def header_name(key)
      key = key.to_s
      key = key.delete_prefix("HTTP_").tr("_", "-") if key.start_with?("HTTP_")
      key.downcase
    end

    # The signed timestamp and every `v1` signature of `t=<seconds>,v1=<hex>`.
    def parse_signature(header)
      malformed("it contains non-ASCII or control characters") unless header.b.match?(/\A[\x20-\x7e]*\z/n)
      entries = header.split(",").map { |part| part.strip.split("=", 2) }
      timestamp = check_timestamp(entries.filter_map { |key, value| value if key == "t" })
      signatures = entries.filter_map { |key, value| value if key == "v1" && value&.match?(/\A\h{64}\z/) }
      malformed("no v1 signature is present") if signatures.empty?
      [timestamp, signatures.map { |signature| [signature].pack("H*") }]
    end

    def check_timestamp(values)
      malformed("it has more than one timestamp") if values.length > 1
      malformed("the timestamp (t=) is missing") if values.empty?
      value = values.first
      return value if value.match?(/\A[0-9]{1,16}\z/) && value.to_i <= MAX_TIMESTAMP

      malformed("the timestamp is not a number of seconds")
    end

    def malformed(detail)
      reject(:signature_header_malformed, "The signature header is malformed: #{detail}.")
    end

    def check_body(raw_body)
      reject(:body_invalid, "Pass the raw request body as a String, not parsed JSON.") unless raw_body.is_a?(String)
      reject(:body_invalid, "The raw request body is empty.") if raw_body.empty?
      raw_body.b
    end

    # Compares every candidate in constant time.
    def genuine?(signed_at, body, candidates)
      expected = OpenSSL::HMAC.digest("SHA256", @secret.reveal, "#{signed_at}.".b << body)
      candidates.map { |candidate| OpenSSL.fixed_length_secure_compare(candidate, expected) }.any?
    end

    def parse_payload(body)
      payload = begin
        JSON.parse(body.dup.force_encoding(Encoding::UTF_8), freeze: true)
      rescue JSON::ParserError, EncodingError
        reject(:payload_invalid, "The webhook payload is not valid JSON.")
      end
      reject(:payload_invalid, "The webhook payload is not a JSON object.") unless payload.is_a?(Hash)
      WebhookPayload.new(payload)
    end
  end
end
