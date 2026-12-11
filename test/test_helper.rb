# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)
require "igaming_tools"
require "minitest/autorun"

# Records each request and answers with queued responses, so unit tests never touch the network.
class FakeTransport
  Call = Struct.new(:url, :headers, :timeout, :open_timeout, keyword_init: true)

  attr_reader :calls

  def initialize(*responses)
    @responses = responses
    @calls = []
  end

  def call(url, headers, timeout:, open_timeout:)
    @calls << Call.new(url: url, headers: headers, timeout: timeout, open_timeout: open_timeout)
    answer = @responses.shift or raise "no response queued for #{url}"
    raise answer if answer.is_a?(Exception)

    answer
  end

  def last
    @calls.last
  end

  def self.json(status, data, reason = nil)
    IGamingTools::Response.new(status: status, body: JSON.generate(data), reason: reason)
  end
end
