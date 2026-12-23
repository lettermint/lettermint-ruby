# frozen_string_literal: true

RSpec.describe Lettermint::Error do
  def error_for(status, body = "", headers = {})
    stub_api(:get, "/domains/1", body, status:, headers:)
    error_of { client.domains.retrieve("1") }
  end

  it "maps statuses to classes" do
    { 400 => Lettermint::APIError, 401 => Lettermint::AuthenticationError, 403 => Lettermint::PermissionDeniedError,
      404 => Lettermint::NotFoundError, 409 => Lettermint::ConflictError, 410 => Lettermint::APIError,
      422 => Lettermint::ValidationError, 429 => Lettermint::RateLimitError, 500 => Lettermint::ServerError,
      503 => Lettermint::ServerError }.each do |status, type|
      expect(error_for(status,
                       { message: "No" })).to be_an_instance_of(type).and have_attributes(status:, message: "No")
    end
  end

  it "reads every error shape of the API" do
    nested = { error: { code: "DOMAIN_LIMIT", message: "Too many", details: { limit: 5 } } }
    expect(error_for(403,
                     nested)).to have_attributes(code: "DOMAIN_LIMIT", message: "Too many", details: { "limit" => 5 })
    expect(error_for(409, { error: "conflict", message: "Busy" })).to have_attributes(code: "conflict", message: "Busy")
    expect(error_for(422, { message: "Invalid", errors: { domain: ["Taken"] } })).to have_attributes(
      errors: { "domain" => ["Taken"] }, body: { "message" => "Invalid", "errors" => { "domain" => ["Taken"] } }
    )
    expect(error_for(422, { error: "x" }).errors).to be_nil
    expect(error_for(404)).to have_attributes(message: "HTTP 404", body: nil, code: nil)
    expect(error_for(400, "[1]")).to have_attributes(message: "HTTP 400", body: [1])
  end

  it "reads Retry-After as seconds or a date" do
    expect(error_for(429, {}, "Retry-After" => "12").retry_after).to eq(12)
    expect(error_for(503, {}, "Retry-After" => (Time.now + 30).httpdate).retry_after).to be_between(28, 31)
    expect(error_for(503, {}, "Retry-After" => "Wed, 21 Oct 2015 07:28:00 GMT").retry_after).to eq(0)
    expect(error_for(429, {}, "Retry-After" => "soon").retry_after).to be_nil
    expect(error_for(429).retry_after).to be_nil
  end

  it "reports a response that is not JSON" do
    error = error_for(502, "<html>#{"x" * 300}", "Content-Type" => "text/html; charset=utf-8")
    expect(error).to be_an_instance_of(Lettermint::UnexpectedResponseError).and have_attributes(
      status: 502, cause: nil,
      message: "The Lettermint API answered with HTTP 502 and a body that is not JSON (text/html)."
    )
    expect(error.body_excerpt.length).to eq(201)
    expect(error_for(200, "")).to have_attributes(message: /empty body where JSON was expected/)
    expect(error_for(200, "{")).to have_attributes(message: /not valid JSON/, body_excerpt: "{")
  end

  it "does not follow redirects" do
    error = error_for(302, "", "Location" => "https://evil.example/")
    expect(error).to be_a(Lettermint::RedirectError).and have_attributes(status: 302)
  end

  it "keeps its attributes when it is dumped, for background jobs" do
    error = Marshal.load(Marshal.dump(error_for(404, { error: { code: "X", message: "Gone" } })))
    expect(error).to have_attributes(status: 404, code: "X", message: "Gone")
    expect(error.inspect).to eq('#<Lettermint::NotFoundError status=404 code="X" message="Gone">')
  end
end
