# frozen_string_literal: true

require_relative "lib/lettermint/version"

Gem::Specification.new do |spec|
  spec.name = "lettermint"
  spec.version = Lettermint::VERSION
  spec.authors = ["Lettermint"]
  spec.email = ["help@lettermint.co"]

  spec.summary = "Official Lettermint Ruby SDK"
  spec.description = "Send email, verify webhooks, and manage Lettermint resources from Ruby."
  spec.homepage = "https://github.com/lettermint/lettermint-ruby"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2"

  spec.metadata = {
    "homepage_uri" => "https://lettermint.co",
    "source_code_uri" => spec.homepage,
    "changelog_uri" => "#{spec.homepage}/blob/main/CHANGELOG.md",
    "bug_tracker_uri" => "#{spec.homepage}/issues",
    "documentation_uri" => "https://docs.lettermint.co",
    "allowed_push_host" => "https://rubygems.org",
    "rubygems_mfa_required" => "true"
  }

  spec.files = Dir["lib/**/*.rb", "sig/**/*.rbs", "CHANGELOG.md", "LICENSE", "README.md", "UPGRADE.md", ".yardopts",
                   base: __dir__]
  spec.require_paths = ["lib"]
end
