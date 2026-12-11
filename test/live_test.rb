# frozen_string_literal: true

require_relative "test_helper"

# One call per method against the live API. Runs only when IGT_API_KEY is set:
#   IGT_API_KEY=your-key ruby -Ilib -Itest test/live_test.rb
class LiveTest < Minitest::Test
  def setup
    key = ENV.fetch("IGT_API_KEY", "")
    skip "IGT_API_KEY is not set" if key.strip.empty?
    if defined?(WebMock)
      WebMock.allow_net_connect!
      WebMock.disable!
    end
    @client = IGamingTools::Client.new(key)
  end

  def teardown
    WebMock.enable! if defined?(WebMock)
  end

  def test_live
    slots = @client.search_slots(search: "bass", page_size: 2)
    refute_empty slots.results, "search_slots"
    first = slots.results.first["slug"]
    if slots.next_cursor
      more = @client.search_slots(search: "bass", page_size: 2, cursor: slots.next_cursor)
      refute_equal first, more.results.first&.fetch("slug"), "page 2 repeats page 1"
    end

    slot = @client.get_slot(first)
    assert_equal first, slot["slug"]

    providers = @client.list_providers(page_size: 2)
    refute_empty providers.results, "list_providers"
    provider_slug = providers.results.first["slug"]
    assert_equal provider_slug, @client.get_provider(provider_slug)["slug"]

    refute_empty @client.list_regulators(page_size: 2).results, "list_regulators"
    news = @client.list_news(language: "en", page_size: 2)
    assert_kind_of Array, news.results

    err = assert_raises(IGamingTools::Error) { @client.get_slot("no-such-slot-#{Process.pid}") }
    assert_equal 404, err.status

    err = assert_raises(IGamingTools::Error) { @client.search_slots(rtp_min: "abc") }
    assert_equal 400, err.status
  end
end
