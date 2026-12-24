# frozen_string_literal: true

# A Rails app with a mailer. rails_spec.rb runs it in a process of its own, because Rails changes
# core classes. Prints what the mailer did as JSON.

require "rails"
require "action_mailer/railtie"
require "lettermint"

class TestApp < Rails::Application
  config.eager_load = false
  config.logger = Logger.new(nil)
  config.secret_key_base = "test"
  config.action_mailer.delivery_method = :lettermint
  config.action_mailer.lettermint_settings = {
    sending_token: "lm_rails", base_url: ENV.fetch("LETTERMINT_TEST_URL"), proxy: false
  }
end
TestApp.initialize!

class WelcomeMailer < ActionMailer::Base
  default from: "Acme <hello@acme.com>", lettermint: { route: "broadcast" }

  def welcome
    attachments.inline["logo.png"] = "\x89PNG".b
    headers["X-Ticket"] = "12"
    lettermint = { route: "outgoing", scheduled_at: 1.day.from_now, metadata: { user_id: "7" } }
    mail(to: "jane@example.com", subject: "Welcome", lettermint:) do |format|
      format.text { render plain: "Hi Jane" }
      format.html { render html: "<img src=\"#{attachments["logo.png"].url}\">".html_safe }
    end
  end

  def plain
    mail(to: "jane@example.com", subject: "Hi", body: "Hello")
  end
end

messages = [WelcomeMailer.welcome, WelcomeMailer.plain].map(&:deliver_now)
puts JSON.generate(message_ids: messages.map(&:message_id), cid: messages.first.attachments.first.cid)
