# frozen_string_literal: true

module ApiHelpers
  API = "https://api.lettermint.co/v1"
  SENDING = "lm_sending123"
  TEAM = "lm_team_team123"

  def client
    @client ||= Lettermint::Client.new(sending_token: SENDING, team_token: TEAM)
  end

  def stub_api(method, path, body = {}, status: 200, headers: {})
    text = body.is_a?(String) ? body : JSON.generate(body)
    stub_request(method, "#{API}#{path}")
      .to_return(status:, body: text, headers: { "Content-Type" => "application/json" }.merge(headers))
  end

  # The error a block raises, for checking its attributes.
  def error_of
    yield
    nil
  rescue Lettermint::Error => e
    e
  end
end
