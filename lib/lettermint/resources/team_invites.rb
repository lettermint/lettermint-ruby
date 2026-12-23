# frozen_string_literal: true

require_relative "../resource"

module Lettermint
  module Resources
    # Pending invitations to the team. Uses the team token.
    class TeamInvites < Resource
      # Lists pending invites, one page at a time.
      #
      # @param query [Hash] see {Types::ListTeamInvitesQuery}
      # @return [Types::ListTeamInvitesResponse]
      def list(timeout: nil, **query)
        request("GET /team/invites", "team.invites.list", query:, timeout:)
      end

      # Yields every pending invite, and requests the next pages as needed.
      #
      # @param query [Hash] see {Types::ListTeamInvitesQuery}
      # @yieldparam item [Types::TeamInviteData]
      # @return [self, Enumerator<Types::TeamInviteData>] an Enumerator when no block is given
      def each(timeout: nil, **query, &)
        paginate("GET /team/invites", "team.invites.each", query:, timeout:, &)
      end

      # Returns a pending invite.
      #
      # @return [Types::TeamInviteData]
      def retrieve(invite_id, timeout: nil)
        request("GET /team/invites/{inviteId}", "team.invites.retrieve", path: { "inviteId" => invite_id }, timeout:)
      end

      # Invites a person to the team and emails the invitation.
      #
      # The team needs a free seat, and the Owner role cannot be assigned.
      #
      # @param params [Hash] see {Types::CreateTeamInviteData}
      # @return [Types::TeamInviteData]
      def create(timeout: nil, **params)
        request("POST /team/invites", "team.invites.create", body: params, timeout:)
      end

      # Replaces the email address, role and project access of a pending invite.
      #
      # A new invitation email is sent only when the address changes.
      #
      # @param params [Hash] see {Types::UpdateTeamInviteData}
      # @return [Types::TeamInviteData]
      def update(invite_id, timeout: nil, **params)
        request("PUT /team/invites/{inviteId}", "team.invites.update",
                path: { "inviteId" => invite_id }, body: params, timeout:)
      end

      # Revokes a pending invite.
      #
      # @return [Types::MessageResponse]
      def revoke(invite_id, timeout: nil)
        request("DELETE /team/invites/{inviteId}", "team.invites.revoke", path: { "inviteId" => invite_id }, timeout:)
      end
    end
  end
end
