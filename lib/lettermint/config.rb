# frozen_string_literal: true

require "uri"

require_relative "errors"
require_relative "secret"

module Lettermint
  # The checked settings of a client. Tokens and the proxy URL are {Secret}s.
  #
  # @api private
  class Config
    # Team tokens also start with `lm_`, so this pattern is checked first.
    TEAM_TOKEN = /\Alm_team_[0-9A-Za-z]+\z/
    SENDING_TOKEN = /\Alm_[0-9A-Za-z]+\z/
    # The characters of a valid HTTP header value without spaces.
    HEADER_SAFE = /\A[\x21-\x7e]+\z/
    private_constant :TEAM_TOKEN, :SENDING_TOKEN, :HEADER_SAFE

    attr_reader :sending_token, :team_token, :base_url, :timeout, :proxy

    def initialize(token:, sending_token:, team_token:, base_url:, timeout:, proxy:)
      unless token.nil?
        raise ConfigError, "Pass a token or sending_token/team_token, not both." if sending_token || team_token

        token_kind(token) == :team ? team_token = token : sending_token = token
      end
      @sending_token = check_token("sending_token", sending_token)
      @team_token = check_token("team_token", team_token)
      raise ConfigError, "Pass sending_token, team_token or both." unless @sending_token || @team_token

      @base_url = check_base_url(base_url)
      @timeout = Config.check_timeout(timeout)
      @proxy = check_proxy(proxy)
      freeze
    end

    def self.check_timeout(value)
      value = value.to_f if value.respond_to?(:in_seconds) # an ActiveSupport duration, such as `10.seconds`
      return value if (value.is_a?(Integer) || (value.is_a?(Float) && value.finite?)) && value.positive?

      raise ConfigError, "timeout must be a positive number of seconds."
    end

    # The header that carries the token for `auth`. Never falls back to the other token.
    def auth_header(label, auth)
      if auth == :team || (auth == :either && team_token)
        secret = team_token || missing(label, "team_token")
        ["Authorization", Secret.new("Bearer #{secret.reveal}")]
      else
        ["x-lettermint-token", sending_token || missing(label, "sending_token")]
      end
    end

    # Removes the credentials from a message, in case a library echoes them.
    def scrub(text)
      secrets = [sending_token, team_token, proxy].grep(Secret)
      secrets.reduce(text) { |result, secret| result.gsub(secret.reveal, Secret::REDACTED) }
    end

    private

    # The error message never contains the token.
    def token_kind(token)
      return :team if token.is_a?(String) && TEAM_TOKEN.match?(token)
      return :sending if token.is_a?(String) && SENDING_TOKEN.match?(token)

      raise ConfigError, "Unrecognised token format; pass sending_token: or team_token: instead."
    end

    def check_token(option, token)
      return if token.nil?
      raise ConfigError, "#{option} must be a non-empty string." unless token.is_a?(String) && !token.empty?
      return Secret.new(token) if token.valid_encoding? && HEADER_SAFE.match?(token)

      raise ConfigError, "#{option} contains whitespace or characters that are not allowed in an HTTP header."
    end

    def missing(label, option)
      raise ConfigError, "#{label} needs #{option}; pass Lettermint::Client.new(#{option}: ...)."
    end

    def check_base_url(value)
      url = parse_url(value)
      raise ConfigError, "base_url must be an absolute http(s) URL." unless url
      if url.userinfo || url.query || url.fragment
        raise ConfigError, "base_url must not contain credentials, a query string or a fragment."
      end

      value.to_s.sub(%r{/+\z}, "").freeze
    end

    def check_proxy(value)
      return value if value.nil? || value == false

      url = parse_url(value)
      return Secret.new(value.to_s) if url&.scheme == "http"

      raise ConfigError, "proxy must be an http:// URL, or false to use no proxy."
    end

    def parse_url(value)
      url = URI.parse(value.to_s)
      url if url.is_a?(URI::HTTP) && !url.hostname.to_s.empty?
    rescue URI::InvalidURIError
      nil
    end
  end
end
