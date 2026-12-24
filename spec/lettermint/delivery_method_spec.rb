# frozen_string_literal: true

require "mail"

RSpec.describe Lettermint::DeliveryMethod do
  let(:settings) { { sending_token: ApiHelpers::SENDING } }

  before do
    stub_api(:post, "/send", { message_id: "m1", status: "pending" }, status: 202).with do |request|
      @body = JSON.parse(request.body)
      @request_headers = request.headers
    end
  end

  # Sets the fields one by one, as Action Mailer does; `Mail.new(fields)` changes the case of header names.
  def mail(**fields)
    message = Mail.new
    message.delivery_method(described_class, settings)
    fields = { from: "hello@acme.com", to: "jane@example.com", subject: "Hi", body: "Hello" }.merge(fields)
    fields.each { |name, value| message[name] = value }
    message
  end

  def deliver(...)
    mail(...).tap(&:deliver)
  end

  describe "the email" do
    it "sends the addresses, subject and body" do
      message = deliver(from: "Zoë <hello@acme.com>", to: ['"Doe, Jane" <jane@example.com>', "john@example.com"],
                        cc: "cc@example.com", bcc: "bcc@example.com", reply_to: "Help <help@acme.com>",
                        subject: "Grüße", body: "Héllo")
      expect(@body).to eq(
        "from" => '"Zoë" <hello@acme.com>', "to" => ['"Doe, Jane" <jane@example.com>', "john@example.com"],
        "cc" => ["cc@example.com"], "bcc" => ["bcc@example.com"], "reply_to" => ["Help <help@acme.com>"],
        "subject" => "Grüße", "text" => "Héllo"
      )
      expect(message.message_id).to eq("m1")
    end

    it "sends one HTML body" do
      deliver(body: "<p>Hi</p>", content_type: "text/html; charset=UTF-8")
      expect(@body).to include("html" => "<p>Hi</p>")
      expect(@body).not_to include("text", "headers", "attachments")
    end

    it "finds the bodies of an email that was parsed from its source" do
      source = Mail.new(from: "a@acme.com", to: "b@example.com", subject: "Grüße") do
        text_part { body "Grüße" }
        html_part do
          content_type "text/html; charset=ISO-8859-1"
          body "<p>Grüße</p>".encode("ISO-8859-1")
        end
        add_file filename: "a.bin", content: "\x00\r\n\xFF\n".b
      end
      parsed = Mail.new(source.encoded)
      parsed.delivery_method(described_class, settings)
      parsed.deliver
      expect(@body).to include("subject" => "Grüße", "text" => "Grüße", "html" => "<p>Grüße</p>")
      expect(@body["attachments"].first["content"].unpack1("m")).to eq("\x00\r\n\xFF\n".b)
    end

    it "sends an address that Mail cannot parse, so that the API reports it" do
      deliver(to: "not an address <")
      expect(@body["to"]).to eq(["not an address <"])
    end

    it "sends custom headers" do
      deliver("X-Ticket" => "Größe 12", "List-Unsubscribe" => "<https://acme.com/#{"u" * 90}>",
              "In-Reply-To" => "<1@acme.com>", "Message-ID" => "<2@acme.com>",
              "Date" => "Thu, 24 Dec 2026 10:00:00 +0000")
      expect(@body["headers"]).to eq("X-Ticket" => "Größe 12", "In-Reply-To" => "<1@acme.com>",
                                     "List-Unsubscribe" => "<https://acme.com/#{"u" * 90}>")
    end
  end

  describe "attachments" do
    it "sends files, inline images and calendar invitations" do
      message = mail
      message.attachments["report.csv"] = "a\r\nb\n"
      message.attachments["invite.ics"] = { mime_type: "text/calendar; method=REQUEST", content: "BEGIN" }
      message.attachments.inline["logo.png"] = "\x89PNG".b
      cid = message.attachments["logo.png"].cid
      message.deliver
      expect(@body["attachments"]).to eq(
        [{ "filename" => "report.csv", "content" => ["a\r\nb\n"].pack("m0"), "content_type" => "text/csv" },
         { "filename" => "invite.ics", "content" => "QkVHSU4=", "content_type" => "text/calendar; method=REQUEST" },
         { "filename" => "logo.png", "content" => "iVBORw==", "content_type" => "image/png",
           "content_id" => cid }]
      )
    end

    it "sends a calendar part without a filename as an invitation" do
      message = mail(content_type: "multipart/alternative", body: nil)
      message.add_part(Mail::Part.new(content_type: "text/plain", body: "Hi"))
      message.add_part(Mail::Part.new(content_type: "text/calendar; method=REQUEST", body: "BEGIN"))
      message.deliver
      expect(@body).to include("text" => "Hi", "attachments" => [
                                 { "filename" => "invite.ics", "content" => "QkVHSU4=",
                                   "content_type" => "text/calendar; method=REQUEST" }
                               ])
    end

    it "reads a body that is marked as inline" do
      deliver(content_disposition: "inline")
      expect(@body).to include("text" => "Hello")
      expect(@body).not_to include("attachments")
    end

    it "does not drop a part that the API cannot send" do
      message = mail(content_type: "multipart/mixed", body: nil)
      2.times { message.add_part(Mail::Part.new(content_type: "text/plain", body: "Hi")) }
      expect(error_of { message.deliver }).to be_a(Lettermint::ClientValidationError)
        .and have_attributes(field: "attachments", message: %r{filename for the text/plain part})
      expect(WebMock).not_to have_requested(:any, /./)
    end
  end

  describe "Lettermint fields" do
    let(:options) do
      { route: "outgoing", tag: "welcome", tags: [{ name: "campaign", value: "spring" }], metadata: { user_id: "7" },
        settings: { track_opens: false }, scheduled_at: Time.utc(2030, 1, 2), sandbox_result: "delivered",
        idempotency_key: "welcome-7" }
    end

    it "reads them from lettermint:" do
      deliver(lettermint: options)
      expect(@body).to include(
        "route" => "outgoing", "tag" => "welcome", "tags" => [{ "name" => "campaign", "value" => "spring" }],
        "metadata" => { "user_id" => "7" }, "settings" => { "track_opens" => false },
        "scheduled_at" => "2030-01-02T00:00:00Z", "sandbox_result" => "delivered"
      )
      expect(@body).not_to include("headers", "idempotency_key")
      expect(@request_headers).to include("Idempotency-Key" => "welcome-7")
    end

    it "rejects unknown fields and other values" do
      expect(error_of { deliver(lettermint: { rout: "x" }) }).to be_a(Lettermint::ClientValidationError)
        .and have_attributes(field: "lettermint", message: /Unknown lettermint option: rout\. Use route,/)
      expect(error_of { deliver(lettermint: "x") }).to be_a(Lettermint::ClientValidationError)
      expect(WebMock).not_to have_requested(:any, /./)
    end

    it "reads the headers of the SMTP relay" do
      deliver("X-Lettermint-Route" => "broadcast", "X-LM-Tag" => "welcome",
              "X-LM-Tags" => "campaign=spring, environment=production", "X-LM-Metadata-order-id" => "12",
              "X-LM-Metadata-UserID" => "7", "X-LM-Override-Track-Opens" => "false",
              "X-LM-Override-Track-Clicks" => "1", "X-LM-Override-TLS" => "Enforced",
              "X-LM-Scheduled-At" => "tomorrow at 9am", "X-Lettermint-Sandbox-Result" => "delivered",
              "Idempotency-Key" => "welcome-7")
      expect(@body).to include(
        "route" => "broadcast", "tag" => "welcome",
        "tags" => [{ "name" => "campaign", "value" => "spring" }, { "name" => "environment", "value" => "production" }],
        "metadata" => { "order-id" => "12", "UserID" => "7" },
        "settings" => { "track_opens" => false, "track_clicks" => true, "tls" => "enforced" },
        "scheduled_at" => "tomorrow at 9am", "sandbox_result" => "delivered"
      )
      expect(@body).not_to include("headers")
      expect(@request_headers).to include("Idempotency-Key" => "welcome-7")
    end

    it "rejects malformed tags in a header" do
      ["campaign", "a=b,", "a=b, a=c"].each do |value|
        expect(error_of { deliver("X-LM-Tags" => value) }).to be_a(Lettermint::ClientValidationError)
      end
    end

    it "lets lettermint: win over a header" do
      deliver("X-Lettermint-Route" => "broadcast", lettermint: { "route" => "outgoing" })
      expect(@body["route"]).to eq("outgoing")
    end

    it "keeps the Message-ID when the email asks for it" do
      message = deliver(message_id: "<ticket-1@acme.com>", "X-LM-Preserve-Message-ID" => "true")
      expect(@body["headers"]).to eq("Message-ID" => "<ticket-1@acme.com>", "X-LM-Preserve-Message-ID" => "true")
      expect(message.message_id).to eq("ticket-1@acme.com")
    end
  end

  describe "the settings" do
    it "needs a sending token" do
      [{}, { sending_token: nil }, { sending_token: "" }].each do |value|
        expect(error_of { described_class.new(value).deliver!(mail) }).to be_a(Lettermint::ConfigError)
          .and have_attributes(message: /lettermint_settings/)
      end
    end

    it "returns the response with return_response" do
      message = mail
      expect(message.deliver!).to equal(message)
      settings[:return_response] = true
      expect(mail.deliver!).to be_a(Lettermint::Types::SendMailResponse).and have_attributes(message_id: "m1")
    end

    it "sends each email with its own token and reuses the client" do
      allow(Lettermint::Client).to receive(:new).and_call_original
      %w[lm_one lm_one lm_two].each do |token|
        described_class.new(sending_token: token).deliver!(mail)
        expect(@request_headers).to include("X-Lettermint-Token" => token)
      end
      expect(Lettermint::Client).to have_received(:new).twice
    end

    it "does not show the token" do
      expect(described_class.new(settings).inspect).to eq("#<Lettermint::DeliveryMethod>")
    end
  end

  it "raises the errors of the API and leaves the Message-ID" do
    stub_api(:post, "/send", { message: "Invalid", errors: { to: ["Invalid"] } }, status: 422)
    message = mail(message_id: "<1@acme.com>")
    expect(error_of { message.deliver }).to be_a(Lettermint::ValidationError).and have_attributes(status: 422)
    expect(message.message_id).to eq("1@acme.com")
  end
end
