# frozen_string_literal: true

require_relative "errors"
require_relative "wire"

module Lettermint
  # Base class of the parts of a {Client}, such as {Client#domains}.
  #
  # The fields of a request are keyword arguments, and IDs are positional. Every method also
  # takes `timeout:`, the seconds for that call, which overrides the timeout of the client.
  class Resource
    # @api private
    def initialize(transport)
      @transport = transport
    end

    # @return [String] without configuration or credentials
    def inspect
      "#<#{self.class}>"
    end

    private

    def request(key, label, **)
      @transport.request(key, label:, **)
    end

    # Yields every item of a list, or returns an Enumerator. Checks the arguments right away,
    # also when it returns an Enumerator.
    def paginate(key, label, path: {}, query: {}, timeout: nil, &block)
      @transport.prepare(key, label:, path:, query:, timeout:)
      items = Enumerator.new do |yielder|
        each_page(key, label, path, query, timeout) { |page| page.data.each { |item| yielder << item } }
      end
      return items unless block

      items.each(&block)
      self
    end

    # Follows `next_cursor` until it is `nil`, or repeats a cursor.
    def each_page(key, label, path, query, timeout)
      cursor_param = OPERATIONS.fetch(key).pagination[:cursor_param]
      seen = []
      current = query
      loop do
        page = request(key, label, path:, query: current, timeout:)
        check_page(page, label)
        yield page
        cursor = page.next_cursor
        break if !cursor.is_a?(String) || cursor.empty? || seen.include?(cursor)

        seen << cursor
        current = Wire.with_query_param(query, cursor_param, cursor)
      end
    end

    def check_page(page, label)
      return if page.is_a?(Types::CursorPage) && page.data.is_a?(Array)

      raise UnexpectedResponseError.new("#{label}: the API returned a page without a data array.",
                                        status: 200, body: page.to_json)
    end
  end
end
