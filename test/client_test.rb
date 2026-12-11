# frozen_string_literal: true

require_relative "test_helper"
require "date"
require "uri"

class ClientTest < Minitest::Test
  BASE = "https://i-gaming.tools/api/v1"

  def client_with(*responses)
    transport = FakeTransport.new(*responses)
    [IGamingTools::Client.new(" test-key \n", transport: transport), transport]
  end

  def page(results, next_url = nil)
    FakeTransport.json(200, { "next" => next_url, "previous" => nil, "results" => results })
  end

  def query_of(url)
    URI.decode_www_form(URI.parse(url).query.to_s).to_h
  end

  # --- methods -------------------------------------------------------------

  def test_search_slots
    client, t = client_with(page([{ "slug" => "big-bass-bonanza" }], "#{BASE}/slots/?cursor=abc%3D&search=bass"))
    result = client.search_slots(search: "big bass", has_bonus_buy: true, rtp_min: 96.5, page_size: 2)
    assert_kind_of IGamingTools::Page, result
    assert_equal [{ "slug" => "big-bass-bonanza" }], result.results
    assert_equal "abc=", result.next_cursor
    assert result.next?
    assert_equal "#{BASE}/slots/?search=big%20bass&has_bonus_buy=true&rtp_min=96.5&page_size=2", t.last.url
  end

  def test_get_slot_unwraps_data
    record = { "slug" => "gates-of-olympus", "rtp_variants" => [] }
    client, t = client_with(FakeTransport.json(200, { "data" => record, "screenshots" => [] }))
    assert_equal record, client.get_slot(" /gates-of-olympus/ ")
    assert_equal "#{BASE}/slots/gates-of-olympus/", t.last.url
  end

  def test_get_slot_without_envelope_returns_answer
    client, = client_with(FakeTransport.json(200, { "slug" => "x" }))
    assert_equal({ "slug" => "x" }, client.get_slot("x"))
  end

  def test_list_providers
    client, t = client_with(page([{ "slug" => "pragmatic-play" }]))
    result = client.list_providers(country: "Malta", page_size: 50)
    assert_equal "pragmatic-play", result.results.first["slug"]
    assert_nil result.next_cursor
    refute result.next?
    assert_equal "#{BASE}/providers/?country=Malta&page_size=50", t.last.url
  end

  def test_get_provider
    client, t = client_with(FakeTransport.json(200, { "slug" => "pragmatic-play", "name" => "Pragmatic Play" }))
    assert_equal "Pragmatic Play", client.get_provider("pragmatic-play")["name"]
    assert_equal "#{BASE}/providers/pragmatic-play/", t.last.url
  end

  def test_list_regulators
    client, t = client_with(page([{ "slug" => "mga" }]))
    assert_equal 1, client.list_regulators(search: "malta").results.size
    assert_equal "#{BASE}/regulators/?search=malta", t.last.url
  end

  def test_list_news
    client, t = client_with(page([]))
    result = client.list_news(brand_slug: "mga", language: "en", published_after: Date.new(2026, 1, 2),
                              published_before: Time.utc(2026, 2, 3, 4, 5, 6))
    assert_equal [], result.results
    assert_equal({ "brand_slug" => "mga", "language" => "en", "published_after" => "2026-01-02",
                   "published_before" => "2026-02-03T04:05:06Z" }, query_of(t.last.url))
  end

  # --- pagination ----------------------------------------------------------

  def test_pagination_loop
    client, t = client_with(page([{ "slug" => "a" }], "#{BASE}/providers/?country=Malta&cursor=cD0x"),
                            page([{ "slug" => "b" }]))
    slugs = []
    params = { country: "Malta" }
    loop do
      p = client.list_providers(**params)
      slugs.concat(p.results.map { |r| r["slug"] })
      break unless p.next_cursor

      params[:cursor] = p.next_cursor
    end
    assert_equal %w[a b], slugs
    assert_equal({ "country" => "Malta", "cursor" => "cD0x" }, query_of(t.calls[1].url))
  end

  def test_cursor_parsing_edge_cases
    client, = client_with(page([], ""), page([], "#{BASE}/news/?page_size=2"), page([], "#{BASE}/news/?cursor="),
                          page([], "#{BASE}/news/?a=1&cursor=x%2By+z#frag"))
    assert_nil client.list_news.next_cursor
    assert_nil client.list_news.next_cursor
    assert_nil client.list_news.next_cursor
    assert_equal "x+y z", client.list_news.next_cursor
  end

  def test_list_answer_without_results_is_an_error
    client, = client_with(FakeTransport.json(200, { "detail" => "odd" }))
    err = assert_raises(IGamingTools::Error) { client.list_regulators }
    assert_equal "Unexpected list answer from /regulators/.", err.message
  end

  # --- headers and configuration -------------------------------------------

  def test_auth_and_headers
    client, t = client_with(page([]))
    client.list_regulators
    assert_equal "Token test-key", t.last.headers["Authorization"]
    assert_equal "application/json", t.last.headers["Accept"]
    assert_equal "igaming-tools-ruby/0.1.0", t.last.headers["User-Agent"]
    assert_equal 30, t.last.timeout
    assert_equal 10, t.last.open_timeout
  end

  def test_options
    t = FakeTransport.new(page([]))
    client = IGamingTools::Client.new("k", base_url: "http://localhost:8000/api/v1//", timeout: 5,
                                           open_timeout: 2, user_agent: "my-app/1.0", transport: t)
    client.list_news
    assert_equal "http://localhost:8000/api/v1/news/", t.last.url
    assert_equal [5, 2], [t.last.timeout, t.last.open_timeout]
    assert_equal "my-app/1.0", t.last.headers["User-Agent"]
  end

  def test_lambda_transport
    seen = nil
    transport = lambda do |url, _headers, timeout:, open_timeout:|
      seen = [url, timeout, open_timeout]
      FakeTransport.json(200, { "results" => [], "next" => nil })
    end
    IGamingTools::Client.new("k", transport: transport).list_regulators
    assert_equal ["#{BASE}/regulators/", 30, 10], seen
  end

  def test_transport_must_be_callable
    assert_raises(ArgumentError) { IGamingTools::Client.new("k", transport: Object.new) }
  end

  def test_missing_key_sends_nothing
    t = FakeTransport.new
    err = assert_raises(IGamingTools::Error) { IGamingTools::Client.new("  ", transport: t).search_slots }
    assert_nil err.status
    assert_empty t.calls
  end

  def test_inspect_hides_key
    refute_includes IGamingTools::Client.new("secret-key").inspect, "secret-key"
  end

  # --- params ----------------------------------------------------------------

  def test_params_drop_nil_and_empty_and_convert
    client, t = client_with(page([]))
    client.search_slots(search: "", provider: nil, has_bonus_buy: false, volatility: :high,
                        page_size: 20.0, rtp_max: 97, "ordering" => "-release_date")
    assert_equal "#{BASE}/slots/?volatility=high&has_bonus_buy=false&rtp_max=97&ordering=-release_date&page_size=20",
                 t.last.url
  end

  def test_unknown_param_is_rejected_before_request
    client, t = client_with
    err = assert_raises(ArgumentError) { client.list_providers(search: "x", foo: 1, bar: 2) }
    assert_match(/Unknown parameter\(s\): bar, foo\. Accepted: search, country, page_size, cursor\./, err.message)
    assert_raises(ArgumentError) { client.list_news(country: "Malta") }
    assert_empty t.calls
  end

  def test_unsupported_value_type
    client, = client_with
    assert_raises(ArgumentError) { client.search_slots(search: ["a"]) }
  end

  # --- slugs -----------------------------------------------------------------

  def test_slug_validation
    client, t = client_with
    ["", "  ", "/", ".", "..", "/../", "a/b", nil].each do |bad|
      assert_raises(ArgumentError, bad.inspect) { client.get_slot(bad) }
      assert_raises(ArgumentError, bad.inspect) { client.get_provider(bad) }
    end
    assert_empty t.calls
  end

  def test_slug_is_escaped
    client, t = client_with(FakeTransport.json(200, { "slug" => "x" }))
    client.get_provider("a b?c")
    assert_equal "#{BASE}/providers/a%20b%3Fc/", t.last.url
  end

  # --- errors ------------------------------------------------------------------

  def test_live_error_shape
    body = { "detail" => "Invalid input.", "code" => "validation_error",
             "field_errors" => { "rtp_min" => ["Enter a number."], "page_size" => "Too big." } }
    client, = client_with(FakeTransport.json(400, body, "Bad Request"))
    err = assert_raises(IGamingTools::Error) { client.search_slots(rtp_min: "x") }
    assert_equal 400, err.status
    assert_equal "Invalid input.", err.detail
    assert_equal "validation_error", err.code
    assert_equal({ "rtp_min" => ["Enter a number."], "page_size" => ["Too big."] }, err.field_errors)
    assert_equal "iGaming Tools API answered HTTP 400: Invalid input.", err.message
  end

  def test_not_found
    client, = client_with(FakeTransport.json(404, { "detail" => "Not found.", "code" => "not_found" }))
    err = assert_raises(IGamingTools::Error) { client.get_slot("nope") }
    assert_equal [404, "not_found", {}], [err.status, err.code, err.field_errors]
  end

  def test_field_only_error_body
    client, = client_with(FakeTransport.json(400, { "rtp_min" => ["Enter a number."], "cursor" => ["Invalid cursor"] }))
    err = assert_raises(IGamingTools::Error) { client.search_slots }
    assert_equal "cursor: Invalid cursor; rtp_min: Enter a number.", err.detail
    assert_nil err.code
  end

  def test_non_json_error_uses_reason
    client, = client_with(IGamingTools::Response.new(status: 502, body: "<html>bad gateway</html>", reason: "Bad Gateway"),
                          IGamingTools::Response.new(status: 500, body: "", reason: nil))
    assert_equal "Bad Gateway", assert_raises(IGamingTools::Error) { client.list_news }.detail
    err = assert_raises(IGamingTools::Error) { client.list_news }
    assert_equal [500, "error"], [err.status, err.detail]
  end

  def test_non_json_success_and_non_object
    client, = client_with(IGamingTools::Response.new(status: 200, body: "<html>", reason: "OK"),
                          FakeTransport.json(200, [1, 2]))
    assert_match(/not JSON/, assert_raises(IGamingTools::Error) { client.get_provider("x") }.message)
    err = assert_raises(IGamingTools::Error) { client.get_provider("x") }
    assert_match(/not an object/, err.message)
    assert_nil err.status
  end

  def test_transport_error_is_wrapped
    client, = client_with(IGamingTools::TransportError.new("Net::OpenTimeout: execution expired"))
    err = assert_raises(IGamingTools::TransportError) { client.list_news }
    assert_kind_of IGamingTools::Error, err
    assert_equal "Could not reach the iGaming Tools API: Net::OpenTimeout: execution expired", err.message
    assert_nil err.status
  end

  def test_error_message_never_contains_key
    client, = client_with(FakeTransport.json(401, { "detail" => "Invalid token." }))
    err = assert_raises(IGamingTools::Error) { client.list_news }
    refute_includes err.message, "test-key"
    assert_equal 401, err.status
  end
end
