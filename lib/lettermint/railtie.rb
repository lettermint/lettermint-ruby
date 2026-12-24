# frozen_string_literal: true

require "rails/railtie"

require_relative "delivery_method"

module Lettermint
  # Registers {DeliveryMethod} as `:lettermint` in a Rails app.
  class Railtie < ::Rails::Railtie
    # Rails applies `config.action_mailer.lettermint_settings` in `action_mailer.set_configs`, which
    # needs the delivery method to exist.
    initializer "lettermint.action_mailer", before: "action_mailer.set_configs" do
      ActiveSupport.on_load(:action_mailer) { add_delivery_method :lettermint, Lettermint::DeliveryMethod }
    end
  end
end
