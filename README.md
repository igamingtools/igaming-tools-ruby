# igaming-tools

`igaming-tools` is a Ruby gem for reading the [iGaming Tools](https://i-gaming.tools/) REST API.

iGaming Tools is a data API for the online slot vertical. Each slot's figures come from the
game's own live demo: the demo is run, and what it shows is checked with OCR before it reaches
the record. A record lists the RTP options a casino operator can pick from, volatility, the top
win, the stake range, any bonus buy and its price, plus features and themes. Other endpoints
cover the studios behind the games together with their licence numbers, the regulators that
license them, and industry news gathered from studio and regulator sites. iGaming Tools is a
data publisher, not a casino: it takes no bets and offers no real-money play.

The gem makes six read-only calls, hands back the API's JSON as Ruby hashes, needs Ruby 3.0
or newer and depends on nothing outside the standard library (`net/http`, `json`, `uri`).

## Install

```sh
gem install igaming-tools
```

or in a `Gemfile`:

```ruby
gem "igaming-tools", "~> 0.1"
```

## Quick start

Keys are free. Sign up at [i-gaming.tools](https://i-gaming.tools/), confirm your email address,
then create a key on the [account page](https://i-gaming.tools/account/).

```ruby
require "igaming_tools"

client = IGamingTools::Client.new(ENV.fetch("IGT_API_KEY"))

page = client.search_slots(search: "bass", has_bonus_buy: true, rtp_min: 96)
page.results.each do |slot|
  puts [slot["slug"], slot["name"], slot["rtp_default"]].join("  ")
end

unless page.results.empty?
  slot = client.get_slot(page.results.first["slug"])
  (slot["rtp_variants"] || []).each { |v| puts "#{v["variant"]}: #{v["rtp"]}" }
end
```

## Methods

| Method | Endpoint | Parameters |
|---|---|---|
| `search_slots(**params)` | `GET /slots/` | `search`, `provider`, `game_category`, `volatility`, `mechanic`, `has_bonus_buy`, `rtp_min`, `rtp_max`, `released_after`, `released_before`, `ordering`, `page_size`, `cursor` |
| `get_slot(slug)` | `GET /slots/{slug}/` | |
| `list_providers(**params)` | `GET /providers/` | `search`, `country`, `page_size`, `cursor` |
| `get_provider(slug)` | `GET /providers/{slug}/` | |
| `list_regulators(**params)` | `GET /regulators/` | `search`, `country`, `page_size`, `cursor` |
| `list_news(**params)` | `GET /news/` | `brand_slug`, `language`, `published_after`, `published_before`, `page_size`, `cursor` |

What each parameter means and which values it takes is in the
[API documentation](https://i-gaming.tools/docs/).

- Parameters that are `nil` or `""` are not sent; `true`/`false` go out as `"true"`/`"false"`;
  a `Date` or `Time` is sent in ISO 8601.
- An unknown parameter name raises `ArgumentError` before any request is made.
- `get_slot` returns the slot record itself, the `data` part of the detail answer.
- `get_provider` returns the studio profile: offices, licences, public contacts and counts.

### Pagination

List methods return an `IGamingTools::Page` with `results` and `next_cursor`. Send
`next_cursor` back as `cursor:`, with the same filters, for the following page; on the last
page it is `nil`.

```ruby
params = { country: "Malta", page_size: 100 }
loop do
  page = client.list_providers(**params)
  page.results.each { |studio| puts studio["name"] }
  break unless page.next_cursor

  params[:cursor] = page.next_cursor
end
```

### Errors

`IGamingTools::Error` (a `StandardError`) is raised for an HTTP error answer, a network failure,
an answer that is not JSON, and a missing API key. For an HTTP error it carries:

- `status`: the HTTP status (`nil` when there is none)
- `detail`: the API's `detail` message
- `code`: the API's machine-readable `code`, such as `"not_found"`
- `field_errors`: per-field messages, such as `{"rtp_min" => ["Enter a number."]}`

```ruby
begin
  client.get_slot("no-such-slot")
rescue IGamingTools::Error => e
  raise unless e.status == 404
end
```

Network failures raise `IGamingTools::TransportError`, a subclass of `IGamingTools::Error`.
A slug that is empty, `.` or `..`, or contains `/` raises `ArgumentError` without a request.

### Configuration

```ruby
client = IGamingTools::Client.new(
  ENV.fetch("IGT_API_KEY"),
  base_url: "https://i-gaming.tools/api/v1",
  timeout: 30,         # read and write timeout, seconds
  open_timeout: 10,    # connection timeout, seconds
  user_agent: "my-app/1.0",
  transport: nil       # anything with call(url, headers, timeout:, open_timeout:)
)
```

The default transport uses `Net::HTTP` with TLS certificate verification on. A custom transport,
a lambda included, receives the full URL and headers and returns an `IGamingTools::Response`
(`status`, `body`, `reason`); it reports a network failure by raising
`IGamingTools::TransportError`. That is also the way to fake the API in tests.

## Tests

```sh
rake test                         # unit tests, no network
IGT_API_KEY=your-key rake test    # adds one live call per method
```

## Links

- Website: https://i-gaming.tools/
- API documentation: https://i-gaming.tools/docs/
- Source: https://github.com/igamingtools/igaming-tools-ruby

## License

MIT, see [LICENSE](LICENSE).
