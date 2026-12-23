# frozen_string_literal: true

require_relative "../resource"
require_relative "inbound_rules"

module Lettermint
  module Resources
    # The routes of a project. Uses the team token.
    class Routes < Resource
      # @return [InboundRules] the inbound rules of an inbound route
      attr_reader :inbound_rules

      # @api private
      def initialize(transport)
        super
        @inbound_rules = InboundRules.new(transport)
      end

      # Lists the routes of a project, one page at a time.
      #
      # @param query [Hash] see {Types::ListRoutesQuery}
      # @return [Types::ListRoutesResponse]
      def list(project_id, timeout: nil, **query)
        request("GET /projects/{projectId}/routes", "routes.list",
                path: { "projectId" => project_id }, query:, timeout:)
      end

      # Yields every route of a project, and requests the next pages as needed.
      #
      # @param query [Hash] see {Types::ListRoutesQuery}
      # @yieldparam item [Types::RouteListData]
      # @return [self, Enumerator<Types::RouteListData>] an Enumerator when no block is given
      def each(project_id, timeout: nil, **query, &)
        paginate("GET /projects/{projectId}/routes", "routes.each",
                 path: { "projectId" => project_id }, query:, timeout:, &)
      end

      # Creates a route in a project.
      #
      # @param params [Hash] see {Types::StoreRouteData}
      # @return [Types::RouteMutationResponse]
      def create(project_id, timeout: nil, **params)
        request("POST /projects/{projectId}/routes", "routes.create",
                path: { "projectId" => project_id }, body: params, timeout:)
      end

      # Returns a route.
      #
      # @param query [Hash] see {Types::GetRouteQuery}
      # @return [Types::RouteData]
      def retrieve(route_id, timeout: nil, **query)
        request("GET /routes/{routeId}", "routes.retrieve", path: { "routeId" => route_id }, query:, timeout:)
      end

      # Updates a route.
      #
      # @param params [Hash] see {Types::UpdateRouteData}
      # @return [Types::RouteMutationResponse]
      def update(route_id, timeout: nil, **params)
        request("PUT /routes/{routeId}", "routes.update", path: { "routeId" => route_id }, body: params, timeout:)
      end

      # Deletes a route.
      #
      # @return [Types::MessageResponse]
      def delete(route_id, timeout: nil)
        request("DELETE /routes/{routeId}", "routes.delete", path: { "routeId" => route_id }, timeout:)
      end

      # Checks the DNS records of the inbound domain of a route.
      #
      # @return [Types::InboundDomainVerificationResponse]
      def verify_inbound_domain(route_id, timeout: nil)
        request("POST /routes/{routeId}/verify-inbound-domain", "routes.verify_inbound_domain",
                path: { "routeId" => route_id }, timeout:)
      end
    end
  end
end
