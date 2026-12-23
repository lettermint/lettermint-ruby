# Upgrade guide

- [Upgrade from 0.2 to 1.0](#upgrade-from-02-to-10)

# Upgrade from 0.2 to 1.0

1.0 is the first version that Lettermint maintains. It is a rewrite with the same design as the other official SDKs, so most calls change. 0.2 no longer receives updates, including fixes. RubyGems does not select 1.0 for `gem "lettermint", "~> 0.2"`; change the requirement when the application is ready.

The main reasons for the rewrite:

- 0.2 covered a part of the API with hand-written calls. In 1.0, types and operations are generated from the API specification, and every endpoint has a method.
- In 0.2, an email was a mutable object that `deliver` cleared, also when the request failed, so a retry had to build it again. In 1.0, sending changes nothing: the same email or builder can be sent again with the same idempotency key.
- 0.2 showed the API token when a client was inspected, for example in a console or an error report.

## Highlights

- One client, `Lettermint::Client.new(sending_token:, team_token:)`, replaces `SendingAPI`, `TeamAPI` and `Lettermint.configure`.
- Sending is stateless: `emails.deliver(from:, to:, …, idempotency_key:)`, `emails.deliver_batch` and an immutable `emails.compose` builder.
- Each part uses its own token: `emails` uses the sending token, the Team API the team token. The SDK never falls back to the other token.
- Responses are objects with readers (`domain.id`), not hashes. `object["id"]` still works, and `to_h` returns the plain Hash.
- Query parameters follow the API: `page: { size: 30 }, filter: { status: "verified" }`. Paginated lists have an `each` method that requests the next pages for you.
- An error class for every outcome, including `ConflictError`, `PermissionDeniedError` and `ServerError`, with `status`, `code`, `details` and `errors`.
- The timeout covers the whole request, including the response body. Redirects are not followed.
- Tokens and webhook secrets never appear in `inspect`, logs or errors.
- No runtime dependencies: Faraday is gone, and requests use `Net::HTTP`.

## Requirements

Ruby 3.2 or newer, as before. If your application uses Faraday itself, add it to your own Gemfile: `lettermint` no longer installs it.

## Upgrade with a coding agent

You can let a coding agent (Claude Code, Codex, Cursor, Copilot, …) do the upgrade. Copy this instruction into the agent from your project's root, then review its changes:

````text
Upgrade this project from the `lettermint` gem 0.2 to 1.0.

1. Set `gem "lettermint", "~> 1.0"` in the Gemfile (or the gemspec) and run `bundle update lettermint`. The gem no longer depends on Faraday: if this project uses Faraday itself, add it to the Gemfile.
2. Read the upgrade guide before changing code: `UPGRADE.md` in the installed gem (`bundle show lettermint` prints its path), or https://github.com/lettermint/lettermint-ruby/blob/main/UPGRADE.md. Treat it as the source of truth and don't guess APIs; when unsure, read the installed gem (`lib/lettermint/resources/`, `lib/lettermint/emails.rb`, `lib/lettermint/generated/types.rb`).
3. Find every use of the SDK: `Lettermint.configure`, `Lettermint::SendingAPI`, `Lettermint::TeamAPI`, `Lettermint::Client`, `api_token:`, `.email`, `.from_addr`, `.idempotency_key(`, `.deliver`, `.attach(`, `EmailAttachment`, `SendEmailResponse`, `Lettermint::Webhook`, `verify_headers`, `verify_signature`, raw `client.get/post/put/delete` calls, `page_size:`, `page_cursor:`, the 0.2 error classes, and test doubles or stubs of these.
4. Rewrite each use following the guide's before/after examples:
   - Create one client with `Lettermint::Client.new(sending_token: ...)`, adding `team_token: ...` only where the Team API is used. Keep the project's existing environment variable or credential names. Create it once and share it.
   - Replace `client.email...deliver` with `client.emails.deliver(from: ..., to: ..., ...)`, or with `client.emails.compose...deliver`. Builders are immutable: assign the result of every setter.
   - Pass idempotency keys to `deliver(idempotency_key: ...)`.
   - Attachments become `Lettermint::Attachment.from_path`, `from_bytes` or `from_base64`.
   - Team API: use the renamed methods and the nested query parameters from the guide's tables. Responses are objects: `result["id"]` keeps working, but code that needs a Hash (`fetch`, `each`, `merge`, `is_a?(Hash)`, `symbolize_keys`) must call `to_h` first.
   - Errors: use the 1.0 classes, and rename `status_code` to `status`, `response_body` to `body` and `error_type` to `code`.
   - Webhooks: `Lettermint::Webhook.new(secret).verify(raw_body, headers)`. The body now comes first. Keep passing the raw request body, and keep the secret's `whsec_` prefix.
5. Run the tests and the linter, and fix every error. Don't send real email or call the live API while testing.
6. Finish with a summary: the files you changed, anything you could not migrate with certainty, and behaviour changes I should review.

Never print, log or commit API tokens or webhook secrets.
````

## Create the client

```ruby
# 0.2
Lettermint.configure { |config| config.timeout = 10 }
client = Lettermint::SendingAPI.new(api_token: ENV["LETTERMINT_PROJECT_TOKEN"]) # or Lettermint::Client
team = Lettermint::TeamAPI.new(team_token: ENV["LETTERMINT_TEAM_TOKEN"])

# 1.0
lettermint = Lettermint::Client.new(
  sending_token: ENV.fetch("LETTERMINT_PROJECT_TOKEN"), # for lettermint.emails
  team_token: ENV.fetch("LETTERMINT_TEAM_TOKEN"),       # for the Team API
  timeout: 10
)
```

Pass one token or both. With only one token, calling a part that needs the other raises a `Lettermint::ConfigError` before any request. An invalid option also raises a `ConfigError`; 0.2 raised an `ArgumentError`.

There is no global configuration: pass `base_url:` and `timeout:` to the client. A proxy still comes from the `http_proxy` and `https_proxy` environment variables, or from the new `proxy:` option.

The raw `get`, `post`, `put` and `delete` methods are removed. Use the method of the endpoint; every endpoint has one.

## Send an email

```ruby
# 0.2
response = client.email
                 .from("Acme <hello@acme.com>")
                 .to("jane@example.com")
                 .subject("Welcome")
                 .html("<p>Hi Jane</p>")
                 .idempotency_key("welcome-jane")
                 .deliver

# 1.0: keyword arguments
response = lettermint.emails.deliver(
  from: "Acme <hello@acme.com>",
  to: "jane@example.com",
  subject: "Welcome",
  html: "<p>Hi Jane</p>",
  idempotency_key: "welcome-jane"
)

# 1.0: builder
response = lettermint.emails.compose
                     .from("Acme <hello@acme.com>")
                     .to("jane@example.com")
                     .subject("Welcome")
                     .html("<p>Hi Jane</p>")
                     .deliver(idempotency_key: "welcome-jane")

response.message_id
```

The builder is immutable: each setter returns a new builder and leaves the old one unchanged. If you built an email over several statements, assign the result of each setter:

```ruby
# 0.2: each statement changed the message
email = client.email
email.from("hello@acme.com").to("jane@example.com").subject("Hi").text("Hello")
email.cc("team@acme.com") if copy
email.deliver

# 1.0: keep the returned builder
email = lettermint.emails.compose.from("hello@acme.com").to("jane@example.com").subject("Hi").text("Hello")
email = email.cc("team@acme.com") if copy
email.deliver
```

| 0.2 | 1.0 |
| --- | --- |
| `client.email` | `lettermint.emails.compose`, or `lettermint.emails.deliver(…)` |
| `.from_addr(address)` | `.from(address)` |
| `.idempotency_key(key).deliver` | `.deliver(idempotency_key: key)` |
| `.deliver!` | `.deliver` (it always raises when a request fails) |
| `.html(nil)`, `.text(nil)` were ignored | `nil` removes the field |
| `.attach("a.pdf", base64, content_id: "a")` | `.attach(Lettermint::Attachment.from_base64("a.pdf", base64, content_id: "a"))` |
| `Lettermint::EmailAttachment.new(filename:, content:)` | `Lettermint::Attachment.from_base64(filename, content)` |
| `Lettermint::SendEmailResponse` | `Lettermint::Types::SendMailResponse` |
| — | `tags`, `scheduled_at`, `settings`, `sandbox_result`, `build`, and `emails.deliver_batch` |

The SDK encodes files for you, so you no longer need `Base64`:

```ruby
# 0.2
client.email.attach("invoice.pdf", Base64.strict_encode64(File.binread("invoice.pdf")))

# 1.0
builder = builder.attach(Lettermint::Attachment.from_path("invoice.pdf"))
builder = builder.attach(Lettermint::Attachment.from_bytes("report.csv", csv, content_type: "text/csv"))
```

0.2 raised an `ArgumentError` when the sender, recipient, subject or body was missing. 1.0 leaves this check to the API, which answers with a `Lettermint::ValidationError` that names every field in `errors`.

## Team API

The methods move from `TeamAPI` to the client. Resources are named the same; these calls changed:

| 0.2 (`team = Lettermint::TeamAPI.new(…)`) | 1.0 (`lettermint = Lettermint::Client.new(team_token: …)`) |
| --- | --- |
| `domains.find(id)`, `messages.find(id)`, `projects.find(id)`, `routes.find(id)`, `webhooks.find(id)` | `retrieve(id)` on the same resource |
| `domains.verify_dns(id)` | `domains.verify_dns_records(id)` |
| `projects.routes(project_id).list` | `routes.list(project_id)` |
| `projects.routes(project_id).create(name:, route_type:)` | `routes.create(project_id, name:, route_type:)` |
| `projects.update_members`, `projects.add_member`, `projects.remove_member` | `team.members.update_assignment(user_id, role_id:, project_access:)` |
| `stats.get(from:, to:)` | `stats.retrieve(from:, to:)` |
| `team.get` | `team.retrieve` |
| `team.members` | `team.members.list` |
| `webhooks.deliveries(webhook_id)` | `webhooks.deliveries.list(webhook_id)` |
| `webhooks.delivery(webhook_id, delivery_id)` | `webhooks.deliveries.retrieve(webhook_id, delivery_id)` |

All other methods keep their names and IDs. 1.0 adds methods for project and team API tokens, tracking domains, report forwarding, inbound rules, team invites, roles, DKIM upgrades, analytics, and rescheduling, cancelling and resending messages. See the [README](README.md#team-api) for the full list.

### Query parameters and pagination

Paging, filters and includes use the names and nesting of the API:

| 0.2 | 1.0 |
| --- | --- |
| `page_size: 30, page_cursor: cursor` | `page: { size: 30, cursor: cursor }` |
| `status: "verified"` and other filters of `list` | `filter: { status: "verified" }` |
| `sort: "-created_at"` | `sort: ["-created_at"]` (a String works too) |
| `include: "dnsRecords"` | `include: ["dnsRecords"]` (a String works too) |
| `webhooks.list(page_cursor: cursor)`, `webhooks.deliveries(id, page_cursor: cursor)` | `cursor: cursor` (these lists have a top-level cursor) |

```ruby
# 0.2
page = team.domains.list(page_size: 30, status: "verified")
page["data"].each { |domain| puts domain["domain"] }

# 1.0
page = lettermint.domains.list(page: { size: 30 }, filter: { status: "verified" })
page.data.each { |domain| puts domain.domain }

# 1.0: every page
lettermint.domains.each(filter: { status: "verified" }) { |domain| puts domain.domain }
```

0.2 left out Team API fields that were `nil`. 1.0 sends them as `null`, so that you can clear a value. Leave a field out to keep it. (`emails.deliver` still leaves out `nil` fields.)

### Responses

0.2 returned hashes. 1.0 returns immutable objects from `Lettermint::Types` with a reader for every field:

```ruby
# 0.2
domain = team.domains.find(id)
domain["dns_records"].map { |record| record["hostname"] }
domain.fetch("id")

# 1.0
domain = lettermint.domains.retrieve(id, include: ["dnsRecords"])
domain.dns_records.map(&:hostname)
domain["id"]  # String and Symbol keys work
domain.to_h   # a plain Hash with String keys
```

## Errors

| Situation | 0.2 | 1.0 |
| --- | --- | --- |
| HTTP 400 | `ClientError` | `APIError` |
| HTTP 401 | `AuthenticationError` | `AuthenticationError` |
| HTTP 403 | `AuthenticationError` | `PermissionDeniedError` |
| HTTP 404 | `NotFoundError` | `NotFoundError` |
| HTTP 409 | `HttpRequestError` | `ConflictError` |
| HTTP 422 | `ValidationError` (`error_type`) | `ValidationError` (`code`, `errors`) |
| HTTP 429 | `RateLimitError` | `RateLimitError` (`retry_after` also reads an HTTP date) |
| HTTP 5xx | `HttpRequestError` | `ServerError` (`retry_after`) |
| Any other 4xx | `HttpRequestError` | `APIError` |
| Redirect (3xx) | `HttpRequestError` | `RedirectError` |
| A body that is not the expected JSON | `ResponseParsingError`, `HttpRequestError` or a String | `UnexpectedResponseError` (`status`, `body_excerpt`) |
| Timeout | `TimeoutError` | `TimeoutError` (`timeout`) |
| Network failure | `ConnectionError` (`original_exception`) | `ConnectionError`; the message names the underlying error |
| Invalid argument | `ArgumentError`, or no check | `ConfigError`, or `ClientValidationError` (`field`) for a field of the request |

`APIError` replaces `HttpRequestError` as the class of every 4xx and 5xx response. Its attributes are renamed: `status_code` → `status`, `response_body` → `body`, `error_type` → `code`. `code`, `details` and `message` keep their names. When the API sends no message, `message` is the HTTP reason phrase.

```ruby
# 0.2
begin
  client.email.from(from).to(to).subject("Hi").text("Hello").deliver
rescue Lettermint::ValidationError => e
  puts e.error_type, e.response_body
rescue Lettermint::HttpRequestError => e
  retry_later if e.status_code >= 500
end

# 1.0
begin
  lettermint.emails.deliver(from: from, to: to, subject: "Hi", text: "Hello", idempotency_key: key)
rescue Lettermint::ValidationError => e
  puts e.code, e.errors
rescue Lettermint::ServerError => e
  retry_later(e.retry_after)
end
```

## Webhooks

The secret is a positional argument, `verify` replaces `verify_headers` and takes the raw body first, and the old `verify` is now `verify_signature`. The class method `Webhook.verify_signature` is removed.

```ruby
# 0.2
webhook = Lettermint::Webhook.new(secret: secret)
payload = webhook.verify_headers(headers, raw_body)
payload = webhook.verify(raw_body, signature_header, timestamp: delivery_header.to_i)
payload = Lettermint::Webhook.verify_signature(raw_body, signature_header, secret: secret)
payload["event"]

# 1.0
webhook = Lettermint::Webhook.new(secret)
event = webhook.verify(raw_body, headers)
event = webhook.verify_signature(raw_body, signature_header, delivery_header)
event.event # event["event"] works too
```

- `headers` may be a Hash, a Rack environment or Rails' `request.headers`, so you no longer need to collect the headers yourself.
- `verify` returns a `Lettermint::WebhookPayload` with `id`, `event`, `timestamp` and `data`. `data` is a plain Hash with String keys.
- Every failure is a `WebhookVerificationError` with a `reason`:

| 0.2 | 1.0 `reason` |
| --- | --- |
| `InvalidSignatureError` | `:signature_mismatch` |
| `TimestampToleranceError` | `:timestamp_out_of_tolerance` |
| `WebhookJsonDecodeError` | `:payload_invalid` |
| `WebhookVerificationError` | `:signature_header_missing`, `:signature_header_malformed`, `:delivery_header_missing`, `:delivery_timestamp_mismatch` or `:body_invalid` |
