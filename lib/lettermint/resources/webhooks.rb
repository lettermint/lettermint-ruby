# frozen_string_literal: true

require_relative "../resource"
require_relative "webhook_deliveries"

module Lettermint
  module Resources
    # Webhook endpoints. Uses the team token. To verify deliveries that you receive, use {Webhook}.
    class Webhooks < Resource
      # @return [WebhookDeliveries] the deliveries of a webhook
      attr_reader :deliveries

      # @api private
      def initialize(transport)
        super
        @deliveries = WebhookDeliveries.new(transport)
      end

      # Lists webhooks, one page at a time.
      #
      # @param query [Hash] see {Types::ListWebhooksQuery}
      # @return [Types::ListWebhooksResponse]
      def list(timeout: nil, **query)
        request("GET /webhooks", "webhooks.list", query:, timeout:)
      end

      # Yields every webhook, and requests the next pages as needed.
      #
      # @param query [Hash] see {Types::ListWebhooksQuery}
      # @yieldparam item [Types::WebhookListData]
      # @return [self, Enumerator<Types::WebhookListData>] an Enumerator when no block is given
      def each(timeout: nil, **query, &)
        paginate("GET /webhooks", "webhooks.each", query:, timeout:, &)
      end

      # Creates a webhook. The response holds its signing secret once.
      #
      # @param params [Hash] see {Types::StoreWebhookData}
      # @return [Types::WebhookSecretResponse]
      def create(timeout: nil, **params)
        request("POST /webhooks", "webhooks.create", body: params, timeout:)
      end

      # Returns a webhook.
      #
      # @return [Types::WebhookData]
      def retrieve(webhook_id, timeout: nil)
        request("GET /webhooks/{webhookId}", "webhooks.retrieve", path: { "webhookId" => webhook_id }, timeout:)
      end

      # Updates a webhook.
      #
      # @param params [Hash] see {Types::UpdateWebhookData}
      # @return [Types::WebhookMutationResponse]
      def update(webhook_id, timeout: nil, **params)
        request("PUT /webhooks/{webhookId}", "webhooks.update",
                path: { "webhookId" => webhook_id }, body: params, timeout:)
      end

      # Deletes a webhook.
      #
      # @return [Types::MessageResponse]
      def delete(webhook_id, timeout: nil)
        request("DELETE /webhooks/{webhookId}", "webhooks.delete", path: { "webhookId" => webhook_id }, timeout:)
      end

      # Sends a test delivery to the webhook.
      #
      # Without arguments, it sends a `webhook.test` event. Pass one of the webhook's events as `event:` to send a
      # sample of that event, and `email:` to choose the address in it (the recipient of an outbound message event,
      # the sender of an inbound event, or the suppressed address of a suppression event). A sample has the shape of
      # the real event, `"test": true` and IDs that do not exist.
      #
      # @param params [Hash] see {Types::TestWebhookData}
      # @return [Types::TestWebhookResponse]
      def test(webhook_id, timeout: nil, **params)
        request("POST /webhooks/{webhookId}/test", "webhooks.test",
                path: { "webhookId" => webhook_id }, body: (params unless params.empty?), timeout:)
      end

      # Replaces the signing secret. The response holds the new secret once.
      #
      # @return [Types::WebhookSecretResponse]
      def regenerate_secret(webhook_id, timeout: nil)
        request("POST /webhooks/{webhookId}/regenerate-secret", "webhooks.regenerate_secret",
                path: { "webhookId" => webhook_id }, timeout:)
      end
    end
  end
end
