# frozen_string_literal: true

require_relative "attachment"
require_relative "errors"

module Lettermint
  # Converts a `Mail::Message` to the arguments of {Emails#deliver}.
  #
  # @api private
  class MailMessage
    OPTIONS = %i[route tag tags metadata settings scheduled_at sandbox_result idempotency_key].freeze
    # Fields that are not custom headers: they have their own argument, or Lettermint sets them.
    STANDARD_HEADERS = %w[
      from sender to cc bcc reply-to subject date return-path mime-version
      content-type content-transfer-encoding content-disposition content-id content-description lettermint
    ].freeze
    # The headers of the SMTP relay. The API does not read these from the `headers` of an email.
    CONTROL_HEADERS = {
      "x-lettermint-route" => :route,
      "x-lettermint-sandbox-result" => :sandbox_result,
      "x-lm-scheduled-at" => :scheduled_at,
      "x-lm-tag" => :tag,
      "idempotency-key" => :idempotency_key
    }.freeze
    SETTING_HEADERS = {
      "x-lm-override-track-opens" => :track_opens,
      "x-lm-override-track-clicks" => :track_clicks,
      "x-lm-override-tls" => :tls
    }.freeze
    METADATA_HEADER = /\Ax-lm-metadata-(.+)\z/i
    PRESERVE_HEADER = "X-LM-Preserve-Message-ID"
    private_constant :OPTIONS, :STANDARD_HEADERS, :CONTROL_HEADERS, :SETTING_HEADERS, :METADATA_HEADER,
                     :PRESERVE_HEADER

    def initialize(mail)
      @mail = mail
    end

    def to_h
      @text = @html = nil
      @attachments = []
      @headers = {}
      @fields = {}
      read_part(@mail)
      @mail.header_fields.each { |field| read_header(field.name, field.decoded.to_s) }

      { from: addresses(:from).first, to: addresses(:to), cc: addresses(:cc), bcc: addresses(:bcc),
        reply_to: addresses(:reply_to), subject: @mail.subject, text: @text, html: @html,
        attachments: @attachments, headers: @headers }
        .reject { |_, value| value.respond_to?(:empty?) && !value.is_a?(String) && value.empty? }
        .merge(@fields, options)
    end

    def preserve_message_id?
      %w[true 1].include?(@mail[PRESERVE_HEADER]&.decoded.to_s.strip.downcase)
    end

    private

    # The `lettermint:` argument of a mailer. It is stored as a header field that holds the Hash.
    def options
      field = @mail[:lettermint]
      return {} if field.nil?

      options = field.unparsed_value
      raise ClientValidationError.new("lettermint must be a Hash.", field: "lettermint") unless options.is_a?(Hash)

      options = options.transform_keys(&:to_sym)
      unknown = options.keys - OPTIONS
      return options if unknown.empty?

      raise ClientValidationError.new("Unknown lettermint option: #{unknown.join(", ")}. " \
                                      "Use #{OPTIONS.join(", ")}.", field: "lettermint")
    end

    # Addresses with their display names. A field that Mail cannot parse is sent as it is, so that
    # the API reports it.
    def addresses(name)
      field = @mail[name]
      return [] if field.nil?

      field.respond_to?(:formatted) ? field.formatted : [field.decoded]
    end

    def read_header(name, value)
      key = name.downcase
      if (match = METADATA_HEADER.match(name))
        (@fields[:metadata] ||= {})[match[1]] = value
      elsif key == "x-lm-tags"
        (@fields[:tags] ||= []).concat(tags(value))
      elsif CONTROL_HEADERS.key?(key)
        @fields[CONTROL_HEADERS[key]] = value
      elsif SETTING_HEADERS.key?(key)
        (@fields[:settings] ||= {})[SETTING_HEADERS[key]] = setting(value)
      elsif !STANDARD_HEADERS.include?(key) && (key != "message-id" || preserve_message_id?)
        @headers[name] = [@headers[name], value].compact.join(", ")
      end
    end

    # `campaign=welcome, environment=production`
    def tags(value)
      value.split(",", -1).map do |pair|
        name, tag_value = pair.strip.split("=", 2)
        { name: name.to_s, value: tag_value.to_s }
      end
    end

    def setting(value)
      value = value.strip.downcase
      { "true" => true, "1" => true, "false" => false, "0" => false }.fetch(value, value)
    end

    def read_part(part)
      if part.multipart? || part.parts.any?
        part.parts.each { |child| read_part(child) }
      elsif part.attachment?
        attach(part, part.filename)
      elsif part.mime_type == "text/html" && @html.nil?
        @html = part.decoded
      elsif [nil, "text/plain"].include?(part.mime_type) && @text.nil?
        @text = part.decoded
      else
        attach(part, ("invite.ics" if part.mime_type == "text/calendar"))
      end
    end

    def attach(part, filename)
      if filename.to_s.empty?
        raise ClientValidationError.new("The API needs a filename for the #{part.mime_type} part of this email.",
                                        field: "attachments")
      end

      @attachments << Attachment.from_bytes(filename, part.body.decoded,
                                            content_type: content_type(part), content_id: content_id(part))
    end

    # Only for inline files: with a Content-ID, the API sends a file as an inline image.
    def content_id(part)
      part.content_id&.delete("<>") if part.content_disposition.to_s.match?(/\Ainline/i)
    end

    # The media type with its parameters, such as the `method` of a calendar invitation.
    def content_type(part)
      parameters = (part.content_type_parameters || {}).reject { |name, _| %w[name filename].include?(name.downcase) }
      [part.mime_type, *parameters.map { |name, value| "#{name}=#{value}" }].join("; ") if part.mime_type
    end
  end
end
