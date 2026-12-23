# frozen_string_literal: true

require "json"
require "net/http"
require "openssl"
require "timeout"
require "zlib"

require_relative "api_object"
require_relative "config"
require_relative "connection_pool"
require_relative "errors"
require_relative "generated/operations"
require_relative "response_decoder"
require_relative "version"
require_relative "wire"

module Lettermint
  # Sends requests for the operations in {OPERATIONS}. Never retries and never follows redirects.
  #
  # @api private
  class Transport
    USER_AGENT = "lettermint-ruby/#{VERSION} ruby/#{RUBY_VERSION}".freeze
    NETWORK_ERRORS = [
      SocketError, SystemCallError, IOError, OpenSSL::SSL::SSLError, Zlib::Error,
      Net::ProtocolError, Net::HTTPBadResponse, Net::HTTPHeaderSyntaxError
    ].freeze

    # One checked request. The credential is a {Secret}.
    Call = Data.define(:label, :operation, :url, :headers, :credential, :body, :timeout)

    private_constant :NETWORK_ERRORS, :Call

    attr_reader :config

    def initialize(config)
      @config = config
      @pool = ConnectionPool.new(config.base_url, config.proxy)
    end

    # Sends a request and returns the decoded body.
    def request(key, label:, **)
      call = prepare(key, label:, **)
      response = exchange(call)
      raise response if response.is_a?(Error)

      ResponseDecoder.decode(call.operation, response)
    end

    # Checks a call without sending it. Raises {ConfigError} or {ClientValidationError}.
    def prepare(key, label:, path: {}, query: {}, body: nil, idempotency_key: nil, auth: nil, timeout: nil)
      operation = OPERATIONS.fetch(key)
      credential = config.auth_header(label, auth || operation.auth)
      query_string = Wire.query_string(query)
      url = config.base_url + expand(operation.path, path, label)
      call = Call.new(
        label:, operation:, credential:,
        url: query_string.empty? ? url : "#{url}?#{query_string}",
        headers: headers(operation, body, idempotency_key),
        body: body && JSON.generate(Wire.plain(body)),
        timeout: timeout.nil? ? config.timeout : Config.check_timeout(timeout)
      )
      raise ConfigError, "#{label}: the client is closed." if @pool.closed?

      call
    end

    def close
      @pool.close
    end

    def inspect
      "#<#{self.class}>"
    end

    private

    def headers(operation, body, idempotency_key)
      headers = { "Accept" => "application/json", "User-Agent" => USER_AGENT }
      headers["Idempotency-Key"] = check_idempotency_key(idempotency_key) unless idempotency_key.nil?
      if body
        headers["Content-Type"] = "application/json"
      elsif %w[POST PUT PATCH].include?(operation.http_method)
        headers["Content-Length"] = "0"
      end
      headers
    end

    def check_idempotency_key(value)
      return value if value.is_a?(String) && /\A[^\r\n\0]+\z/.match?(value.b)

      raise ClientValidationError.new("idempotency_key must be a non-empty string without line breaks.",
                                      field: "idempotency_key")
    end

    def expand(template, params, label)
      template.gsub(/\{(\w+)\}/) do
        name = Regexp.last_match(1)
        value = params[name]
        if !value.is_a?(String) || ["", ".", ".."].include?(value)
          raise ConfigError, "#{label}: #{name} must be a non-empty string other than \".\" and \"..\"."
        end

        value.b.gsub(/[^A-Za-z0-9\-._~]/n) { |byte| format("%%%02X", byte.ord) }
      end
    end

    # Net::HTTP limits each phase; the outer timeout covers the whole exchange, also when the
    # body arrives slowly.
    #
    # Returns errors instead of raising them in the rescue, so that they have no `cause`:
    # library errors can hold the request with its headers.
    def exchange(call)
      Timeout.timeout(call.timeout) { @pool.with(call.timeout) { |connection| perform(connection, call) } }
    rescue Timeout::Error
      TimeoutError.new(call.timeout)
    rescue *NETWORK_ERRORS => e
      detail = config.scrub("#{e.class}: #{e.message.dup.force_encoding(Encoding::UTF_8).scrub}")
      ConnectionError.new("#{call.label}: could not reach the Lettermint API (#{detail})")
    end

    def perform(connection, call)
      # Net::HTTP::Post and the like add a form Content-Type to a request without a body.
      request = Net::HTTPGenericRequest.new(call.operation.http_method, !call.body.nil?, true,
                                            URI.parse(call.url), call.headers)
      name, secret = call.credential
      request[name] = secret.reveal
      request.body = call.body
      response = connection.request(request)
      ResponseDecoder::Response.new(
        status: response.code.to_i,
        reason: response.message.to_s,
        content_type: response["content-type"].to_s,
        retry_after: response["retry-after"],
        body: response.body.to_s
      )
    end
  end
end
