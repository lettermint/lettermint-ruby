# frozen_string_literal: true

require_relative "../resource"

module Lettermint
  module Resources
    # Sending statistics. Uses the team token.
    class Stats < Resource
      # Returns daily statistics between `from` and `to` (`YYYY-MM-DD` or a Date, at most 90 days).
      #
      #     lettermint.stats.retrieve(from: Date.today - 7, to: Date.today)
      #
      # @param query [Hash] see {Types::GetStatsQuery}
      # @return [Types::StatsData]
      def retrieve(timeout: nil, **query)
        request("GET /stats", "stats.retrieve", query:, timeout:)
      end
    end
  end
end
