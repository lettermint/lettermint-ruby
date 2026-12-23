# frozen_string_literal: true

require_relative "../resource"

module Lettermint
  module Resources
    # Team API tokens. Uses the team token.
    class TeamApiTokens < Resource
      # Lists the API tokens of the team, one page at a time.
      #
      # The list holds token metadata only; a token's value is only returned when it is created.
      #
      # @param query [Hash] see {Types::ListTeamApiTokensQuery}
      # @return [Types::ListTeamApiTokensResponse]
      def list(timeout: nil, **query)
        request("GET /team/api-tokens", "team.api_tokens.list", query:, timeout:)
      end

      # Yields every team API token, and requests the next pages as needed.
      #
      # @param query [Hash] see {Types::ListTeamApiTokensQuery}
      # @yieldparam item [Types::TeamApiToken]
      # @return [self, Enumerator<Types::TeamApiToken>] an Enumerator when no block is given
      def each(timeout: nil, **query, &)
        paginate("GET /team/api-tokens", "team.api_tokens.each", query:, timeout:, &)
      end

      # Creates a team API token.
      #
      # The new token can only have abilities that the requesting token has. It copies the requesting token's IP
      # allowlist, and it can't outlive the requesting token (`expires_at` defaults to its expiry). The response holds
      # the token value (`data.token`) only once: store it, it cannot be read again.
      #
      # @param params [Hash] see {Types::StoreTeamApiTokenData}
      # @return [Types::TeamApiTokenCreatedResponse]
      def create(timeout: nil, **params)
        request("POST /team/api-tokens", "team.api_tokens.create", body: params, timeout:)
      end

      # Renames a team API token or replaces its abilities.
      #
      # `abilities` replaces the token's complete list. A token can only change tokens whose abilities it also has,
      # and only to abilities it has (HTTP 403 otherwise). To add abilities, the changed token must be limited to the
      # requesting token's IP allowlist and must not expire after it. Leave a field out to keep it. The token value is
      # not returned again.
      #
      # @param params [Hash] see {Types::UpdateTeamApiTokenData}
      # @return [Types::TeamApiToken]
      def update(token_id, timeout: nil, **params)
        request("PUT /team/api-tokens/{tokenId}", "team.api_tokens.update",
                path: { "tokenId" => token_id }, body: params, timeout:)
      end

      # Deletes a team API token. The token stops working immediately.
      #
      # A token can only delete tokens whose abilities it also has.
      #
      # @return [Types::MessageResponse]
      def delete(token_id, timeout: nil)
        request("DELETE /team/api-tokens/{tokenId}", "team.api_tokens.delete",
                path: { "tokenId" => token_id }, timeout:)
      end
    end
  end
end
