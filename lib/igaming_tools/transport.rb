# frozen_string_literal: true

require "net/http"
require "openssl"
require "uri"

module IGamingTools
  # What a transport returns for one GET request.
  #
  # @!attribute status
  #   @return [Integer] HTTP status
  # @!attribute body
  #   @return [String] response body
  # @!attribute reason
  #   @return [String, nil] HTTP reason phrase, such as "Not Found"
  Response = Struct.new(:status, :body, :reason, keyword_init: true)

  # The default transport: one Net::HTTP GET per call, TLS verification on.
  #
  # Any object that responds to +call(url, headers, timeout:, open_timeout:)+ and
  # returns a {Response} can stand in for it, a lambda included. A transport reports
  # a network failure by raising {TransportError}.
  class NetHttpTransport
    # Guard against runaway bodies.
    MAX_BODY = 32 * 1024 * 1024

    # Network failures that become a {TransportError}.
    NETWORK_ERRORS = [
      IOError, SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError,
      Net::HTTPBadResponse, Net::ProtocolError, Zlib::Error
    ].freeze

    # Sends one GET request.
    #
    # @param url [String] full request URL
    # @param headers [Hash{String => String}] request headers
    # @param timeout [Numeric] read and write timeout, seconds
    # @param open_timeout [Numeric] connection timeout, seconds
    # @return [Response]
    # @raise [TransportError] when the API cannot be reached or the answer cannot be read
    def call(url, headers, timeout:, open_timeout:)
      uri = URI.parse(url)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      http.verify_mode = OpenSSL::SSL::VERIFY_PEER if http.use_ssl?
      http.open_timeout = open_timeout
      http.read_timeout = timeout
      http.write_timeout = timeout
      request = Net::HTTP::Get.new(uri.request_uri, headers)
      http.start do |conn|
        conn.request(request) do |res|
          return Response.new(status: res.code.to_i, body: read_body(res), reason: res.message.to_s.strip)
        end
      end
    rescue *NETWORK_ERRORS => e
      # The URL holds no secret (the key travels in a header), so the message is safe to show.
      raise TransportError, "#{e.class}: #{e.message}"
    end

    private

    def read_body(res)
      body = +""
      res.read_body do |chunk|
        body << chunk
        raise TransportError, "answer is larger than #{MAX_BODY} bytes" if body.bytesize > MAX_BODY
      end
      body
    end
  end
end
