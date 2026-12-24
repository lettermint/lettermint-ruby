# frozen_string_literal: true

source "https://rubygems.org"

gemspec

# CI tests the delivery method with each supported Rails version.
rails = ENV.fetch("RAILS_VERSION", "8.1")

gem "actionmailer", "~> #{rails}.0"
gem "railties", "~> #{rails}.0"
gem "rake", "~> 13.0"
gem "rbs", "~> 3.9", platforms: :mri
gem "rspec", "~> 3.13"
gem "rubocop", "~> 1.90"
gem "webmock", "~> 3.26"
gem "yard", "~> 0.9"
