# frozen_string_literal: true

require "socket"

# A real HTTP server for what WebMock cannot show: connections, timeouts and broken responses.
# The block gets each request (its head and body as a String) and the socket to answer on.
class TestServer
  attr_reader :requests, :connections, :port

  def initialize(&handler)
    @server = TCPServer.new("127.0.0.1", 0)
    @port = @server.addr[1]
    @requests = []
    @connections = 0
    @sockets = []
    @handler = handler
    @thread = Thread.new { accept }
  end

  def url
    "http://127.0.0.1:#{port}/v1"
  end

  def stop
    @thread.kill
    @sockets.each { |socket| socket.close unless socket.closed? }
    @server.close
  end

  def self.json(body, status: "200 OK")
    "HTTP/1.1 #{status}\r\nContent-Type: application/json\r\nContent-Length: #{body.bytesize}\r\n\r\n#{body}"
  end

  private

  def accept
    loop do
      socket = @server.accept
      @connections += 1
      @sockets << socket
      Thread.new { serve(socket) }
    end
  end

  def serve(socket)
    while (head = socket.gets("\r\n\r\n"))
      length = head[/^content-length: (\d+)/i, 1].to_i
      request = head + (length.positive? ? socket.read(length) : "")
      @requests << request
      @handler.call(request, socket)
    end
  rescue IOError, SystemCallError
    nil
  end
end
