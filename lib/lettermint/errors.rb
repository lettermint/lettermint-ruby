# frozen_string_literal: true

module Lettermint
  # Base class of every error the SDK raises.
  #
  # No error carries request headers or API tokens.
  class Error < StandardError; end

  # The client was configured or called incorrectly: a missing or unrecognised token, a token
  # that the called method cannot use, or an invalid option or path parameter. Raised before
  # any request is made.
  class ConfigError < Error; end

  # The SDK rejected a request before sending it, for example because of invalid tags.
  # Unlike with {ValidationError}, the API never saw this request.
  class ClientValidationError < Error
    # @return [String, nil] the offending field, for example `tags` or `messages[2].tags`
    attr_reader :field

    def initialize(message, field: nil)
      super(message)
      @field = field
    end
  end

  # The API answered with an error status (4xx or 5xx) and a JSON or empty body.
  # Subclasses cover the common statuses; any other 4xx is a plain `APIError`.
  class APIError < Error
    # @return [Integer] the HTTP status code
    attr_reader :status
    # @return [String, nil] machine-readable code from `{"error": {"code"}}` or a string `error`
    attr_reader :code
    # @return [Object, nil] additional context from `{"error": {"details"}}`, if the API sent any
    attr_reader :details
    # @return [Object, nil] the decoded JSON error body; `nil` when the body was empty
    attr_reader :body

    def initialize(message, status:, code: nil, details: nil, body: nil)
      super(message)
      @status = status
      @code = code
      @details = details
      @body = body
    end

    # @return [String]
    def inspect
      "#<#{self.class} status=#{status} code=#{code.inspect} message=#{message.inspect}>"
    end
  end

  # HTTP 401: the token is missing, invalid or revoked.
  class AuthenticationError < APIError; end

  # HTTP 403: the token may not perform this action, or the plan lacks the feature.
  class PermissionDeniedError < APIError; end

  # HTTP 404: the resource does not exist or is not visible to the token.
  class NotFoundError < APIError; end

  # HTTP 409: the request conflicts with the current state, for example an `Idempotency-Key`
  # that was reused with a different body.
  class ConflictError < APIError; end

  # HTTP 422: the API rejected the request data.
  class ValidationError < APIError
    # @return [Hash{String => Array<String>}, nil] messages per field, when the API sent them
    attr_reader :errors

    def initialize(message, errors: nil, **)
      super(message, **)
      @errors = errors
    end
  end

  # HTTP 429: too many requests.
  class RateLimitError < APIError
    # @return [Integer, nil] seconds to wait, from the `Retry-After` header
    attr_reader :retry_after

    def initialize(message, retry_after: nil, **)
      super(message, **)
      @retry_after = retry_after
    end
  end

  # HTTP 5xx with a JSON or empty body.
  class ServerError < APIError
    # @return [Integer, nil] seconds to wait, from the `Retry-After` header, if the API sent one
    attr_reader :retry_after

    def initialize(message, retry_after: nil, **)
      super(message, **)
      @retry_after = retry_after
    end
  end

  # The request did not complete within the timeout, which covers connecting, sending and
  # reading the whole response. The API may still have processed the request.
  class TimeoutError < Error
    # @return [Numeric] the timeout in seconds
    attr_reader :timeout

    def initialize(timeout)
      super("The request to the Lettermint API timed out after #{format("%g", timeout)} seconds.")
      @timeout = timeout
    end
  end

  # The request could not be sent or the connection failed (DNS, TLS, refused, reset).
  # The message names the underlying error.
  class ConnectionError < Error; end

  # The response could not be decoded: an empty or non-JSON body where JSON was expected, or an
  # error status with a non-JSON body, such as a proxy's HTML error page.
  class UnexpectedResponseError < Error
    # @return [Integer] the HTTP status code
    attr_reader :status
    # @return [String] the first 200 characters of the response body
    attr_reader :body_excerpt

    def initialize(message, status:, body:)
      super(message)
      @status = status
      @body_excerpt = body.length > 200 ? "#{body[0, 200]}…" : body
    end
  end

  # The API answered with a redirect (3xx). Redirects are never followed, so that tokens are
  # never sent to another location.
  class RedirectError < Error
    # @return [Integer] the HTTP status code
    attr_reader :status

    def initialize(status)
      super("The Lettermint API answered with a redirect (HTTP #{status}). " \
            "Redirects are not followed; check the base_url option.")
      @status = status
    end
  end

  # A webhook delivery could not be verified. Reject the request; do not process its payload.
  class WebhookVerificationError < Error
    # The machine-readable reason: `:signature_header_missing`, `:signature_header_malformed`,
    # `:delivery_header_missing`, `:delivery_timestamp_mismatch`, `:timestamp_out_of_tolerance`,
    # `:signature_mismatch`, `:body_invalid` or `:payload_invalid`.
    #
    # @return [Symbol]
    attr_reader :reason

    def initialize(reason, message)
      super(message)
      @reason = reason
    end
  end
end
