# frozen_string_literal: true

require_relative "../resource"

module Lettermint
  module Resources
    # The suppression list. Uses the team token.
    class Suppressions < Resource
      # Lists suppressions, one page at a time.
      #
      # @param query [Hash] see {Types::ListSuppressionsQuery}
      # @return [Types::ListSuppressionsResponse]
      def list(timeout: nil, **query)
        request("GET /suppressions", "suppressions.list", query:, timeout:)
      end

      # Yields every suppression, and requests the next pages as needed.
      #
      # @param query [Hash] see {Types::ListSuppressionsQuery}
      # @yieldparam item [Types::SuppressedRecipientData]
      # @return [self, Enumerator<Types::SuppressedRecipientData>] an Enumerator when no block is given
      def each(timeout: nil, **query, &)
        paginate("GET /suppressions", "suppressions.each", query:, timeout:, &)
      end

      # Adds email addresses or domains to the suppression list.
      #
      # @param params [Hash] see {Types::StoreSuppressionData}
      # @return [Types::SuppressionStoreResponse]
      def create(timeout: nil, **params)
        request("POST /suppressions", "suppressions.create", body: params, timeout:)
      end

      # Removes a suppression.
      #
      # @return [Types::DeleteSuppressionResponse]
      def delete(suppression_id, timeout: nil)
        request("DELETE /suppressions/{suppressionId}", "suppressions.delete",
                path: { "suppressionId" => suppression_id }, timeout:)
      end
    end
  end
end
