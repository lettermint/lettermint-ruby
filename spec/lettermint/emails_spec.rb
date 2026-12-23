# frozen_string_literal: true

RSpec.describe Lettermint::Emails do
  let(:email) { { from: "Acme <hello@acme.com>", to: "jane@example.com", subject: "Hi", text: "Hello" } }
  let(:wire) do
    { "from" => "Acme <hello@acme.com>", "to" => ["jane@example.com"], "subject" => "Hi", "text" => "Hello" }
  end

  def last_body
    JSON.parse(@sent)
  end

  before do
    stub_api(:post, "/send", { message_id: "m1", status: "pending" }, status: 202)
      .with { |request| @sent = request.body }
  end

  def tag_error(tags, **)
    error_of { client.emails.deliver(**email, tags:, **) }
  end

  describe "#deliver" do
    it "sends the email and returns the response" do
      response = client.emails.deliver(**email)
      expect(response).to be_a(Lettermint::Types::SendMailResponse)
      expect(response).to have_attributes(message_id: "m1", status: "pending", sandbox: nil)
      expect(last_body).to eq(wire)
      expect(WebMock).to have_requested(:post, "#{ApiHelpers::API}/send").with(
        headers: { "Content-Type" => "application/json", "Accept" => "application/json",
                   "User-Agent" => "lettermint-ruby/#{Lettermint::VERSION} ruby/#{RUBY_VERSION}" }
      )
    end

    it "accepts String keys, Symbols, times and lists of recipients" do
      client.emails.deliver("from" => "a@b.co", to: %w[c@d.co e@f.co], reply_to: "r@b.co", subject: "Hi",
                            sandbox_result: :hard_bounced, scheduled_at: Time.utc(2030, 1, 2, 3, 4, 5),
                            settings: { track_opens: false }, metadata: { user_id: "7" })
      expect(last_body).to eq(
        "from" => "a@b.co", "to" => %w[c@d.co e@f.co], "reply_to" => ["r@b.co"], "subject" => "Hi",
        "sandbox_result" => "hard_bounced", "scheduled_at" => "2030-01-02T03:04:05Z",
        "settings" => { "track_opens" => false }, "metadata" => { "user_id" => "7" }
      )
    end

    it "leaves out nil fields and does not change its arguments" do
      frozen = email.merge(cc: nil, tag: nil).freeze
      client.emails.deliver(**frozen)
      expect(last_body).to eq(wire)
    end

    it "sends the idempotency key as a header" do
      client.emails.deliver(**email, idempotency_key: "order-1")
      expect(WebMock).to have_requested(:post,
                                        "#{ApiHelpers::API}/send").with(headers: { "Idempotency-Key" => "order-1" })
      expect(last_body).to eq(wire)
      ["", "a\nb", 5].each do |key|
        error = error_of { client.emails.deliver(**email, idempotency_key: key) }
        expect(error).to be_a(Lettermint::ClientValidationError).and have_attributes(field: "idempotency_key")
      end
    end

    it "treats binary strings as UTF-8 and converts other encodings" do
      client.emails.deliver(**email, subject: "Grüße".b, text: "Grüße".encode("ISO-8859-1"))
      expect(last_body).to include("subject" => "Grüße", "text" => "Grüße")
    end

    it "rejects values that JSON cannot represent" do
      [Object.new, "\xFF", Float::NAN].each do |value|
        error = error_of { client.emails.deliver(**email, metadata: { key: value }) }
        expect(error).to be_a(Lettermint::ClientValidationError).and have_attributes(field: "metadata.key", cause: nil)
      end
    end
  end

  describe "tags" do
    it "accepts valid tags" do
      tags = Array.new(20) { |index| { name: "tag-#{index}", value: "v_#{index}" } }
      expect(tag_error(tags)).to be_nil
      expect(last_body["tags"].first).to eq("name" => "tag-0", "value" => "v_0")
    end

    it "rejects invalid tags" do
      tag = { name: "a", value: "b" }
      {
        "tags" => "Message tags must be an Array of { name:, value: } hashes.",
        [{ name: "a" }] => "Message tags must be { name:, value: } hashes with String values.",
        [{ name: "a b", value: "c" }] => "Message tag names must match ^[A-Za-z0-9_-]{1,32}$.",
        [{ name: "a\n", value: "c" }] => "Message tag names must match ^[A-Za-z0-9_-]{1,32}$.",
        [{ name: "__LetterMint_x", value: "c" }] => "Message tag names must not start with __lettermint.",
        [{ name: "a", value: "" }] => "Message tag values must match ^[A-Za-z0-9_-]{1,64}$.",
        [tag, tag] => "Message tag names must be unique (case-sensitive).",
        [tag] * 21 => "No more than 20 message tags are permitted."
      }.each do |tags, message|
        expect(tag_error(tags)).to be_a(Lettermint::ClientValidationError).and have_attributes(message:, field: "tags")
      end
      expect(tag_error([tag] * 20, tag: "legacy").message).to eq(
        "A legacy tag and no more than 19 message tags are permitted."
      )
      expect(WebMock).not_to have_requested(:post, "#{ApiHelpers::API}/send")
    end
  end

  describe "attachments" do
    it "encodes attachments" do
      client.emails.deliver(**email, attachments: [
                              Lettermint::Attachment.from_bytes("a.txt", "hé", content_type: "text/plain"),
                              Lettermint::Attachment.from_path(__FILE__, content_id: "cid"),
                              { filename: "b.txt", content: "aGk=", content_id: nil }
                            ])
      expect(last_body["attachments"]).to eq(
        [{ "filename" => "a.txt", "content" => "aMOp", "content_type" => "text/plain" },
         { "filename" => "emails_spec.rb", "content" => [File.binread(__FILE__)].pack("m0"), "content_id" => "cid" },
         { "filename" => "b.txt", "content" => "aGk=" }]
      )
    end

    it "rejects invalid attachments" do
      [{ filename: "", content: "aGk=" }, { filename: "a.txt" }, { filename: "a.pdf", content: "%PDF-1.7 raw" }, 5]
        .each do |attachment|
          error = error_of { client.emails.deliver(**email, attachments: [attachment]) }
          expect(error).to be_a(Lettermint::ClientValidationError).and have_attributes(field: "attachments[0]")
        end
      expect { Lettermint::Attachment.from_bytes("a.txt", nil) }.to raise_error(Lettermint::ClientValidationError)
      expect { Lettermint::Attachment.from_base64("a.txt", "é") }.to raise_error(Lettermint::ClientValidationError)
    end

    it "does not print the content" do
      attachment = Lettermint::Attachment.from_bytes("a.txt", "secret content")
      expect(attachment.inspect).to eq('#<Lettermint::Attachment filename="a.txt" content=<20 Base64 characters>>')
      expect(client.emails.compose.attach(attachment).inspect).not_to include(attachment.content)
    end
  end

  describe "#deliver_batch" do
    it "sends emails and builders, each with its own idempotency key" do
      stub_request(:post, "#{ApiHelpers::API}/send/batch").with { |request| @sent = request.body }
                                                          .to_return(status: 202, body: JSON.generate([{
                                                            message_id: "1", status: "pending"
                                                          }] * 2))
      builder = client.emails.compose(**email)
      results = client.emails.deliver_batch([builder, builder.build.merge(idempotency_key: "k")],
                                            idempotency_key: "all")
      expect(results).to all(be_a(Lettermint::Types::SendMailResponse))
      expect(last_body).to eq([wire, wire.merge("idempotency_key" => "k")])
      expect(WebMock).to have_requested(:post,
                                        "#{ApiHelpers::API}/send/batch").with(headers: { "Idempotency-Key" => "all" })
    end

    it "names the position of an invalid email" do
      expect { client.emails.deliver_batch(email) }.to raise_error(Lettermint::ClientValidationError, /takes an Array/)
      error = error_of { client.emails.deliver_batch([email, email.merge(tags: [{}])]) }
      expect(error.field).to eq("messages[1].tags")
      expect(error_of { client.emails.deliver_batch([nil]) }.field).to eq("messages[0]")
    end
  end

  describe Lettermint::EmailBuilder do
    it "builds and sends an email" do
      builder = client.emails.compose
                      .from("a@b.co").to("c@d.co", "e@f.co").cc(["g@h.co"]).bcc("i@j.co").reply_to("k@l.co")
                      .subject("Hi").html("<p>Hi</p>").text("Hi").headers("X-A" => "1").metadata(id: "7")
                      .tag("legacy").tags([{ name: "a", value: "b" }]).route("transactional")
                      .scheduled_at("tomorrow 9am").settings(track_opens: true).sandbox_result("delivered")
                      .attach({ filename: "a.txt", content: "aGk=" })
      builder.deliver(idempotency_key: "k", timeout: 5)
      expect(last_body).to eq(builder.build).and eq(
        "from" => "a@b.co", "to" => %w[c@d.co e@f.co], "cc" => ["g@h.co"], "bcc" => ["i@j.co"],
        "reply_to" => ["k@l.co"], "subject" => "Hi", "html" => "<p>Hi</p>", "text" => "Hi",
        "headers" => { "X-A" => "1" }, "metadata" => { "id" => "7" }, "tag" => "legacy",
        "tags" => [{ "name" => "a", "value" => "b" }],
        "route" => "transactional", "scheduled_at" => "tomorrow 9am", "settings" => { "track_opens" => true },
        "sandbox_result" => "delivered", "attachments" => [{ "filename" => "a.txt", "content" => "aGk=" }]
      )
    end

    it "is immutable" do
      base = client.emails.compose(**email)
      changed = base.to("other@example.com").text(nil).attach(Lettermint::Attachment.from_bytes("a.txt", "a"))
      expect(base.build).to eq(wire)
      expect(changed.build).not_to have_key("text")
      expect(changed.attach(Lettermint::Attachment.from_bytes("b.txt", "b")).build["attachments"].length).to eq(2)
      base.build["to"] << "extra@example.com"
      expect(base.build).to eq(wire)
      expect(base).to be_frozen.and eq(client.emails.compose(**email))
    end

    it "validates in the setter" do
      expect { client.emails.compose.tags([{ name: "a b", value: "c" }]) }.to raise_error(Lettermint::ClientValidationError)
    end
  end
end
