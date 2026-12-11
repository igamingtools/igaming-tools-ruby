# frozen_string_literal: true

require "json"

module IGamingTools
  # One page of a cursor-paginated list.
  #
  # @!attribute results
  #   @return [Array<Hash{String => Object}>] records on this page, as decoded JSON
  # @!attribute next_cursor
  #   @return [String, nil] pass back as +cursor:+, with the same filters, for the next page;
  #     nil on the last page
  Page = Struct.new(:results, :next_cursor, keyword_init: true) do
    # @return [Boolean] whether another page follows
    def next?
      !next_cursor.nil?
    end
  end

  # Read-only client for the iGaming Tools REST API (https://i-gaming.tools/docs/).
  #
  # Every request carries the API key as "Authorization: Token <key>". List methods
  # return a {Page}; pass {Page#next_cursor} back as +cursor:+, with the same filters,
  # to get the next page. Records come back as decoded JSON with string keys.
  #
  # @example
  #   client = IGamingTools::Client.new(ENV.fetch("IGT_API_KEY"))
  #   page = client.search_slots(search: "bass", rtp_min: 96, page_size: 20)
  #   page.results.each { |slot| puts slot["name"] }
  class Client
    # API root used when no other base URL is set.
    DEFAULT_BASE_URL = "https://i-gaming.tools/api/v1"
    # Default read and write timeout, seconds.
    DEFAULT_TIMEOUT = 30
    # Default connection timeout, seconds.
    DEFAULT_OPEN_TIMEOUT = 10
    # Default User-Agent header.
    USER_AGENT = "igaming-tools-ruby/#{VERSION}"

    PAGE_PARAMS = %w[page_size cursor].freeze
    SLOT_PARAMS = (%w[
      search provider game_category volatility mechanic has_bonus_buy
      rtp_min rtp_max released_after released_before ordering
    ] + PAGE_PARAMS).freeze
    BRAND_PARAMS = (%w[search country] + PAGE_PARAMS).freeze
    NEWS_PARAMS = (%w[brand_slug language published_after published_before] + PAGE_PARAMS).freeze
    private_constant :PAGE_PARAMS, :SLOT_PARAMS, :BRAND_PARAMS, :NEWS_PARAMS

    # @return [String] API root, without a trailing slash
    attr_reader :base_url

    # @return [Numeric] read and write timeout, seconds
    attr_reader :timeout

    # @return [Numeric] connection timeout, seconds
    attr_reader :open_timeout

    # @return [String] User-Agent header
    attr_reader :user_agent

    # @param api_key [String] API key, created at https://i-gaming.tools/account/
    # @param base_url [String] API root
    # @param timeout [Numeric] read and write timeout, seconds
    # @param open_timeout [Numeric] connection timeout, seconds
    # @param user_agent [String] User-Agent header
    # @param transport [#call, nil] object or lambda answering
    #   +call(url, headers, timeout:, open_timeout:)+ with a {Response};
    #   defaults to {NetHttpTransport}
    # @raise [ArgumentError] when the transport does not respond to +call+
    def initialize(api_key, base_url: DEFAULT_BASE_URL, timeout: DEFAULT_TIMEOUT,
                   open_timeout: DEFAULT_OPEN_TIMEOUT, user_agent: USER_AGENT, transport: nil)
      @api_key = api_key.to_s.strip
      @base_url = base_url.to_s.sub(%r{/+\z}, "")
      @timeout = timeout
      @open_timeout = open_timeout
      @user_agent = user_agent
      @transport = transport || NetHttpTransport.new
      raise ArgumentError, "transport must respond to call" unless @transport.respond_to?(:call)
    end

    # Searches slot games by name, studio, default RTP range, volatility, mechanic,
    # bonus buy and release date.
    #
    # @param params [Hash] any of +search+, +provider+ (studio slug), +game_category+,
    #   +volatility+, +mechanic+, +has_bonus_buy+ (true/false), +rtp_min+, +rtp_max+,
    #   +released_after+, +released_before+ (YYYY-MM-DD or a Date), +ordering+,
    #   +page_size+, +cursor+. Allowed values are listed at https://i-gaming.tools/docs/.
    # @return [Page] short slot records
    # @raise [ArgumentError] for an unknown parameter name or a value of an unsupported type
    # @raise [Error] for an error answer, a network failure or a missing API key
    def search_slots(**params)
      list_page("/slots/", clean(params, SLOT_PARAMS))
    end

    # Returns one slot's record: RTP versions, volatility, max win, stake range,
    # bonus buy options, features and themes.
    #
    # The detail answer is an envelope that also holds screenshots and a raw spec sheet;
    # this method returns the slot record from its "data" part.
    #
    # @param slug [String] slot slug, as returned by {#search_slots}
    # @return [Hash{String => Object}] the slot record
    # @raise [ArgumentError] for an empty slug, "." or "..", or one containing "/"
    # @raise [Error] for an error answer (status 404 for an unknown slug)
    def get_slot(slug)
      record = get("/slots/#{slug_of(slug)}/")
      record["data"].is_a?(Hash) ? record["data"] : record
    end

    # Lists slot game studios.
    #
    # @param params [Hash] any of +search+, +country+, +page_size+, +cursor+
    # @return [Page] studio records
    # @raise [ArgumentError] for an unknown parameter name or a value of an unsupported type
    # @raise [Error] for an error answer, a network failure or a missing API key
    def list_providers(**params)
      list_page("/providers/", clean(params, BRAND_PARAMS))
    end

    # Returns one studio's profile: headquarters and offices, licences, public company
    # contacts, and counts of slots, news articles and jobs.
    #
    # @param slug [String] studio slug, as returned by {#list_providers}
    # @return [Hash{String => Object}] the studio profile
    # @raise [ArgumentError] for an empty slug, "." or "..", or one containing "/"
    # @raise [Error] for an error answer (status 404 for an unknown slug)
    def get_provider(slug)
      get("/providers/#{slug_of(slug)}/")
    end

    # Lists gambling regulators.
    #
    # @param params [Hash] any of +search+, +country+, +page_size+, +cursor+
    # @return [Page] regulator records
    # @raise [ArgumentError] for an unknown parameter name or a value of an unsupported type
    # @raise [Error] for an error answer, a network failure or a missing API key
    def list_regulators(**params)
      list_page("/regulators/", clean(params, BRAND_PARAMS))
    end

    # Lists industry news from studio and regulator websites, newest first.
    #
    # @param params [Hash] any of +brand_slug+ (studio or regulator slug), +language+
    #   (ISO 639-1), +published_after+ (inclusive), +published_before+ (exclusive),
    #   both ISO 8601 or a Time/Date, +page_size+, +cursor+
    # @return [Page] news articles
    # @raise [ArgumentError] for an unknown parameter name or a value of an unsupported type
    # @raise [Error] for an error answer, a network failure or a missing API key
    def list_news(**params)
      list_page("/news/", clean(params, NEWS_PARAMS))
    end

    # @return [String]
    def inspect
      # Keep the key out of logs and consoles.
      "#<#{self.class.name} base_url=#{@base_url.inspect}>"
    end

    private

    def list_page(path, query)
      page = get(path, query)
      raise Error, "Unexpected list answer from #{path}." unless page["results"].is_a?(Array)

      Page.new(results: page["results"], next_cursor: cursor_of(page["next"]))
    end

    def get(path, query = [])
      raise Error, "No iGaming Tools API key is set." if @api_key.empty?

      url = @base_url + path
      url += "?" + query.map { |k, v| "#{escape(k)}=#{escape(v)}" }.join("&") unless query.empty?
      headers = {
        "Authorization" => "Token #{@api_key}",
        "Accept" => "application/json",
        "User-Agent" => @user_agent
      }
      response = send_request(url, headers)
      status = response.status.to_i
      body = response.body.to_s.dup.force_encoding(Encoding::UTF_8)
      data = parse_json(body)
      raise api_error(status, data, response.reason) if status >= 400
      raise Error, "iGaming Tools API answered with something that is not JSON." if data.equal?(NOT_JSON)
      raise Error, "iGaming Tools API answered with a JSON value that is not an object." unless data.is_a?(Hash)

      data
    end

    def send_request(url, headers)
      @transport.call(url, headers, timeout: @timeout, open_timeout: @open_timeout)
    rescue TransportError => e
      raise TransportError, "Could not reach the iGaming Tools API: #{e.message}"
    end

    NOT_JSON = Object.new.freeze
    private_constant :NOT_JSON

    def parse_json(body)
      JSON.parse(body)
    rescue JSON::ParserError, EncodingError
      NOT_JSON
    end

    def api_error(status, data, reason)
      detail = detail_of(data, reason)
      code = nil
      fields = {}
      if data.is_a?(Hash)
        code = data["code"] if data["code"].is_a?(String)
        if data["field_errors"].is_a?(Hash)
          data["field_errors"].each do |field, messages|
            fields[field.to_s] = Array(messages).map { |m| text(m) }.freeze
          end
        end
      end
      Error.new("iGaming Tools API answered HTTP #{status}: #{detail}",
                status: status, detail: detail, code: code, field_errors: fields)
    end

    # The error body as one line: the "detail" message, or field errors as
    # "field: message; ...". The key is never echoed.
    def detail_of(data, reason)
      return reason.to_s.empty? ? "error" : reason.to_s if data.equal?(NOT_JSON)
      return text(data)[0, 300] unless data.is_a?(Hash)
      return text(data["detail"]) if data.key?("detail")

      data.keys.sort.map do |field|
        value = data[field]
        "#{field}: #{value.is_a?(Array) ? value.map { |m| text(m) }.join(" ") : text(value)}"
      end.join("; ")
    end

    def text(value)
      case value
      when String then value
      when nil then "null"
      when Hash, Array then JSON.generate(value)
      else value.to_s
      end
    end

    # Keeps only the named, filled-in parameters: nil and "" are dropped, true/false
    # become "true"/"false". Returns [name, value] pairs in the documented order.
    def clean(params, names)
      given = params.transform_keys(&:to_s)
      unknown = given.keys - names
      unless unknown.empty?
        raise ArgumentError, "Unknown parameter(s): #{unknown.sort.join(", ")}. Accepted: #{names.join(", ")}."
      end

      names.filter_map do |name|
        next unless given.key?(name)

        value = query_value(name, given[name])
        [name, value] unless value.nil?
      end
    end

    def query_value(name, value)
      case value
      when nil then nil
      when true, false then value.to_s
      when String, Symbol then value.to_s.empty? ? nil : value.to_s
      when Integer then value.to_s
      when Float
        name == "page_size" && value == value.floor ? value.to_i.to_s : value.to_s
      else
        return value.iso8601 if value.respond_to?(:iso8601)

        raise ArgumentError, %(Parameter "#{name}" must be a string, number, boolean, Date or Time.)
      end
    end

    # Trims spaces and slashes, then rejects an empty slug, "." or "..", and any slug with "/" inside.
    def slug_of(slug)
      s = slug.to_s.strip.gsub(%r{\A/+|/+\z}, "")
      if s.empty? || s == "." || s == ".." || s.include?("/")
        raise ArgumentError, "Give one slug, such as one returned by a search or list method."
      end

      escape(s)
    end

    # The "cursor" query parameter of a "next" URL, or nil.
    def cursor_of(next_url)
      return nil unless next_url.is_a?(String)

      query = next_url[/\?([^#]*)/, 1]
      return nil if query.nil?

      query.split("&").each do |pair|
        key, value = pair.split("=", 2)
        next unless unescape(key.to_s) == "cursor"

        return value.nil? || value.empty? ? nil : unescape(value)
      end
      nil
    end

    # Percent-encodes everything outside the RFC 3986 unreserved set.
    def escape(value)
      value.to_s.b.gsub(/[^A-Za-z0-9\-._~]/n) { |c| format("%%%02X", c.ord) }
    end

    def unescape(value)
      value.tr("+", " ").b.gsub(/%([0-9A-Fa-f]{2})/n) { Regexp.last_match(1).hex.chr }.force_encoding(Encoding::UTF_8)
    end
  end
end
