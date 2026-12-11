# frozen_string_literal: true

require_relative "igaming_tools/version"
require_relative "igaming_tools/error"
require_relative "igaming_tools/transport"
require_relative "igaming_tools/client"

# Ruby client for the iGaming Tools REST API (https://i-gaming.tools/docs/):
# online slot specs, game studios, gambling regulators and industry news.
#
# @example
#   client = IGamingTools::Client.new(ENV.fetch("IGT_API_KEY"))
#   page = client.search_slots(search: "bass", has_bonus_buy: true)
module IGamingTools
end
