# frozen_string_literal: true

require_relative "lettermint/version"
require_relative "lettermint/errors"
require_relative "lettermint/api_object"
require_relative "lettermint/generated/types"
require_relative "lettermint/generated/operations"
require_relative "lettermint/client"
require_relative "lettermint/delivery_method"
require_relative "lettermint/webhook"

# The official Ruby SDK for {https://lettermint.co Lettermint}.
#
# Start with {Client} to send email and use the Team API, and {Webhook} to verify
# webhook deliveries. In Rails, {DeliveryMethod} sends the emails of Action Mailer.
# Every error the SDK raises is a {Error}.
module Lettermint
end

require_relative "lettermint/railtie" if defined?(Rails::Railtie)
