# frozen_string_literal: true

require "net/http"
require "uri"

require_relative "errors"

module Lettermint
  # Keeps idle connections open for reuse, so that a client can be shared between threads.
  #
  # @api private
  class ConnectionPool
    MAX_IDLE = 10
    private_constant :MAX_IDLE

    def initialize(base_url, proxy)
      @uri = URI.parse(base_url)
      @proxy = proxy
      @mutex = Mutex.new
      @idle = []
      @pid = Process.pid
      @closed = false
    end

    def closed?
      @mutex.synchronize { @closed }
    end

    # Yields a connection that no other thread uses. It is kept only when the block completes;
    # after an error, a timeout or a killed thread its state is unknown.
    def with(timeout)
      connection = take || build
      completed = false
      connection.open_timeout = connection.ssl_timeout = timeout
      connection.read_timeout = connection.write_timeout = timeout
      connection.start unless connection.started?
      result = yield connection
      completed = true
      result
    ensure
      give_back(connection, completed) if connection
    end

    def close
      idle = @mutex.synchronize do
        @closed = true
        @idle.tap { @idle = [] }
      end
      idle.each { |connection| finish(connection) }
    end

    # Without the proxy URL, which may hold a password.
    def inspect
      "#<#{self.class}>"
    end

    private

    def take
      @mutex.synchronize do
        # A forked process must not use the sockets of its parent.
        unless @pid == Process.pid
          @idle = []
          @pid = Process.pid
        end
        @idle.pop
      end
    end

    def give_back(connection, completed)
      kept = completed && connection.started? && @mutex.synchronize do
        @idle.push(connection) if !@closed && @idle.length < MAX_IDLE
      end
      finish(connection) unless kept
    end

    def finish(connection)
      connection.finish if connection.started?
    rescue IOError, SystemCallError, OpenSSL::SSL::SSLError
      nil # The connection is gone already.
    end

    def build
      connection = Net::HTTP.new(@uri.hostname, @uri.port, *proxy_arguments)
      connection.use_ssl = @uri.scheme == "https"
      connection.max_retries = 0 # Net::HTTP repeats some requests by default.
      connection.ignore_eof = false # A truncated body is an error.
      connection
    end

    # Without arguments, Net::HTTP uses the http_proxy, https_proxy and no_proxy environment variables.
    def proxy_arguments
      return [] if @proxy.nil?
      return [nil] if @proxy == false

      proxy = URI.parse(@proxy.reveal)
      credentials = [proxy.user, proxy.password].map { |part| part && URI::DEFAULT_PARSER.unescape(part) }
      [proxy.hostname, proxy.port, *credentials]
    end
  end
end
