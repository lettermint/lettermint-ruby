# frozen_string_literal: true

# A Rack app that verifies webhook deliveries.
#
#     LETTERMINT_WEBHOOK_SECRET=whsec_... rackup examples/webhook_verification.ru

require "lettermint"

webhook = Lettermint::Webhook.new(ENV.fetch("LETTERMINT_WEBHOOK_SECRET"))

run(lambda do |env|
  event = webhook.verify(env["rack.input"].read, env)
  puts "#{event.id}: #{event.event}"
  [204, {}, []]
rescue Lettermint::WebhookVerificationError => e
  warn "Rejected a delivery: #{e.reason}"
  [400, { "content-type" => "text/plain" }, ["Invalid signature"]]
end)
