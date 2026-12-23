# frozen_string_literal: true

module Lettermint
  # A credential that does not show up in `inspect`, JSON, YAML, `instance_variables` or dumps.
  #
  # @api private
  class Secret
    REDACTED = "[redacted]"

    def initialize(value)
      value = value.dup.freeze
      # A closure, so that no instance variable holds the credential.
      @reveal = -> { value }
      freeze
    end

    def reveal
      @reveal.call
    end

    def inspect
      REDACTED
    end
    alias to_s inspect

    def to_json(*)
      REDACTED.to_json
    end

    def as_json(*)
      REDACTED
    end

    def encode_with(coder)
      coder.scalar = REDACTED
    end

    def marshal_dump
      raise TypeError, "Lettermint credentials cannot be dumped"
    end
  end
end
