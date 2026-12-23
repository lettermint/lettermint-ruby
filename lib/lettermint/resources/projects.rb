# frozen_string_literal: true

require_relative "../resource"
require_relative "report_forwarding"
require_relative "project_api_tokens"
require_relative "tracking_domain"

module Lettermint
  module Resources
    # Projects. Uses the team token.
    class Projects < Resource
      # @return [ReportForwarding] report forwarding of a project
      attr_reader :report_forwarding

      # @return [ProjectApiTokens] the API tokens of a project
      attr_reader :api_tokens

      # @return [TrackingDomain] the custom tracking domain of a project
      attr_reader :tracking_domain

      # @api private
      def initialize(transport)
        super
        @report_forwarding = ReportForwarding.new(transport)
        @api_tokens = ProjectApiTokens.new(transport)
        @tracking_domain = TrackingDomain.new(transport)
      end

      # Lists projects, one page at a time.
      #
      # @param query [Hash] see {Types::ListProjectsQuery}
      # @return [Types::ListProjectsResponse]
      def list(timeout: nil, **query)
        request("GET /projects", "projects.list", query:, timeout:)
      end

      # Yields every project, and requests the next pages as needed.
      #
      # @param query [Hash] see {Types::ListProjectsQuery}
      # @yieldparam item [Types::ProjectListData]
      # @return [self, Enumerator<Types::ProjectListData>] an Enumerator when no block is given
      def each(timeout: nil, **query, &)
        paginate("GET /projects", "projects.each", query:, timeout:, &)
      end

      # Creates a project. The response holds its sending token (`api_token`) once.
      #
      # @param params [Hash] see {Types::StoreProjectData}
      # @return [Types::ProjectCreatedData]
      def create(timeout: nil, **params)
        request("POST /projects", "projects.create", body: params, timeout:)
      end

      # Returns a project.
      #
      # @param query [Hash] see {Types::GetProjectQuery}
      # @return [Types::ProjectData]
      def retrieve(project_id, timeout: nil, **query)
        request("GET /projects/{projectId}", "projects.retrieve", path: { "projectId" => project_id }, query:, timeout:)
      end

      # Updates a project.
      #
      # @param params [Hash] see {Types::UpdateProjectData}
      # @return [Types::ProjectMutationResponse]
      def update(project_id, timeout: nil, **params)
        request("PUT /projects/{projectId}", "projects.update",
                path: { "projectId" => project_id }, body: params, timeout:)
      end

      # Deletes a project.
      #
      # @return [Types::MessageResponse]
      def delete(project_id, timeout: nil)
        request("DELETE /projects/{projectId}", "projects.delete", path: { "projectId" => project_id }, timeout:)
      end

      # Rotates the legacy sending token of the project.
      #
      # @deprecated Use {#api_tokens} to list, create or delete specific tokens.
      #
      # @return [Types::RotateProjectTokenResponse]
      def rotate_token(project_id, timeout: nil)
        request("POST /projects/{projectId}/rotate-token", "projects.rotate_token",
                path: { "projectId" => project_id }, timeout:)
      end
    end
  end
end
