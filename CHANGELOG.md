# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [v1.1.0](https://github.com/lettermint/lettermint-ruby/compare/v1.0.0...v1.1.0) - 2026-12-24

### What's Changed

* chore(deps): bump the dev-dependencies group with 2 updates by @dependabot\[bot\] in https://github.com/lettermint/lettermint-ruby/pull/18
* chore(deps): bump actions/create-github-app-token from 3.4.0 to 3.5.0 by @dependabot\[bot\] in https://github.com/lettermint/lettermint-ruby/pull/17
* feat: Action Mailer delivery method for Rails by @bjarn in https://github.com/lettermint/lettermint-ruby/pull/19

### New Contributors

* @dependabot\[bot\] made their first contribution in https://github.com/lettermint/lettermint-ruby/pull/18

**Full Changelog**: https://github.com/lettermint/lettermint-ruby/compare/v1.0.0...v1.1.0

## [v1.0.0](https://github.com/lettermint/lettermint-ruby/compare/v0.2.1...v1.0.0) - 2026-12-23

Lettermint now maintains the `lettermint` gem. Thank you [@delano](https://github.com/delano) of [Onetime Secret](https://onetimesecret.com), who created it and wrote every version up to 0.2.

1.0 is a rewrite with the same design as the other official Lettermint SDKs. Most calls change, so read the [upgrade guide](https://github.com/lettermint/lettermint-ruby/blob/v1.0.0/UPGRADE.md) before you update from 0.2. 0.2 no longer receives updates.

```ruby
lettermint = Lettermint::Client.new(sending_token: ENV.fetch("LETTERMINT_PROJECT_TOKEN"))

lettermint.emails.deliver(
  from: "Acme <hello@acme.com>",
  to: "jane@example.com",
  subject: "Welcome to Acme",
  text: "Thanks for signing up."
)
```
* **One client:** `Lettermint::Client` replaces `SendingAPI`, `TeamAPI` and `Lettermint.configure`.
* **The whole API:** every endpoint has a method, with RBS signatures.
* **Safe to retry:** sending no longer clears the email, so you can send it again with the same idempotency key. The new `emails.compose` builder is immutable.
* **Batch sending:** `emails.deliver_batch` sends up to 500 emails in one request.
* **Pagination:** lists have an `each` method that requests the next pages for you.
* **Typed errors:** an error class for each outcome, with `status`, `code`, `details` and `errors`.
* **Safer defaults:** tokens and webhook secrets stay out of `inspect` and error messages, redirects are not followed, and the timeout covers the whole request.
* **No runtime dependencies:** Faraday is gone. The gem still runs on Ruby 3.2 and newer.

### What's Changed

* feat!: Lettermint Ruby SDK 1.0 by @bjarn in https://github.com/lettermint/lettermint-ruby/pull/16

**Full Changelog**: https://github.com/lettermint/lettermint-ruby/compare/v0.2.1...v1.0.0

## [0.2.1](https://github.com/lettermint/lettermint-ruby/compare/v0.2.0...v0.2.1) - 2026-10-16

### Added

- `NotFoundError` for HTTP 404 responses (subclass of `HttpRequestError`)
- `code` and `details` readers on `HttpRequestError`, inherited by every subclass

### Changed

- Error bodies are parsed from the three shapes used by the official Lettermint SDKs: `{"error":{"code","message","details"}}`, `{"error":"<string>"}`, and `{"message":"<string>"}`
- Error message resolves from `error.message`, then top-level `message`, then `"HTTP <status>"`; the per-status fallback literals (`Unknown client error`, `Validation error`, `Rate limit exceeded`) are removed
- `response_body` keeps non-JSON bodies as a String (for example an HTML 404 page from a proxy); empty bodies are nil
- A String `error` value is now exposed as `code` and no longer used as the message; a 400 with `{"error":"..."}` and no `message` reports `HTTP 400`

### Fixed

- 400 responses with an `{"error":{...}}` body produced a stringified Hash as the message
- 422 responses with an `{"error":{...}}` body set `error_type` to a Hash; it is now the `code` string

## [0.2.0](https://github.com/lettermint/lettermint-ruby/compare/v0.1.0...v0.2.0) - 2026-04-01

### Added

- `TeamAPI` for managing team resources (members, invitations)
- `SendingAPI` for domain and sender identity management
- Resource class infrastructure (`BaseResource`, `Resource`)
- Raw HTTP methods (`Client#get`, `#post`, `#put`, `#delete`) for arbitrary endpoint access
- `ConnectionError` for network-level failures

### Changed

- HTTP response body validation before JSON parsing

### Fixed

- TypeError leak in webhook header parsing
- Blank recipient validation

## [0.1.0](https://github.com/lettermint/lettermint-ruby/releases/tag/v0.1.0) - 2026-02-18

### Added

- Email sending via `Client#email` with fluent builder interface
- Support for to, cc, bcc, reply-to, attachments, custom headers, metadata, tags, and routing
- `deliver` method (avoids `Object#send` collision)
- Idempotency key support for safe retries
- `SendEmailResponse` and `EmailAttachment` frozen value objects (`Data.define`)
- HMAC-SHA256 webhook signature verification via `Webhook`
- Timestamp tolerance checking (default 300s)
- Instance and class-level verification methods
- Typed error hierarchy: `HttpRequestError`, `ValidationError`, `ClientError`, `TimeoutError`, `WebhookVerificationError`, `InvalidSignatureError`, `TimestampToleranceError`, `WebhookJsonDecodeError`
- Faraday-based HTTP transport with `x-lettermint-token` authentication
- Block-style client configuration
- Full RSpec test suite (86 examples)
- RuboCop configuration
