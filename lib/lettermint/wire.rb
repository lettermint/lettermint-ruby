# frozen_string_literal: true

require "json"
require "time"
require "uri"

require_relative "api_object"
require_relative "errors"

module Lettermint
  # Converts Ruby values to the API's JSON and query string formats.
  #
  # @api private
  module Wire
    MAX_DEPTH = 100
    GROUP = /\A([^\[\]]+)\[([^\[\]]+)\]\z/
    private_constant :MAX_DEPTH, :GROUP

    module_function

    # A deep copy of `value` as plain JSON data: String keys, UTF-8 strings, times in ISO 8601.
    def plain(value, field = "body", depth = 0)
      raise ClientValidationError.new("#{field} is nested too deeply.", field:) if depth > MAX_DEPTH

      case value
      when nil, true, false, Integer then value
      when String, Symbol then utf8(value.to_s, field)
      when Float
        value.finite? ? value : raise(ClientValidationError.new("#{field} must be a finite number.", field:))
      when Time, Date then value.iso8601
      when Hash then value.to_h { |key, item| [utf8(key.to_s, field), plain(item, "#{field}.#{key}", depth + 1)] }
      when Array then value.each_with_index.map { |item, index| plain(item, "#{field}[#{index}]", depth + 1) }
      when APIObject then plain(value.to_h, field, depth)
      else raise ClientValidationError.new("#{field} cannot be a #{value.class}.", field:)
      end
    end

    # A UTF-8 copy. Text that was read as binary is UTF-8 in practice.
    def utf8(text, field)
      copy = text.encoding == Encoding::BINARY ? text.dup.force_encoding(Encoding::UTF_8) : text.encode(Encoding::UTF_8)
      raise EncodingError unless copy.valid_encoding?

      copy
    rescue EncodingError
      raise ClientValidationError.new("#{field} is not valid UTF-8 text.", field:), cause: nil
    end

    # Serializes a query in the API's bracket syntax: nested hashes use brackets (`page[size]=30`),
    # lists of scalars are comma-separated, lists of hashes are indexed (`filter[tags][0][name]=a`),
    # booleans are `1` and `0`, and `nil` values are left out. The encoding is that of an HTML form.
    def query_string(query)
      pairs = []
      query.each { |name, value| append(pairs, name.to_s, value) }
      URI.encode_www_form(pairs)
    end

    # A copy of `query` with the wire parameter `name` (`cursor` or `page[cursor]`) set.
    def with_query_param(query, name, value)
      query = query.transform_keys(&:to_s)
      return query.merge(name => value) unless (match = GROUP.match(name))

      group, key = match.captures
      current = query[group].is_a?(Hash) ? query[group].transform_keys(&:to_s) : {}
      query.except(name).merge(group => current.merge(key => value))
    end

    def append(pairs, name, value)
      case value
      when nil then nil
      when Hash then value.each { |key, item| append(pairs, "#{name}[#{key}]", item) }
      when Array
        if value.any? { |item| item.is_a?(Hash) || item.is_a?(Array) }
          value.each_with_index { |item, index| append(pairs, "#{name}[#{index}]", item) }
        elsif !value.compact.empty?
          pairs << [name, value.compact.map { |item| scalar(item, name) }.join(",")]
        end
      else pairs << [name, scalar(value, name)]
      end
    end
    private_class_method :append

    def scalar(value, name)
      case value
      when true then "1"
      when false then "0"
      when Float then value.finite? && value == value.to_i ? value.to_i.to_s : value.to_s
      else plain(value, name).to_s
      end
    end
    private_class_method :scalar
  end
end
