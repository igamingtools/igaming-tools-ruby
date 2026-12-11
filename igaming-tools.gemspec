# frozen_string_literal: true

require_relative "lib/igaming_tools/version"

Gem::Specification.new do |spec|
  spec.name = "igaming-tools"
  spec.version = IGamingTools::VERSION
  spec.authors = ["iGaming Tools"]
  spec.email = ["hello@i-gaming.tools"]

  spec.summary = "Ruby client for the iGaming Tools data API: online slot specs, game studios, regulators and news."
  spec.description = <<~DESC.tr("\n", " ").strip
    A read-only Ruby client for the iGaming Tools REST API. It returns slot specs read from each
    game's live demo and checked with OCR, game studios with their licence numbers, gambling
    regulators and industry news. Uses only the Ruby standard library.
  DESC
  spec.homepage = "https://i-gaming.tools/"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.0"

  spec.metadata = {
    "homepage_uri" => spec.homepage,
    "documentation_uri" => "https://i-gaming.tools/docs/",
    "source_code_uri" => "https://github.com/igamingtools/igaming-tools-ruby",
    "bug_tracker_uri" => "https://github.com/igamingtools/igaming-tools-ruby/issues",
    "changelog_uri" => "https://github.com/igamingtools/igaming-tools-ruby/blob/main/CHANGELOG.md",
  }

  spec.files = Dir["lib/**/*.rb", "README.md", "CHANGELOG.md", "LICENSE", ".yardopts"]
  spec.require_paths = ["lib"]
end
