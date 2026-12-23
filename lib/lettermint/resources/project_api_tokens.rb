# frozen_string_literal: true

require_relative "../resource"

module Lettermint
  module Resources
    # The API tokens (sending tokens) of a project. Uses the team token.
    class ProjectApiTokens < Resource
      # Lists the API tokens of a project, one page at a time.
      #
      # The list holds token metadata only; a token's value is only returned when it is created.
      #
      # @param query [Hash] see {Types::ListProjectApiTokensQuery}
      # @return [Types::ListProjectApiTokensResponse]
      def list(project_id, timeout: nil, **query)
        request("GET /projects/{projectId}/api-tokens", "projects.api_tokens.list",
                path: { "projectId" => project_id }, query:, timeout:)
      end

      # Yields every API token of a project, and requests the next pages as needed.
      #
      # @param query [Hash] see {Types::ListProjectApiTokensQuery}
      # @yieldparam item [Types::ProjectApiToken]
      # @return [self, Enumerator<Types::ProjectApiToken>] an Enumerator when no block is given
      def each(project_id, timeout: nil, **query, &)
        paginate("GET /projects/{projectId}/api-tokens", "projects.api_tokens.each",
                 path: { "projectId" => project_id }, query:, timeout:, &)
      end

      # Creates an API token for a project.
      #
      # The response holds the token value (`data.token`) only once: store it, it cannot be read again. Use it to send
      # through the API, or as the SMTP password when SMTP is enabled for the project (`smtp` then holds the SMTP
      # settings, otherwise `nil`). `short_token: true` creates a shorter token for devices that limit password
      # length.
      #
      # @param params [Hash] see {Types::StoreProjectApiTokenData}
      # @return [Types::ProjectApiTokenCreatedResponse]
      def create(project_id, timeout: nil, **params)
        request("POST /projects/{projectId}/api-tokens", "projects.api_tokens.create",
                path: { "projectId" => project_id }, body: params, timeout:)
      end

      # Deletes an API token of a project. The token stops working immediately.
      #
      # @return [Types::MessageResponse]
      def delete(project_id, token_id, timeout: nil)
        request("DELETE /projects/{projectId}/api-tokens/{tokenId}", "projects.api_tokens.delete",
                path: { "projectId" => project_id, "tokenId" => token_id }, timeout:)
      end
    end
  end
end
