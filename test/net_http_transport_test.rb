# frozen_string_literal: true

require_relative "test_helper"
require "webmock/minitest"

# Exercises the default Net::HTTP transport against WebMock stubs (no network).
class NetHttpTransportTest < Minitest::Test
  BASE = "https://i-gaming.tools/api/v1"

  def setup
    WebMock.disable_net_connect!
    @client = IGamingTools::Client.new("test-key")
  end

  def test_get_with_headers_and_query
    stub = stub_request(:get, "#{BASE}/slots/")
           .with(query: { "search" => "bass", "has_bonus_buy" => "true" },
                 headers: { "Authorization" => "Token test-key", "Accept" => "application/json",
                            "User-Agent" => "igaming-tools-ruby/0.1.0" })
           .to_return(status: 200, body: '{"next":"https://i-gaming.tools/api/v1/slots/?cursor=n1","results":[{"slug":"a"}]}',
                      headers: { "Content-Type" => "application/json" })
    page = @client.search_slots(search: "bass", has_bonus_buy: true)
    assert_requested stub
    assert_equal "n1", page.next_cursor
    assert_equal "a", page.results.first["slug"]
  end

  def test_http_error
    stub_request(:get, "#{BASE}/slots/missing/")
      .to_return(status: [404, "Not Found"], body: '{"detail":"Not found.","code":"not_found","field_errors":{}}')
    err = assert_raises(IGamingTools::Error) { @client.get_slot("missing") }
    assert_equal [404, "Not found.", "not_found"], [err.status, err.detail, err.code]
  end

  def test_non_json_error_uses_reason_phrase
    stub_request(:get, "#{BASE}/news/").to_return(status: [503, "Service Unavailable"], body: "down")
    err = assert_raises(IGamingTools::Error) { @client.list_news }
    assert_equal "Service Unavailable", err.detail
  end

  def test_timeout_becomes_transport_error
    stub_request(:get, "#{BASE}/regulators/").to_timeout
    err = assert_raises(IGamingTools::TransportError) { @client.list_regulators }
    assert_match(/\ACould not reach the iGaming Tools API: /, err.message)
  end

  def test_connection_refused_becomes_transport_error
    stub_request(:get, "#{BASE}/providers/").to_raise(Errno::ECONNREFUSED)
    assert_raises(IGamingTools::TransportError) { @client.list_providers }
  end

  def test_tls_verification_is_on
    seen = nil
    Net::HTTP.prepend(Module.new do
      define_method(:start) do |*args, &blk|
        seen = verify_mode if address == "i-gaming.tools"
        super(*args, &blk)
      end
    end)
    stub_request(:get, "#{BASE}/news/").to_return(status: 200, body: '{"results":[],"next":null}')
    @client.list_news
    assert_equal OpenSSL::SSL::VERIFY_PEER, seen
  end
end
