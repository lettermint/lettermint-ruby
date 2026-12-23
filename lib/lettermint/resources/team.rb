# frozen_string_literal: true

require_relative "../resource"
require_relative "team_members"
require_relative "team_invites"
require_relative "team_api_tokens"

module Lettermint
  module Resources
    # The team of the token. Uses the team token.
    class Team < Resource
      # @return [TeamMembers] the members of the team
      attr_reader :members

      # @return [TeamInvites] pending invitations to the team
      attr_reader :invites

      # @return [TeamApiTokens] team API tokens
      attr_reader :api_tokens

      # @api private
      def initialize(transport)
        super
        @members = TeamMembers.new(transport)
        @invites = TeamInvites.new(transport)
        @api_tokens = TeamApiTokens.new(transport)
      end

      # Returns the team.
      #
      # @param query [Hash] see {Types::GetTeamQuery}
      # @return [Types::TeamData]
      def retrieve(timeout: nil, **query)
        request("GET /team", "team.retrieve", query:, timeout:)
      end

      # Updates the team.
      #
      # @param params [Hash] see {Types::UpdateTeamData}
      # @return [Types::TeamMutationResponse]
      def update(timeout: nil, **params)
        request("PUT /team", "team.update", body: params, timeout:)
      end

      # Returns the usage of the current and previous billing periods.
      #
      # @return [Types::TeamUsageDetailData]
      def usage(timeout: nil)
        request("GET /team/usage", "team.usage", timeout:)
      end

      # Lists the roles that can be assigned to members.
      #
      # @return [Types::TeamRoleListResponse]
      def roles(timeout: nil)
        request("GET /team/roles", "team.roles", timeout:)
      end

      # Returns a role.
      #
      # @return [Types::TeamRoleData]
      def retrieve_role(role_id, timeout: nil)
        request("GET /team/roles/{roleId}", "team.retrieve_role", path: { "roleId" => role_id }, timeout:)
      end

      # Creates a custom role.
      #
      # Needs a plan with custom roles. The permissions must include the permissions they depend on, and role names
      # are unique within the team.
      #
      # @param params [Hash] see {Types::CreateTeamRoleData}
      # @return [Types::TeamRoleData]
      def create_role(timeout: nil, **params)
        request("POST /team/roles", "team.create_role", body: params, timeout:)
      end

      # Replaces the name, description and permissions of a custom role.
      #
      # Built-in roles cannot be changed.
      #
      # @param params [Hash] see {Types::UpdateTeamRoleData}
      # @return [Types::TeamRoleData]
      def update_role(role_id, timeout: nil, **params)
        request("PUT /team/roles/{roleId}", "team.update_role", path: { "roleId" => role_id }, body: params, timeout:)
      end

      # Deletes a custom role. Built-in roles cannot be deleted.
      #
      # While the role is still assigned to members, invites or SCIM groups, pass `replacement_role_id:`, the role
      # that receives those assignments.
      #
      # @param query [Hash] see {Types::DeleteTeamRoleQuery}
      # @return [Types::MessageResponse]
      def delete_role(role_id, timeout: nil, **query)
        request("DELETE /team/roles/{roleId}", "team.delete_role", path: { "roleId" => role_id }, query:, timeout:)
      end

      # Copies a role under a new name. The Owner role cannot be duplicated.
      #
      # Without a `description`, the copy keeps the description of the source role.
      #
      # @param params [Hash] see {Types::DuplicateTeamRoleData}
      # @return [Types::TeamRoleData]
      def duplicate_role(role_id, timeout: nil, **params)
        request("POST /team/roles/{roleId}/duplicate", "team.duplicate_role",
                path: { "roleId" => role_id }, body: params, timeout:)
      end
    end
  end
end
