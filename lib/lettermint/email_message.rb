# frozen_string_literal: true

require_relative "attachment"
require_relative "errors"
require_relative "wire"

module Lettermint
  # Checks an email and converts it to the API's format.
  #
  # @api private
  module EmailMessage
    RECIPIENTS = %w[to cc bcc reply_to].freeze
    TAG_NAME = /\A[A-Za-z0-9_-]{1,32}\z/
    TAG_VALUE = /\A[A-Za-z0-9_-]{1,64}\z/
    MAX_TAGS = 20
    private_constant :RECIPIENTS, :TAG_NAME, :TAG_VALUE, :MAX_TAGS

    module_function

    # A new Hash with String keys. Fields that are `nil` are left out, and a single recipient
    # becomes a list. `prefix` is the position in a batch, such as `messages[2]`.
    def build(message, prefix = nil)
      field = prefix || "message"
      raise ClientValidationError.new("An email must be a Hash or a builder.", field:) unless message.is_a?(Hash)

      wire = message.transform_keys(&:to_s).compact
      RECIPIENTS.each { |name| wire[name] = [wire[name]] if wire[name].is_a?(String) }
      attachments = wire.delete("attachments")
      wire = wire.to_h { |name, value| [name, Wire.plain(value, at(prefix, name))] }
      check_tags(wire["tags"], wire["tag"], at(prefix, "tags"))
      wire["attachments"] = build_attachments(attachments, at(prefix, "attachments")) unless attachments.nil?
      wire
    end

    def at(prefix, name)
      prefix ? "#{prefix}.#{name}" : name
    end
    private_class_method :at

    def build_attachments(attachments, field)
      fail_with(field, "Attachments must be an Array.") unless attachments.is_a?(Array)
      attachments.each_with_index.map do |attachment, index|
        position = "#{field}[#{index}]"
        unless attachment.is_a?(Attachment) || attachment.is_a?(Hash)
          fail_with(position, "An attachment must be a Lettermint::Attachment or a Hash.")
        end
        wire = Wire.plain(attachment.to_h, position).compact
        problem = Attachment.problem(wire["filename"], wire["content"])
        fail_with(position, problem) if problem
        wire
      end
    end
    private_class_method :build_attachments

    def check_tags(tags, legacy_tag, field)
      return if tags.nil?

      fail_with(field, "Message tags must be an Array of { name:, value: } hashes.") unless tags.is_a?(Array)
      check_tag_count(tags.length, legacy_tag, field)
      tags.each { |tag| check_tag(tag, field) }
      fail_with(field, "Message tag names must be unique (case-sensitive).") if tags.uniq { |tag| tag["name"] } != tags
    end
    private_class_method :check_tags

    def check_tag_count(count, legacy_tag, field)
      if legacy_tag.to_s.empty?
        fail_with(field, "No more than #{MAX_TAGS} message tags are permitted.") if count > MAX_TAGS
      elsif count > MAX_TAGS - 1
        fail_with(field, "A legacy tag and no more than #{MAX_TAGS - 1} message tags are permitted.")
      end
    end
    private_class_method :check_tag_count

    def check_tag(tag, field)
      name, value = tag.values_at("name", "value") if tag.is_a?(Hash)
      unless name.is_a?(String) && value.is_a?(String)
        fail_with(field, "Message tags must be { name:, value: } hashes with String values.")
      end
      fail_with(field, "Message tag names must match ^[A-Za-z0-9_-]{1,32}$.") unless TAG_NAME.match?(name)
      if name.downcase.start_with?("__lettermint")
        fail_with(field, "Message tag names must not start with __lettermint.")
      end
      fail_with(field, "Message tag values must match ^[A-Za-z0-9_-]{1,64}$.") unless TAG_VALUE.match?(value)
    end
    private_class_method :check_tag

    def fail_with(field, message)
      raise ClientValidationError.new(message, field:)
    end
    private_class_method :fail_with
  end
end
