# frozen_string_literal: true

require_relative "email_builder"
require_relative "email_message"
require_relative "resource"

module Lettermint
  # Sends email with the sending token. See {Client#emails}.
  #
  # Holds no message state: every call sends exactly what it is given.
  class Emails < Resource
    # Sends one email.
    #
    #     lettermint.emails.deliver(
    #       from: "Acme <hello@acme.com>",
    #       to: "jane@example.com",
    #       subject: "Welcome",
    #       html: "<p>Hi Jane</p>"
    #     )
    #
    # @param message [Hash] the fields of {Types::SendMailRequest}. `to`, `cc`, `bcc` and `reply_to`
    #   take one address or an Array, `scheduled_at` also takes a Time, and `attachments` takes
    #   {Attachment}s. Fields that are `nil` are left out.
    # @param idempotency_key [String, nil] sent as the `Idempotency-Key` header, so that a retry
    #   with the same key does not send the email again
    # @param timeout [Numeric, nil] seconds for this call
    # @return [Types::SendMailResponse]
    def deliver(idempotency_key: nil, timeout: nil, **message)
      sending_token!("emails.deliver")
      request("POST /send", "emails.deliver", body: EmailMessage.build(message), idempotency_key:, timeout:)
    end

    # Sends up to 500 emails in one request.
    #
    # `idempotency_key:` is the `Idempotency-Key` header of the whole request. Each email may
    # also have its own `idempotency_key` field: a retry then returns the original result of every
    # email that was accepted and sends only the rest. Emails are accepted in order. When one
    # fails, the emails before it may already be accepted, and `error.details["accepted"]` lists
    # them (`index` and `message_id`).
    #
    # @param messages [Array<Hash, EmailBuilder>] see {Types::SendBatchMailItem}
    # @return [Array<Types::SendMailResponse>]
    def deliver_batch(messages, idempotency_key: nil, timeout: nil)
      sending_token!("emails.deliver_batch")
      unless messages.is_a?(Array)
        raise ClientValidationError.new("deliver_batch takes an Array of emails.", field: "messages")
      end

      body = messages.each_with_index.map do |message, index|
        message.is_a?(EmailBuilder) ? message.build : EmailMessage.build(message, "messages[#{index}]")
      end
      request("POST /send/batch", "emails.deliver_batch", body:, idempotency_key:, timeout:)
    end

    # Starts an immutable email builder, empty or from the fields of an email.
    #
    # @param message [Hash] see {#deliver}
    # @return [EmailBuilder]
    def compose(**message)
      sending_token!("emails.compose")
      EmailBuilder.new(self, message)
    end

    # Checks the sending token.
    #
    # @return [String] `pong`
    def ping(timeout: nil)
      request("GET /ping", "emails.ping", auth: :sending, timeout:).strip
    end

    private

    # Reports a missing token before any problem with the email.
    def sending_token!(label)
      @transport.config.auth_header(label, :sending)
    end
  end
end
