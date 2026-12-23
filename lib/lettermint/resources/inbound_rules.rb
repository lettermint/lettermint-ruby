# frozen_string_literal: true

require_relative "../resource"

module Lettermint
  module Resources
    # The inbound rules of an inbound route. Uses the team token.
    #
    # A rule applies one action to messages whose From address matches one of its senders: an email address, or a
    # domain together with its subdomains. Rules are checked in order, and the first matching rule decides. `allow`
    # skips the spam threshold, but only for senders that pass DMARC, or aligned DKIM or SPF; otherwise the next rule
    # is checked. `quarantine` holds the message in quarantine. `reject` refuses it during the SMTP transaction with a
    # 550 reply; it is not stored or billed. Messages that no rule matches follow the `inbound_unmatched_action` of
    # the route.
    class InboundRules < Resource
      # Lists the inbound rules of a route, in the order they are checked (at most 50).
      #
      # @return [Types::InboundRuleListResponse]
      def list(route_id, timeout: nil)
        request("GET /routes/{routeId}/inbound-rules", "routes.inbound_rules.list",
                path: { "routeId" => route_id }, timeout:)
      end

      # Adds an inbound rule to a route.
      #
      # `senders` takes 1 to 1,000 email addresses or domains. Without `position`, the rule goes below the other
      # rules. A sender that another rule with the same action already has raises a {ValidationError}.
      #
      # @param params [Hash] see {Types::CreateInboundRuleRequest}
      # @return [Types::InboundRuleMutationResponse]
      def create(route_id, timeout: nil, **params)
        request("POST /routes/{routeId}/inbound-rules", "routes.inbound_rules.create",
                path: { "routeId" => route_id }, body: params, timeout:)
      end

      # Changes the action, senders or position of an inbound rule.
      #
      # Leave a field out to keep it. `senders` replaces the current senders. A new `position` moves the other rules
      # to make room.
      #
      # @param params [Hash] see {Types::UpdateInboundRuleRequest}
      # @return [Types::InboundRuleMutationResponse]
      def update(route_id, rule_id, timeout: nil, **params)
        request("PATCH /routes/{routeId}/inbound-rules/{ruleId}", "routes.inbound_rules.update",
                path: { "routeId" => route_id, "ruleId" => rule_id }, body: params, timeout:)
      end

      # Deletes an inbound rule.
      #
      # @return [Types::MessageResponse]
      def delete(route_id, rule_id, timeout: nil)
        request("DELETE /routes/{routeId}/inbound-rules/{ruleId}", "routes.inbound_rules.delete",
                path: { "routeId" => route_id, "ruleId" => rule_id }, timeout:)
      end
    end
  end
end
