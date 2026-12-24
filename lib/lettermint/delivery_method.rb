# frozen_string_literal: true

require_relative "client"
require_relative "errors"
require_relative "mail_message"

module Lettermint
  # Delivers the emails of Action Mailer, or of the `mail` gem, through the Lettermint API.
  #
  # In a Rails app the delivery method is registered as `:lettermint`:
  #
  #     config.action_mailer.delivery_method = :lettermint
  #     config.action_mailer.lettermint_settings = { sending_token: ENV["LETTERMINT_PROJECT_TOKEN"] }
  #
  # Without Rails, register it yourself:
  #
  #     ActionMailer::Base.add_delivery_method :lettermint, Lettermint::DeliveryMethod
  #     Mail.defaults { delivery_method Lettermint::DeliveryMethod, sending_token: "lm_..." }
  #
  # A mailer sets the Lettermint fields of an email with `lettermint:`:
  #
  #     mail(to: user.email, subject: "Welcome", lettermint: { route: "outgoing", metadata: { user_id: "7" } })
  class DeliveryMethod
    CLIENT_MUTEX = Mutex.new
    private_constant :CLIENT_MUTEX

    class << self
      # Action Mailer creates a delivery method for every email. Sharing the client of the latest
      # settings keeps its connections open between emails.
      #
      # @api private
      def client(options)
        CLIENT_MUTEX.synchronize do
          unless @client && @options == options
            @client = Client.new(**options)
            @options = options
          end
          @client
        end
      end
    end

    # @return [Hash{Symbol => Object}] includes the sending token
    attr_reader :settings

    # @param settings [Hash] `sending_token`, and optionally the `base_url`, `timeout` and `proxy` of
    #   {Client#initialize}. With `return_response: true`, `Mail::Message#deliver!` returns the response.
    def initialize(settings = {})
      @settings = settings.to_h.transform_keys(&:to_sym)
    end

    # Sends an email and sets its `message_id` to the ID of the Lettermint message. An email with
    # `X-LM-Preserve-Message-ID` keeps its own Message-ID.
    #
    # @param mail [Mail::Message]
    # @return [Types::SendMailResponse]
    # @raise [Error]
    def deliver!(mail)
      if settings[:sending_token].to_s.empty?
        raise ConfigError, "The :lettermint delivery method needs a sending_token; set it in lettermint_settings."
      end

      message = MailMessage.new(mail)
      response = self.class.client(settings.except(:return_response)).emails.deliver(**message.to_h)
      mail.message_id = response.message_id unless message.preserve_message_id?
      response
    end

    # @return [String] without the settings, which hold the token
    def inspect
      "#<#{self.class}>"
    end
  end
end
