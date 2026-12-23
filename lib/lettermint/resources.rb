# frozen_string_literal: true

require_relative "resources/domains"
require_relative "resources/messages"
require_relative "resources/projects"
require_relative "resources/routes"
require_relative "resources/stats"
require_relative "resources/suppressions"
require_relative "resources/team"
require_relative "resources/webhooks"

module Lettermint
  # The parts of the Team API. A {Client} has an instance of each.
  module Resources
  end
end
