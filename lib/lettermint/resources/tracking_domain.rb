# frozen_string_literal: true

require_relative "../resource"

module Lettermint
  module Resources
    # The custom tracking domain of a project, for open and click tracking links. Uses the team token.
    class TrackingDomain < Resource
      # Returns the custom tracking domain and whether its CNAME record is verified.
      #
      # `domain` is `nil` when the project uses the Lettermint tracking domain.
      #
      # @return [Types::ProjectTrackingDomain]
      def retrieve(project_id, timeout: nil)
        request("GET /projects/{projectId}/tracking-domain", "projects.tracking_domain.retrieve",
                path: { "projectId" => project_id }, timeout:)
      end

      # Sets or replaces the custom tracking domain.
      #
      # Add a CNAME record for the domain that points to `cname_target`. Lettermint checks it in the background, or
      # call {#verify} to check it now. Tracking links keep using the Lettermint tracking domain until the domain is
      # verified. Needs a plan with custom tracking domains.
      #
      # @param params [Hash] see {Types::UpdateProjectTrackingDomainData}
      # @return [Types::ProjectTrackingDomainMutationResponse]
      def update(project_id, timeout: nil, **params)
        request("PUT /projects/{projectId}/tracking-domain", "projects.tracking_domain.update",
                path: { "projectId" => project_id }, body: params, timeout:)
      end

      # Removes the custom tracking domain.
      #
      # Tracking links use the Lettermint tracking domain again.
      #
      # @return [nil]
      def delete(project_id, timeout: nil)
        request("DELETE /projects/{projectId}/tracking-domain", "projects.tracking_domain.delete",
                path: { "projectId" => project_id }, timeout:)
      end

      # Checks the CNAME record of the custom tracking domain now.
      #
      # When the record is missing, points to another target or the DNS lookup failed, the API answers HTTP 422: a
      # {ValidationError} whose `body` holds the same verification response (`body["data"]["temporary_error"]` is
      # `true` when the lookup failed; try again later).
      #
      # @return [Types::ProjectTrackingDomainVerificationResponse]
      def verify(project_id, timeout: nil)
        request("POST /projects/{projectId}/tracking-domain/verify", "projects.tracking_domain.verify",
                path: { "projectId" => project_id }, timeout:)
      end
    end
  end
end
