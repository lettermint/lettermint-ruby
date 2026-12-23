# frozen_string_literal: true

require_relative "../resource"

module Lettermint
  module Resources
    # Sent and received messages. Uses the team token.
    #
    # {#reschedule}, {#cancel} and {#resend} use the sending token when no team token is configured.
    class Messages < Resource
      # Lists messages, one page at a time.
      #
      # @param query [Hash] see {Types::ListMessagesQuery}
      # @return [Types::ListMessagesResponse]
      def list(timeout: nil, **query)
        request("GET /messages", "messages.list", query:, timeout:)
      end

      # Yields every message, and requests the next pages as needed.
      #
      # @param query [Hash] see {Types::ListMessagesQuery}
      # @yieldparam item [Types::MessageListData]
      # @return [self, Enumerator<Types::MessageListData>] an Enumerator when no block is given
      def each(timeout: nil, **query, &)
        paginate("GET /messages", "messages.each", query:, timeout:, &)
      end

      # Returns a message.
      #
      # @return [Types::MessageData]
      def retrieve(message_id, timeout: nil)
        request("GET /messages/{messageId}", "messages.retrieve", path: { "messageId" => message_id }, timeout:)
      end

      # Lists the events of a message, one page at a time.
      #
      # @param query [Hash] see {Types::ListMessageEventsQuery}
      # @return [Types::ListMessageEventsResponse]
      def events(message_id, timeout: nil, **query)
        request("GET /messages/{messageId}/events", "messages.events",
                path: { "messageId" => message_id }, query:, timeout:)
      end

      # Yields every event of a message, and requests the next pages as needed.
      #
      # @param query [Hash] see {Types::ListMessageEventsQuery}
      # @yieldparam item [Types::MessageEventData]
      # @return [self, Enumerator<Types::MessageEventData>] an Enumerator when no block is given
      def each_event(message_id, timeout: nil, **query, &)
        paginate("GET /messages/{messageId}/events", "messages.each_event",
                 path: { "messageId" => message_id }, query:, timeout:, &)
      end

      # Returns the raw RFC 822 source.
      #
      # @return [String]
      def source(message_id, timeout: nil)
        request("GET /messages/{messageId}/source", "messages.source", path: { "messageId" => message_id }, timeout:)
      end

      # Returns the HTML body.
      #
      # @return [String]
      def html(message_id, timeout: nil)
        request("GET /messages/{messageId}/html", "messages.html", path: { "messageId" => message_id }, timeout:)
      end

      # Returns the plain-text body.
      #
      # @return [String]
      def text(message_id, timeout: nil)
        request("GET /messages/{messageId}/text", "messages.text", path: { "messageId" => message_id }, timeout:)
      end

      # Moves a scheduled message to another delivery time.
      #
      # @param params [Hash] see {Types::RescheduleMessageRequest}
      # @return [Types::ScheduledMessage]
      def reschedule(message_id, timeout: nil, **params)
        request("PATCH /messages/{messageId}", "messages.reschedule",
                path: { "messageId" => message_id }, body: params, timeout:)
      end

      # Cancels a scheduled message.
      #
      # @return [Types::ScheduledMessage]
      def cancel(message_id, timeout: nil)
        request("POST /messages/{messageId}/cancel", "messages.cancel", path: { "messageId" => message_id }, timeout:)
      end

      # Releases one quarantined inbound message for webhook delivery.
      #
      # @param idempotency_key [String, nil] sent as the `Idempotency-Key` header
      # @return [Types::ProcessInboundMessageResponse]
      def process(message_id, idempotency_key: nil, timeout: nil)
        request("POST /messages/{messageId}/process", "messages.process",
                path: { "messageId" => message_id }, idempotency_key:, timeout:)
      end

      # Sends the stored content of a sent message again, as a new message with its own ID.
      #
      # Every original recipient receives it again, unless you choose some of them with `recipients: [...]`. The new
      # message links to the original through `resent_from_message_id`. A message can be resent while its content is
      # retained (otherwise HTTP 410), at most 5 times in 24 hours.
      #
      # @param params [Hash] see {Types::ResendMessageRequest}
      # @param idempotency_key [String, nil] sent as the `Idempotency-Key` header
      # @return [Types::PendingSendMailResponse]
      def resend(message_id, idempotency_key: nil, timeout: nil, **params)
        request("POST /messages/{messageId}/resend", "messages.resend",
                path: { "messageId" => message_id }, body: (params unless params.empty?), idempotency_key:, timeout:)
      end
    end
  end
end
