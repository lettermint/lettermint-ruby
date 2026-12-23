# frozen_string_literal: true

require_relative "config"
require_relative "emails"
require_relative "resources"
require_relative "transport"

module Lettermint
  # The Lettermint client.
  #
  #     lettermint = Lettermint::Client.new(sending_token: "lm_...", team_token: "lm_team_...")
  #     lettermint = Lettermint::Client.new("lm_...") # a team or sending token, detected by its prefix
  #
  # {#emails} uses the sending token; every other part uses the team token. The client holds no
  # message state and is thread-safe, so create it once and share it.
  class Client
    DEFAULT_BASE_URL = "https://api.lettermint.co/v1"
    DEFAULT_TIMEOUT = 30

    # @return [Emails] sends email; needs `sending_token`
    attr_reader :emails
    # @return [Resources::Domains] sending domains; needs `team_token`
    attr_reader :domains
    # @return [Resources::Messages] sent and received messages; needs `team_token`
    attr_reader :messages
    # @return [Resources::Projects] projects; needs `team_token`
    attr_reader :projects
    # @return [Resources::Routes] the routes of a project; needs `team_token`
    attr_reader :routes
    # @return [Resources::Stats] sending statistics; needs `team_token`
    attr_reader :stats
    # @return [Resources::Suppressions] the suppression list; needs `team_token`
    attr_reader :suppressions
    # @return [Resources::Team] the team and its members; needs `team_token`
    attr_reader :team
    # @return [Resources::Webhooks] webhook endpoints and their deliveries; needs `team_token`
    attr_reader :webhooks

    # @param token [String, nil] a team token (`lm_team_...`) or sending token (`lm_...`)
    # @param sending_token [String, nil] a project's sending token
    # @param team_token [String, nil] a team API token
    # @param base_url [String] the base URL of the API
    # @param timeout [Numeric] seconds for each request, from connecting until the whole response is read
    # @param proxy [String, false, nil] the URL of an HTTP proxy, or `false` for no proxy. By default the
    #   `http_proxy`, `https_proxy` and `no_proxy` environment variables apply.
    # @raise [ConfigError] when an option is invalid or no token is given
    def initialize(token = nil, sending_token: nil, team_token: nil, base_url: DEFAULT_BASE_URL,
                   timeout: DEFAULT_TIMEOUT, proxy: nil)
      @transport = Transport.new(Config.new(token:, sending_token:, team_token:, base_url:, timeout:, proxy:))
      @emails = Emails.new(@transport)
      @domains = Resources::Domains.new(@transport)
      @messages = Resources::Messages.new(@transport)
      @projects = Resources::Projects.new(@transport)
      @routes = Resources::Routes.new(@transport)
      @stats = Resources::Stats.new(@transport)
      @suppressions = Resources::Suppressions.new(@transport)
      @team = Resources::Team.new(@transport)
      @webhooks = Resources::Webhooks.new(@transport)
    end

    # Checks the token. Uses the team token when it is set, otherwise the sending token.
    #
    # @return [String] `pong`
    def ping(timeout: nil)
      @transport.request("GET /ping", label: "ping", timeout:).strip
    end

    # Queries email analytics. Needs `team_token`.
    #
    # @param query [Hash] see {Types::AnalyticsQuery}
    # @return [Types::AnalyticsResponse]
    def analytics(timeout: nil, **query)
      @transport.request("POST /analytics", label: "analytics", body: query, timeout:)
    end

    # Queries email analytics and follows `pagination.next_cursor`. Needs `team_token`.
    #
    # Yields whole responses, one per request. Each has the next page of `data.breakdown` with its
    # own `meta` and `pagination`. A cursor expires 60 seconds after its response, so request the
    # next page promptly; an expired cursor raises a {ValidationError}.
    #
    # @param query [Hash] see {Types::AnalyticsQuery}
    # @yieldparam page [Types::AnalyticsResponse]
    # @return [self, Enumerator<Types::AnalyticsResponse>] an Enumerator when no block is given
    def each_analytics_page(timeout: nil, **query, &block)
      # Check the token, the query and the timeout now, not at the first page.
      @transport.prepare("POST /analytics", label: "each_analytics_page", body: query, timeout:)
      pages = Enumerator.new { |yielder| analytics_pages(query, timeout, yielder) }
      return pages unless block

      pages.each(&block)
      self
    end

    # The file extensions and MIME types that cannot be attached. Needs `team_token`.
    #
    # @return [Types::BlockedFileTypes]
    def blocked_file_types(timeout: nil)
      @transport.request("GET /blocked-file-types", label: "blocked_file_types", timeout:)
    end

    # Closes the idle connections. Later calls raise a {ConfigError}. A client that is used until
    # the process ends does not need to be closed.
    #
    # @return [nil]
    def close
      @transport.close
      nil
    end

    # @return [String] the configuration, without the tokens
    def inspect
      config = @transport.config
      "#<#{self.class} base_url=#{config.base_url.inspect} timeout=#{config.timeout} " \
        "sending_token=#{config.sending_token.inspect} team_token=#{config.team_token.inspect}>"
    end

    private

    def analytics_pages(query, timeout, yielder)
      seen = [query[:cursor] || query["cursor"]]
      loop do
        page = @transport.request("POST /analytics", label: "each_analytics_page", body: query, timeout:)
        yielder << page
        cursor = page.dig("pagination", "next_cursor") if page.is_a?(Types::AnalyticsResponse)
        break if !cursor.is_a?(String) || cursor.empty? || seen.include?(cursor)

        seen << cursor
        query = query.except("cursor").merge(cursor:)
      end
    end
  end
end
