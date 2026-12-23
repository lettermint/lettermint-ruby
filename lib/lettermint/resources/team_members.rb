# frozen_string_literal: true

require_relative "../resource"

module Lettermint
  module Resources
    # The members of the team. Uses the team token.
    class TeamMembers < Resource
      # Lists team members, one page at a time.
      #
      # `filter: { project_id: "..." }` returns only the members who can access that project.
      #
      # @param query [Hash] see {Types::ListTeamMembersQuery}
      # @return [Types::ListTeamMembersResponse]
      def list(timeout: nil, **query)
        request("GET /team/members", "team.members.list", query:, timeout:)
      end

      # Yields every team member, and requests the next pages as needed.
      #
      # @param query [Hash] see {Types::ListTeamMembersQuery}
      # @yieldparam item [Types::TeamMemberData]
      # @return [self, Enumerator<Types::TeamMemberData>] an Enumerator when no block is given
      def each(timeout: nil, **query, &)
        paginate("GET /team/members", "team.members.each", query:, timeout:, &)
      end

      # Returns a team member.
      #
      # @return [Types::TeamMemberData]
      def retrieve(user_id, timeout: nil)
        request("GET /team/members/{userId}", "team.members.retrieve", path: { "userId" => user_id }, timeout:)
      end

      # Changes the role and project access of a member.
      #
      # @param params [Hash] see {Types::UpdateTeamMemberAssignmentData}
      # @return [Types::TeamMemberData]
      def update_assignment(user_id, timeout: nil, **params)
        request("PUT /team/members/{userId}/assignment", "team.members.update_assignment",
                path: { "userId" => user_id }, body: params, timeout:)
      end

      # Removes a member from the team. The Owner cannot be removed.
      #
      # @return [Types::MessageResponse]
      def remove(user_id, timeout: nil)
        request("DELETE /team/members/{userId}", "team.members.remove", path: { "userId" => user_id }, timeout:)
      end
    end
  end
end
