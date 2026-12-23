# frozen_string_literal: true

require_relative "../resource"

module Lettermint
  module Resources
    # The deliveries of a webhook. Uses the team token.
    class WebhookDeliveries < Resource
      # Lists the deliveries of a webhook, one page at a time.
      #
      # @param query [Hash] see {Types::ListWebhookDeliveriesQuery}
      # @return [Types::ListWebhookDeliveriesResponse]
      def list(webhook_id, timeout: nil, **query)
        request("GET /webhooks/{webhookId}/deliveries", "webhooks.deliveries.list",
                path: { "webhookId" => webhook_id }, query:, timeout:)
      end

      # Yields every delivery of a webhook, and requests the next pages as needed.
      #
      # @param query [Hash] see {Types::ListWebhookDeliveriesQuery}
      # @yieldparam item [Types::WebhookDeliveryListData]
      # @return [self, Enumerator<Types::WebhookDeliveryListData>] an Enumerator when no block is given
      def each(webhook_id, timeout: nil, **query, &)
        paginate("GET /webhooks/{webhookId}/deliveries", "webhooks.deliveries.each",
                 path: { "webhookId" => webhook_id }, query:, timeout:, &)
      end

      # Returns a delivery.
      #
      # @return [Types::WebhookDeliveryData]
      def retrieve(webhook_id, delivery_id, timeout: nil)
        request("GET /webhooks/{webhookId}/deliveries/{deliveryId}", "webhooks.deliveries.retrieve",
                path: { "webhookId" => webhook_id, "deliveryId" => delivery_id }, timeout:)
      end

      # Sends the original payload of the delivery to the webhook again now.
      #
      # The retry counts as a delivery attempt; when it fails with a retryable error, the automatic retries continue.
      # Raises a {ConflictError} when the webhook is disabled, the delivery cannot be retried or a retry is in
      # progress.
      #
      # @return [Types::RetryWebhookDeliveryResponse]
      def retry(webhook_id, delivery_id, timeout: nil)
        request("POST /webhooks/{webhookId}/deliveries/{deliveryId}/retry", "webhooks.deliveries.retry",
                path: { "webhookId" => webhook_id, "deliveryId" => delivery_id }, timeout:)
      end
    end
  end
end
