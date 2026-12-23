# frozen_string_literal: true

require "json"
require "time"

require_relative "api_object"
require_relative "errors"

module Lettermint
  # Turns an HTTP response into the result of a call, or raises the matching error.
  #
  # @api private
  module ResponseDecoder
    Response = Data.define(:status, :reason, :content_type, :retry_after, :body)
    ERRORS = {
      401 => AuthenticationError, 403 => PermissionDeniedError, 404 => NotFoundError,
      409 => ConflictError, 422 => ValidationError, 429 => RateLimitError
    }.freeze
    INVALID = Object.new.freeze
    private_constant :ERRORS, :INVALID

    module_function

    def decode(operation, response)
      case response.status
      when 200..299 then success(operation, response)
      when 300..399 then raise RedirectError, response.status
      when 400.. then raise failure(response)
      else unexpected(response, "answered with an unexpected HTTP status #{response.status}")
      end
    end

    # Seconds to wait, from a number of seconds or an HTTP date.
    def parse_retry_after(value)
      value = value.to_s.strip
      return value.to_i if value.match?(/\A[0-9]+\z/)

      [(Time.httpdate(value) - Time.now).ceil, 0].max
    rescue ArgumentError
      nil
    end

    def success(operation, response)
      type = operation.response[:type]
      return if type == :empty || [204, 205].include?(response.status)

      text = text(response)
      return text if type == :text

      answer = "answered with HTTP #{response.status} and"
      unexpected(response, "#{answer} an empty body where JSON was expected") if text.strip.empty?
      value = parse(text)
      unexpected(response, "#{answer} a body that is not valid JSON") if value.equal?(INVALID)
      APIObject.hydrate(operation.response[:cast], value)
    end
    private_class_method :success

    def failure(response)
      text = text(response)
      body = text.strip.empty? ? nil : parse(text)
      if body.equal?(INVALID)
        type = response.content_type[/\A[^;]+/]&.strip
        unexpected(response, "answered with HTTP #{response.status} and a body that is not JSON" \
                             "#{" (#{type})" if type}")
      end
      build_error(response, body)
    end
    private_class_method :failure

    def build_error(response, body)
      type = ERRORS.fetch(response.status) { response.status >= 500 ? ServerError : APIError }
      fields = body.is_a?(Hash) ? body : {}
      error = fields["error"].is_a?(Hash) ? fields["error"] : { "code" => fields["error"] }
      options = { status: response.status, code: string(error["code"]), details: error["details"], body: }
      options[:errors] = fields["errors"] if type == ValidationError && fields["errors"].is_a?(Hash)
      options[:retry_after] = parse_retry_after(response.retry_after) if [RateLimitError, ServerError].include?(type)
      message = string(error["message"]) || string(fields["message"]) || string(response.reason)
      type.new(message || "HTTP #{response.status}", **options)
    end
    private_class_method :build_error

    def string(value)
      value if value.is_a?(String) && !value.empty?
    end
    private_class_method :string

    def unexpected(response, problem)
      raise UnexpectedResponseError.new("The Lettermint API #{problem}.", status: response.status, body: text(response))
    end
    private_class_method :unexpected

    # Returns a marker instead of raising, so that the SDK's error has no `cause`.
    def parse(text)
      JSON.parse(text, freeze: true)
    rescue JSON::ParserError
      INVALID
    end
    private_class_method :parse

    # The body in UTF-8, decoded with the charset of the response.
    def text(response)
      charset = response.content_type[/charset\s*=\s*"?([\w.:-]+)/i, 1]
      text = response.body.dup.force_encoding(charset || Encoding::UTF_8)
      text.encode(Encoding::UTF_8, invalid: :replace, undef: :replace).scrub
    rescue ArgumentError, EncodingError
      response.body.dup.force_encoding(Encoding::UTF_8).scrub
    end
    private_class_method :text
  end
end
