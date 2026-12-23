# frozen_string_literal: true

require "json"

module Lettermint
  # Base class of every object the API returns.
  #
  # Known fields have reader methods. The object keeps everything the API sent, so a field
  # that is newer than this SDK is available with `[]`:
  #
  #     domain = lettermint.domains.retrieve("9d0f...")
  #     domain.domain       # => "example.com"
  #     domain["domain"]    # => "example.com"
  #     domain.to_h         # => {"id" => "9d0f...", "domain" => "example.com", ...}
  #
  # Objects are immutable. An optional field that the API left out reads as `nil`; use {#key?}
  # to tell it apart from `null`.
  class APIObject
    REDACTED = "[redacted]"
    SENSITIVE = /(?:\A|_)(?:token|secret|password)\z/
    private_constant :REDACTED, :SENSITIVE

    class << self
      # Defines a reader. Used by the generated types.
      #
      # @api private
      def field(name, cast = nil)
        key = name.to_s.freeze
        own_casts[key] = cast
        define_method(name) { @attributes[key] }
      end

      # @api private
      def casts
        superclass <= APIObject ? superclass.casts.merge(own_casts) : own_casts
      end

      # Turns decoded JSON into objects. A value of another shape than expected stays as it is.
      #
      # @api private
      def hydrate(cast, value)
        case [cast, value]
        in [String, Hash] then Types.const_get(cast, false).new(value)
        in [[:list, inner], Array] then value.map { |item| hydrate(inner, item) }.freeze
        in [[:map, inner], Hash] then value.transform_values { |item| hydrate(inner, item) }.freeze
        else value
        end
      end

      private

      def own_casts
        @own_casts ||= {}
      end
    end

    # @param attributes [Hash] the decoded JSON object, with String or Symbol keys
    def initialize(attributes = {})
      casts = self.class.casts
      @attributes = attributes.to_h do |name, value|
        key = name.to_s
        [key, self.class.hydrate(casts[key], value)]
      end.freeze
      freeze
    end

    # @param name [String, Symbol]
    # @return [Object, nil] the value of a field, also when this SDK does not know the field
    def [](name)
      @attributes[name.to_s]
    end

    # @return [Boolean] whether the API sent the field
    def key?(name)
      @attributes.key?(name.to_s)
    end

    # @return [Object, nil] a nested value, as with `Hash#dig`
    def dig(name, *rest)
      value = self[name]
      rest.empty? || value.nil? ? value : value.dig(*rest)
    end

    # @return [Hash{String => Object}] the object as the API sent it, as a new plain Hash
    def to_h
      dump(@attributes)
    end

    # @return [String]
    def to_json(...)
      to_h.to_json(...)
    end

    # @api private
    def as_json(*)
      to_h
    end

    # Supports pattern matching: `case domain in { status: "verified" }`.
    #
    # @return [Hash{Symbol => Object}]
    def deconstruct_keys(keys)
      names = keys ? keys.map(&:to_s) & @attributes.keys : @attributes.keys
      names.to_h { |name| [name.to_sym, @attributes[name]] }
    end

    def ==(other)
      other.instance_of?(self.class) && other.attributes == @attributes
    end
    alias eql? ==

    def hash
      [self.class, @attributes].hash
    end

    # @return [String] the fields, with the values of tokens, secrets and passwords left out
    def inspect
      fields = @attributes.map { |name, value| " #{name}=#{redact(name, value).inspect}" }
      "#<#{self.class}#{fields.join(",")}>"
    end
    alias to_s inspect

    protected

    attr_reader :attributes

    private

    def dump(value)
      case value
      when APIObject then value.to_h
      when Hash then value.transform_values { |item| dump(item) }
      when Array then value.map { |item| dump(item) }
      when String then value.dup
      else value
      end
    end

    def redact(name, value)
      case value
      when String then SENSITIVE.match?(name) ? REDACTED : value
      when Hash then value.to_h { |key, item| [key, redact(key.to_s, item)] }
      when Array then value.map { |item| redact(name, item) }
      else value
      end
    end
  end
end
