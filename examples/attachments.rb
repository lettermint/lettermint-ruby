# frozen_string_literal: true

# Sends an email with a file and an inline image, composed with the builder.
#
#     LETTERMINT_PROJECT_TOKEN=lm_... ruby examples/attachments.rb you@example.com invoice.pdf logo.png

require "lettermint"

recipient, file, logo = ARGV
lettermint = Lettermint::Client.new(sending_token: ENV.fetch("LETTERMINT_PROJECT_TOKEN"))

result = lettermint.emails.compose
                   .from(ENV.fetch("LETTERMINT_FROM", "Acme <billing@acme.com>"))
                   .to(recipient)
                   .subject("Your invoice")
                   .html('<img src="cid:logo"><p>Your invoice is attached.</p>')
                   .attach(Lettermint::Attachment.from_path(file))
                   .attach(Lettermint::Attachment.from_path(logo, content_id: "logo"))
                   .deliver

puts "#{result.message_id}: #{result.status}"
