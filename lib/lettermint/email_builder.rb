# frozen_string_literal: true

require_relative "email_message"

module Lettermint
  # An immutable email builder, created by {Emails#compose}.
  #
  # Every setter returns a new builder and leaves this one unchanged, so a base builder can be
  # shared and reused, also between threads:
  #
  #     welcome = lettermint.emails.compose.from("Acme <hello@acme.com>").subject("Welcome")
  #     welcome.to("jane@example.com").html("<p>Hi Jane</p>").deliver
  #
  # A setter replaces the earlier value, and `nil` removes it. Only {#attach} appends.
  class EmailBuilder
    # @api private
    def initialize(emails, message)
      @emails = emails
      @message = deep_freeze(EmailMessage.build(message))
      freeze
    end

    # The sender, for example `Acme <hello@acme.com>`.
    # @return [EmailBuilder]
    def from(address) = with("from", address)

    # Replaces the recipients.
    # @param addresses [Array<String>]
    # @return [EmailBuilder]
    def to(*addresses) = with("to", addresses.flatten.compact)

    # Replaces the CC recipients.
    # @param addresses [Array<String>]
    # @return [EmailBuilder]
    def cc(*addresses) = with("cc", addresses.flatten.compact)

    # Replaces the BCC recipients.
    # @param addresses [Array<String>]
    # @return [EmailBuilder]
    def bcc(*addresses) = with("bcc", addresses.flatten.compact)

    # Replaces the Reply-To addresses.
    # @param addresses [Array<String>]
    # @return [EmailBuilder]
    def reply_to(*addresses) = with("reply_to", addresses.flatten.compact)

    # @return [EmailBuilder]
    def subject(subject) = with("subject", subject)

    # The HTML body.
    # @return [EmailBuilder]
    def html(html) = with("html", html)

    # The plain-text body.
    # @return [EmailBuilder]
    def text(text) = with("text", text)

    # Replaces the custom email headers.
    # @param headers [Hash{String => String}]
    # @return [EmailBuilder]
    def headers(headers) = with("headers", headers)

    # Replaces the metadata, which is stored with the email and not added as headers.
    # @param metadata [Hash{String => String}]
    # @return [EmailBuilder]
    def metadata(metadata) = with("metadata", metadata)

    # The legacy single tag.
    # @return [EmailBuilder]
    def tag(tag) = with("tag", tag)

    # Replaces the name/value tags: up to 20, or 19 with a legacy {#tag}.
    # @param tags [Array<Hash>] `[{ name: "campaign", value: "spring" }]`
    # @return [EmailBuilder]
    def tags(tags) = with("tags", tags)

    # The slug of the route to send through.
    # @return [EmailBuilder]
    def route(route) = with("route", route)

    # Schedules the delivery.
    # @param time [Time, String] a time, ISO 8601 text or English text such as `tomorrow 9am`
    # @return [EmailBuilder]
    def scheduled_at(time) = with("scheduled_at", time)

    # Settings for this email that override those of the route.
    # @param settings [Hash] see {Types::SendMailRequestSettings}
    # @return [EmailBuilder]
    def settings(settings) = with("settings", settings)

    # The result that a Sandbox project simulates for every recipient.
    # @param result [String] see {Types::SandboxResult}
    # @return [EmailBuilder]
    def sandbox_result(result) = with("sandbox_result", result)

    # Adds an attachment.
    # @param attachment [Attachment, Hash] a Hash has the API's format, with Base64 `content`
    # @return [EmailBuilder]
    def attach(attachment) = with("attachments", [*@message["attachments"], attachment])

    # @return [Hash{String => Object}] a copy of the email in the API's format
    def build
      EmailMessage.build(@message)
    end

    # Sends the email. The builder is unchanged and can be sent again.
    #
    # @param (see Emails#deliver)
    # @return [Types::SendMailResponse]
    def deliver(idempotency_key: nil, timeout: nil)
      @emails.deliver(**@message.transform_keys(&:to_sym), idempotency_key:, timeout:)
    end

    def ==(other)
      other.instance_of?(self.class) && other.build == @message
    end
    alias eql? ==

    def hash
      @message.hash
    end

    # @return [String] the email, without the content of attachments
    def inspect
      view = @message.dup
      view["attachments"] &&= view["attachments"].map do |attachment|
        attachment.merge("content" => "<#{attachment["content"].bytesize} Base64 characters>")
      end
      "#<#{self.class} #{view.inspect}>"
    end

    private

    def with(name, value)
      self.class.new(@emails, @message.merge(name => value))
    end

    def deep_freeze(value)
      case value
      when Hash then value.each_value { |item| deep_freeze(item) }
      when Array then value.each { |item| deep_freeze(item) }
      end
      value.freeze
    end
  end
end
