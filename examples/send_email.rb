# frozen_string_literal: true

# Sends one email.
#
#     LETTERMINT_PROJECT_TOKEN=lm_... ruby examples/send_email.rb you@example.com

require "lettermint"

lettermint = Lettermint::Client.new(sending_token: ENV.fetch("LETTERMINT_PROJECT_TOKEN"))

begin
  result = lettermint.emails.deliver(
    from: ENV.fetch("LETTERMINT_FROM", "Acme <hello@acme.com>"),
    to: ARGV.fetch(0),
    subject: "Hello from Ruby",
    html: "<p>Hello from the Lettermint Ruby SDK.</p>",
    text: "Hello from the Lettermint Ruby SDK.",
    idempotency_key: "ruby-example-#{Time.now.to_i}"
  )
  puts "#{result.message_id}: #{result.status}"
rescue Lettermint::ValidationError => e
  abort "Rejected: #{e.message} #{e.errors}"
rescue Lettermint::Error => e
  abort "#{e.class}: #{e.message}"
end
