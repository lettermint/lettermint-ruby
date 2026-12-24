# Lettermint Ruby SDK

[![Gem Version](https://img.shields.io/gem/v/lettermint?style=flat-square)](https://rubygems.org/gems/lettermint)
[![Gem Downloads](https://img.shields.io/gem/dt/lettermint?style=flat-square)](https://rubygems.org/gems/lettermint)
[![GitHub Tests](https://img.shields.io/github/actions/workflow/status/lettermint/lettermint-ruby/ci.yml?branch=main&label=tests&style=flat-square)](https://github.com/lettermint/lettermint-ruby/actions?query=workflow%3ACI+branch%3Amain)
[![License](https://img.shields.io/github/license/lettermint/lettermint-ruby?style=flat-square)](https://github.com/lettermint/lettermint-ruby/blob/main/LICENSE)
[![Join our Discord server](https://img.shields.io/discord/1305510095588819035?logo=discord&logoColor=eee&label=Discord&labelColor=464ce5&color=0D0E28&cacheSeconds=43200)](https://lettermint.co/r/discord)

The official Ruby SDK for [Lettermint](https://lettermint.co). It runs on Ruby 3.2 and newer, has no runtime dependencies, is thread-safe and ships with RBS signatures.

Upgrading from 0.x? Read [UPGRADE.md](UPGRADE.md).

## Installation

Add the gem to your bundle:

```bash
bundle add lettermint
```

## Quick start

Create a client with a project sending token and send an email:

```ruby
require "lettermint"

lettermint = Lettermint::Client.new(sending_token: ENV.fetch("LETTERMINT_PROJECT_TOKEN"))

result = lettermint.emails.deliver(
  from: "Acme <hello@acme.com>",
  to: "jane@example.com",
  subject: "Welcome to Acme",
  html: "<p>Thanks for signing up.</p>",
  text: "Thanks for signing up."
)

puts result.message_id, result.status # "…", "pending"
```

## Tokens

Lettermint has two kinds of API tokens:

| Argument | Token | Used by | Sent as |
| --- | --- | --- | --- |
| `sending_token:` | Project sending token (`lm_…`) | `lettermint.emails` | `x-lettermint-token` header |
| `team_token:` | Team API token (`lm_team_…`) | Every other part (domains, messages, projects, …) | `Authorization: Bearer` header |

Pass one or both:

```ruby
lettermint = Lettermint::Client.new(
  sending_token: ENV.fetch("LETTERMINT_PROJECT_TOKEN"),
  team_token: ENV.fetch("LETTERMINT_TEAM_TOKEN")
)
```

Each part uses its own token and never falls back to the other one. If the token a method needs is missing, it raises a `Lettermint::ConfigError` that names the argument (`domains.list needs team_token; …`), before any request. `lettermint.ping` uses the team token when it is set, otherwise the sending token. `messages.reschedule`, `messages.cancel` and `messages.resend` accept either token in the same way.

You can also pass a single token. The SDK chooses its type by the format: `lm_team_` followed by letters and digits is a team token, and `lm_` followed by letters and digits is a sending token. Any other value, such as an SSO verification token (`lm_sso_…`), raises a `Lettermint::ConfigError`; pass `sending_token:` or `team_token:` explicitly in that case.

```ruby
lettermint = Lettermint::Client.new(ENV.fetch("LETTERMINT_TOKEN"))
lettermint = Lettermint::Client.new(ENV.fetch("LETTERMINT_TOKEN"), timeout: 10) # with options
```

Error messages never contain the token, and `lettermint.inspect` shows tokens as `[redacted]`.

### Options

| Argument | Default | Description |
| --- | --- | --- |
| `sending_token:` | | Project sending token. |
| `team_token:` | | Team API token. |
| `base_url:` | `https://api.lettermint.co/v1` | API base URL. |
| `timeout:` | `30` | Request timeout in seconds. It covers the whole request, including the response body. Every method also takes `timeout:`. |
| `proxy:` | from the environment | URL of an HTTP proxy, such as `http://user:password@proxy.example:8080`. By default `http_proxy`, `https_proxy` and `no_proxy` apply; `false` uses no proxy. |

The client holds no per-email state and is thread-safe, so create it once and share it, for example in a Rails initializer:

```ruby
# config/initializers/lettermint.rb
LETTERMINT = Lettermint::Client.new(sending_token: Rails.application.credentials.lettermint_token)
```

It keeps idle connections open for reuse, also after a process forks (Puma, Sidekiq, …). Call `close` when you are done with a client before the process ends.

## Sending email

`emails.deliver` takes the fields of the API as keyword arguments (`reply_to:`, `scheduled_at:`, `sandbox_result:`, …). `to:`, `cc:`, `bcc:` and `reply_to:` take one address or an array. Fields that are `nil` are left out.

```ruby
lettermint.emails.deliver(
  from: "Acme <hello@acme.com>",
  to: ["jane@example.com", "john@example.com"],
  reply_to: "support@acme.com",
  subject: "Your order has shipped",
  html: html,
  metadata: { order_id: "1234" }
)
```

### The email builder

`emails.compose` returns an immutable builder. Every setter returns a new builder and leaves the original unchanged, so you can keep a base builder and reuse it, also across threads:

```ruby
welcome = lettermint.emails.compose
                    .from("Acme <hello@acme.com>")
                    .subject("Welcome to Acme")
                    .tags([{ name: "campaign", value: "welcome" }])

welcome.to("jane@example.com").html("<p>Hi Jane</p>").deliver
welcome.to("john@example.com").html("<p>Hi John</p>").deliver
```

When you build an email over several statements, keep the returned builder:

```ruby
email = lettermint.emails.compose.from("hello@acme.com").to(user.email).subject("Your invoice")
email = email.cc(user.accountant) if user.accountant
email.html(invoice_html).deliver
```

Builder methods:

| Method | Description |
| --- | --- |
| `from(address)` | Sender, for example `Acme <hello@acme.com>`. |
| `to(*addresses)`, `cc(…)`, `bcc(…)`, `reply_to(…)` | Replace the recipient list. |
| `subject(text)` | Subject line. |
| `html(html)`, `text(text)` | Bodies. |
| `headers(hash)` | Custom email headers. |
| `metadata(hash)` | Data stored with the message, not added as headers. |
| `tags([{ name:, value: }])`, `tag(name)` | Name/value tags, and the legacy single tag. |
| `route(slug)` | The route to send through. |
| `scheduled_at(time)` | Delivery time: a `Time`, ISO 8601, or English such as `tomorrow 9am`. |
| `settings({ track_opens:, track_clicks:, tls: })` | Per-email settings that override the route. |
| `sandbox_result(result)` | The result a Sandbox project simulates. |
| `attach(attachment)` | Adds an [attachment](#attachments). |
| `deliver(idempotency_key: nil, timeout: nil)` | Sends the email. The builder can be sent again. |
| `build` | Returns the email in the API's format, as a Hash with String keys. |

`nil` removes a field. `emails.compose(from: "hello@acme.com", …)` starts a builder from the fields of an email.

### Batch sending

Send up to 500 emails in one request. The array may mix hashes and builders:

```ruby
results = lettermint.emails.deliver_batch([
  { from: "hello@acme.com", to: "jane@example.com", subject: "Hi Jane", text: "Hello" },
  welcome.to("john@example.com").html("<p>Hi John</p>")
])
```

Give each email an `idempotency_key` to retry a batch safely. If an email with the same key and content was accepted in the last 24 hours, the API returns its original result and does not send it again, so a retry sends only the emails that were not accepted. Keys are 1 to 255 characters and unique within the batch. Reusing a key with different content rejects the whole batch with a `ConflictError`. For a builder, add the key to its `build`:

```ruby
results = lettermint.emails.deliver_batch([
  { from: "hello@acme.com", to: "jane@example.com", subject: "Hi Jane", text: "Hello", idempotency_key: "welcome-jane" },
  welcome.to("john@example.com").build.merge(idempotency_key: "welcome-john")
])
```

Emails are accepted in order. When one fails, the emails before it may already be accepted; the error's `details["accepted"]` lists them, each with its `index` in the batch and its `message_id`.

### Idempotency

Pass an idempotency key to make retries safe. The API processes a key once, so a retry with the same key does not send the email again. The key applies only to the call it is passed to.

```ruby
lettermint.emails.deliver(**email, idempotency_key: "order-#{order.id}-confirmation")
builder.deliver(idempotency_key: "welcome-jane")
lettermint.emails.deliver_batch(emails, idempotency_key: "newsletter-2026-10")
```

This `idempotency_key:` argument is the `Idempotency-Key` header of the request. For a key per email in a batch, see [Batch sending](#batch-sending).

The SDK never retries on its own.

### Scheduling

```ruby
result = lettermint.emails.deliver(
  from: "hello@acme.com",
  to: "jane@example.com",
  subject: "Your trial ends tomorrow",
  text: "…",
  scheduled_at: Time.now + (24 * 60 * 60)
)

puts result.scheduled_at if result.status == "scheduled"

lettermint.messages.reschedule(result.message_id, scheduled_at: "2026-10-20T09:00:00Z")
lettermint.messages.cancel(result.message_id)
```

### Sandbox

In a Sandbox project, nothing is delivered. Choose the simulated result per email:

```ruby
result = lettermint.emails.deliver(
  from: "hello@acme.com",
  to: "jane@example.com",
  subject: "Test",
  text: "Test",
  sandbox_result: "hard_bounced"
)

p result.sandbox, result.sandbox_result # true, "hard_bounced"
```

### Tags

An email can have up to 20 case-sensitive name/value tags (19 when the legacy `tag` is also set). Names match `^[A-Za-z0-9_-]{1,32}$`, may not start with `__lettermint` and must be unique. Values match `^[A-Za-z0-9_-]{1,64}$`. The SDK checks this before the request and raises a `Lettermint::ClientValidationError`.

```ruby
lettermint.emails.deliver(**email, tags: [{ name: "campaign", value: "spring" }])
```

### Attachments

Create attachments from a file, from bytes or from Base64 text:

```ruby
lettermint.emails.deliver(
  from: "billing@acme.com",
  to: "jane@example.com",
  subject: "Your invoice",
  html: '<img src="cid:logo"> Your invoice is attached.',
  attachments: [
    Lettermint::Attachment.from_path("invoice.pdf"),
    Lettermint::Attachment.from_bytes("report.csv", csv, content_type: "text/csv"),
    Lettermint::Attachment.from_base64("logo.png", logo_base64, content_id: "logo")
  ]
)
```

An attachment can also be a Hash in the API's format (`filename`, `content`, `content_type`, `content_id`). Its `content` must be Base64.

`lettermint.blocked_file_types` lists the extensions and MIME types the API rejects.

## Rails and Action Mailer

In a Rails app, the gem adds the `:lettermint` delivery method, so your mailers send through the API:

```ruby
# config/environments/production.rb
config.action_mailer.delivery_method = :lettermint
config.action_mailer.lettermint_settings = { sending_token: ENV["LETTERMINT_PROJECT_TOKEN"] }
```

`lettermint_settings` also takes the `timeout:`, `proxy:` and `base_url:` [options](#options) of the client. Mailers keep working as they are: HTML and text bodies, CC, BCC, Reply-To, custom headers, attachments and inline images. Set the Lettermint fields of an email with `lettermint:`:

```ruby
class OrderMailer < ApplicationMailer
  def shipped(order)
    mail(
      to: order.email,
      subject: "Your order has shipped",
      lettermint: {
        tags: [{ name: "type", value: "order-shipped" }],
        metadata: { order_id: order.id.to_s },
        idempotency_key: "order-#{order.id}-shipped"
      }
    )
  end
end
```

It takes `route`, `tag`, `tags`, `metadata`, `settings`, `scheduled_at`, `sandbox_result` and `idempotency_key`, with the same values as `emails.deliver`. `default lettermint: { route: "broadcast" }` sets the fields for a whole mailer; a `lettermint:` in `mail` replaces that hash. With another delivery method, such as `:smtp`, it would be sent as an ordinary header.

The [headers of the SMTP relay](https://lettermint.co/docs/guides/send-email-with-smtp#custom-headers), such as `X-LM-Tag`, `X-LM-Metadata-*` and `Idempotency-Key`, work too, so you can switch from SMTP without changing your mailers. `lettermint:` wins over a header.

After delivery, `message_id` of the sent mail is the ID of the Lettermint message, the same ID as in webhooks. An email with `X-LM-Preserve-Message-ID` keeps its own Message-ID.

```ruby
message = OrderMailer.shipped(order).deliver_now
message.message_id
```

A failed delivery raises one of the [errors](#errors) below. If a job that runs `deliver_later` may retry, set an `idempotency_key`, so that a retry does not send the email twice.

Without Rails, register the delivery method yourself:

```ruby
ActionMailer::Base.add_delivery_method :lettermint, Lettermint::DeliveryMethod
Mail.defaults { delivery_method Lettermint::DeliveryMethod, sending_token: ENV["LETTERMINT_PROJECT_TOKEN"] } # the mail gem
```

## Team API

With a team token, the client manages domains, messages, projects, routes, statistics, suppressions, the team and webhooks. IDs are positional arguments; the fields of a request and its query parameters are keyword arguments:

```ruby
lettermint = Lettermint::Client.new(team_token: ENV.fetch("LETTERMINT_TEAM_TOKEN"))

domain = lettermint.domains.create(domain: "acme.com")
lettermint.domains.verify_dns_records(domain.id)

project = lettermint.projects.create(name: "Production")
puts project.api_token # the new project's sending token, shown once

stats = lettermint.stats.retrieve(from: "2026-10-01", to: "2026-10-31")
puts stats.totals.complaint_rate # spam complaints per delivered email, 0.002 is 0.2%
html = lettermint.messages.html("message-id")
```

`messages.resend` sends the stored content of a sent message again, as a new message with its own ID. Without `recipients:` it goes to every original recipient. It takes an idempotency key like `emails.deliver`. A message can be resent while its content is retained (the API answers `410` otherwise), at most 5 times in 24 hours.

```ruby
resent = lettermint.messages.resend("message-id", recipients: ["jane@example.com"])
puts resent.message_id # the new message; it links back through resent_from_message_id
```

| Attribute | Methods |
| --- | --- |
| `domains` | `list`, `each`, `create`, `retrieve`, `delete`, `verify_dns_records`, `verify_dns_record`, `update_projects`, `start_dkim_upgrade`, `cancel_dkim_upgrade`, `activate_dkim_upgrade`, `rotate_dkim_key`, `reactivate` |
| `messages` | `list`, `each`, `retrieve`, `events`, `each_event`, `source`, `html`, `text`, `reschedule`, `cancel`, `process`, `resend` |
| `projects` | `list`, `each`, `create`, `retrieve`, `update`, `delete`, `rotate_token` |
| `projects.report_forwarding` | `retrieve`, `update`, `delete`, `verify`, `resend_code` |
| `projects.api_tokens` | `list(project_id)`, `each(project_id)`, `create(project_id, …)`, `delete(project_id, token_id)` |
| `projects.tracking_domain` | `retrieve`, `update`, `delete`, `verify` |
| `routes` | `list(project_id)`, `each(project_id)`, `create(project_id, …)`, `retrieve`, `update`, `delete`, `verify_inbound_domain` |
| `routes.inbound_rules` | `list(route_id)`, `create(route_id, …)`, `update(route_id, rule_id, …)`, `delete(route_id, rule_id)` |
| `stats` | `retrieve` |
| `suppressions` | `list`, `each`, `create`, `delete` |
| `team` | `retrieve`, `update`, `usage`, `roles`, `retrieve_role`, `create_role`, `update_role`, `delete_role`, `duplicate_role` |
| `team.members` | `list`, `each`, `retrieve`, `update_assignment`, `remove` |
| `team.invites` | `list`, `each`, `retrieve`, `create`, `update`, `revoke` |
| `team.api_tokens` | `list`, `each`, `create`, `update`, `delete` |
| `webhooks` | `list`, `each`, `create`, `retrieve`, `update`, `delete`, `test`, `regenerate_secret` |
| `webhooks.deliveries` | `list(webhook_id)`, `each(webhook_id)`, `retrieve(webhook_id, delivery_id)`, `retry(webhook_id, delivery_id)` |
| (client) | `ping`, `analytics`, `each_analytics_page`, `blocked_file_types` |

`domains.start_dkim_upgrade` moves a domain with a DKIM TXT record (`dkim_mode` `legacy_txt`) to managed DKIM. The response lists two new DKIM CNAME records to add to your DNS; the TXT record keeps signing in the meantime. When `dkim_transition.state` is `ready_to_activate`, `domains.activate_dkim_upgrade` starts a grace period in which both keys are published, and the upgrade completes at `dkim_transition.completes_after`. `domains.cancel_dkim_upgrade` cancels an upgrade before its grace period. `domains.rotate_dkim_key` replaces the key of a domain with managed DKIM early, without DNS changes; Lettermint also rotates keys on a schedule. A domain in the wrong state raises a `ValidationError` with the reason in `code`.

```ruby
domain = lettermint.domains.start_dkim_upgrade("domain-id").data
domain.dns_records&.each { |record| puts "#{record.type} #{record.fqdn} #{record.content}" }

transition = lettermint.domains.retrieve("domain-id").dkim_transition
lettermint.domains.activate_dkim_upgrade("domain-id") if transition&.state == "ready_to_activate"
```

A domain becomes inactive when it is not verified for 30 days: `deactivated_at` is set, Lettermint removes its DKIM records and the domain cannot send. DNS verification of an inactive domain raises a `ConflictError` (`DOMAIN_INACTIVE`). `domains.reactivate` restarts verification with a new 30 days. For a domain with managed DKIM it creates two new DKIM CNAME records; update them in your DNS, because the old targets no longer exist. A domain with a DKIM TXT record keeps its record, and an active domain is returned unchanged. `domains.create` takes an optional `dkim_selector_prefix:` (`acme` gives the selectors `acme1` and `acme2`), which cannot be changed later.

`team.invites.create` invites a person to the team with a role and project access, and emails the invitation. The team needs a free seat, and the Owner role cannot be assigned. `team.invites.update` replaces the email address, role and project access of a pending invite; it sends a new email only when the address changes. `team.invites.revoke` revokes it.

```ruby
invite = lettermint.team.invites.create(
  email: "jane@acme.com",
  role_id: "role-id",
  project_access: { scope: "selected", project_ids: ["project-id"] }
)
lettermint.team.invites.revoke(invite.id)
```

`projects.api_tokens.create` creates another API token for a project. The value (`data.token`) is only returned once, so store it right away. Use it to send through the API, or as the SMTP password when SMTP is enabled for the project; `smtp` then holds the SMTP settings, otherwise it is `nil`. `short_token: true` creates a shorter token for devices that limit password length. `list` and `each` return token metadata only, and `delete` stops a token from working immediately.

```ruby
created = lettermint.projects.api_tokens.create("project-id", name: "Checkout service")
puts created.data.token # shown once
lettermint.projects.api_tokens.delete("project-id", created.data.id)
```

`projects.tracking_domain.update` sets a custom domain for the open and click tracking links of a project; it needs a plan with custom tracking domains. Add a CNAME record for the domain that points to `cname_target`. Lettermint checks it in the background, or `verify` checks it now; until the domain is verified, tracking links keep using the Lettermint tracking domain. When the check fails, `verify` raises a `ValidationError` whose `body` holds the same verification result, with `temporary_error` set when the DNS lookup failed. `delete` switches back to the Lettermint tracking domain.

```ruby
tracking = lettermint.projects.tracking_domain.update("project-id", domain: "track.acme.com")
puts tracking.data.cname_target # point a CNAME record for track.acme.com here

begin
  lettermint.projects.tracking_domain.verify("project-id")
rescue Lettermint::ValidationError => e
  puts e.message, e.body.dig("data", "found_cname")
end
```

`routes.create` and `routes.update` take the inbound settings of an inbound route, at the top level or in `inbound_settings:`. `inbound_quarantine_malware` (on by default) holds messages that contain malware in quarantine; when it is off, they are processed like other messages. Either way, `messages.retrieve` returns the signatures that matched in `malware`. `inbound_unmatched_action` decides what happens to messages that no inbound rule matches: `spam_filter` (the default) lets the spam threshold decide, `quarantine` holds them in quarantine, and `reject` refuses them during the SMTP transaction.

```ruby
lettermint.routes.update("route-id", inbound_quarantine_malware: true, inbound_unmatched_action: "quarantine")

malware = lettermint.messages.retrieve("message-id").malware
puts malware.signatures if malware
```

`routes.inbound_rules` manages the inbound rules of an inbound route, at most 50. A rule applies one action to messages whose From address matches one of its senders: an email address, or a domain together with its subdomains. Rules are checked in order (`position`, from 1), and the first matching rule decides. `allow` skips the spam threshold, but only for senders that pass DMARC, or aligned DKIM or SPF. `quarantine` holds the message in quarantine. `reject` refuses it during the SMTP transaction with a 550 reply; it is not stored or billed. `create` takes 1 to 1,000 senders and puts the rule below the others unless you give a `position:`. `update` changes only the fields you pass, and `senders:` replaces the current senders. A sender that another rule with the same action already has raises a `ValidationError`.

```ruby
rule = lettermint.routes.inbound_rules.create(
  "route-id", action: "reject", senders: ["spam.example", "bulk@example.com"]
).data
lettermint.routes.inbound_rules.update("route-id", rule.id, position: 1)

lettermint.routes.inbound_rules.list("route-id").data.each do |item|
  puts "#{item.position} #{item.action} #{item.senders.map(&:value).join(", ")}"
end

lettermint.routes.inbound_rules.delete("route-id", rule.id)
```

`team.api_tokens.create` creates a team API token. The new token can only have abilities that the requesting token has. It copies the requesting token's IP allowlist, and it can't outlive the requesting token: `expires_at` defaults to, and can't be later than, its expiry. The value (`data.token`) is only returned once, so store it right away. `team.api_tokens.update` renames a token or replaces its abilities: `abilities:` is the token's complete new list. A token can only change tokens whose abilities it also has, and only to abilities it has; to add abilities, the changed token must be limited to the requesting token's IP allowlist and must not expire after it. `team.api_tokens.delete` stops a token from working immediately; a token can only delete tokens whose abilities it also has.

```ruby
created = lettermint.team.api_tokens.create(
  name: "Deploys", abilities: ["read:domains"], expires_at: "2027-01-01T00:00:00Z"
)
puts created.data.token # shown once
lettermint.team.api_tokens.update(created.data.id, abilities: ["read:domains", "read:messages"])
lettermint.team.api_tokens.delete(created.data.id)
```

`team.members.remove` removes a member from the team; the Owner cannot be removed. `team.members.list` and `team.members.each` take a `project_id` filter that returns only the members who can access that project: members with access to all projects and members selected for it.

```ruby
lettermint.team.members.each(filter: { project_id: "project-id" }) { |member| puts member.email }
```

`team.create_role` creates a custom role; it needs a plan with custom roles. The permissions must include the permissions they depend on, and role names are unique. `team.update_role` replaces a custom role's name, description and permissions, and `team.duplicate_role` copies a role under a new name (without a `description:`, the copy keeps the source role's). Built-in roles cannot be changed or deleted, and the Owner role cannot be duplicated. While a role is still assigned to members, invites or SCIM groups, `team.delete_role` needs a `replacement_role_id:` that receives those assignments:

```ruby
role = lettermint.team.create_role(
  name: "Support", description: "Handles customer questions", permissions: ["support:manage"]
)
lettermint.team.delete_role(role.id, replacement_role_id: "member-role-id")
```

`webhooks.test` sends a test delivery. Without arguments it sends a `webhook.test` event. Pass `event:` with one of the webhook's events to send a sample of that event, and `email:` to choose the address in it: the recipient of an outbound message event, the sender of an inbound event, or the suppressed address of a suppression event. A sample has the shape of the real event, `"test": true` and IDs that do not exist.

```ruby
lettermint.webhooks.test("webhook-id") # a webhook.test event
lettermint.webhooks.test("webhook-id", event: "message.delivered", email: "jane@example.com")
```

`webhooks.deliveries.retry` sends a delivery's original payload to the webhook again now. The retry counts as a delivery attempt; if it fails with a retryable error, the automatic retries continue. The API answers `409` (`ConflictError`) when the webhook is disabled, the delivery cannot be retried or a retry is already in progress.

### Query parameters and pagination

Query parameters are keyword arguments with nested hashes. The SDK sends them in the API's bracket syntax (`page[size]=30&filter[status]=verified&sort=-created_at`):

```ruby
page = lettermint.domains.list(
  page: { size: 30 },
  filter: { status: "verified" },
  sort: ["-created_at"]
)

puts page.data.length, page.next_cursor
```

Every paginated list also has an `each` method that follows `next_cursor` until the last page. It requests the next page only when you get to it, so you can stop early. Without a block it returns an `Enumerator`:

```ruby
lettermint.messages.each(filter: { status: "hard_bounced" }) do |message|
  puts message.id, message.subject
end

recent = lettermint.webhooks.deliveries.each(webhook_id).first(5)
```

### Analytics

`lettermint.analytics` runs one analytics query. `metrics:` is the only required field; by default the API returns a summary of the last 30 days:

```ruby
result = lettermint.analytics(
  metrics: ["delivered", "bounced", "delivery_rate"],
  from: "2026-10-01",
  to: "2026-10-31",
  timezone: "Europe/Amsterdam"
)

puts result.data.summary.metrics.delivery_rate # 0.9836, or nil when there is no data
puts result.meta.partial, result.meta.effective_to
```

Add `include:` to ask for a `time_series` or a `breakdown`. A breakdown needs `group_by:`, and the API returns its rows in pages of `limit` (at most 200). `each_analytics_page` follows `pagination.next_cursor` for you. It yields one whole response per request, so each page keeps its `meta` and `pagination`:

```ruby
rows = []
lettermint.each_analytics_page(
  metrics: ["delivered", "bounced"],
  include: ["breakdown"],
  group_by: ["recipient_domain"],
  sort: { metric: "bounced", direction: "desc" },
  limit: 200
) do |page|
  rows.concat(page.data.breakdown || [])
  puts "More groups exist than the API ranks." if page.pagination.truncated
end
```

A cursor expires 60 seconds after its response, so read the next page promptly. An expired cursor raises a `ValidationError` with `errors["cursor"]`; run the query again to start over.

A few things to know when you read a response:

- A metric is `nil` when the API cannot measure it for that row or bucket, and a rate is `nil` when its denominator is zero. `0` means a measured zero.
- `data.summary`, `data.time_series` and `data.breakdown` are present only when `include:` asks for them. `previous`, `change` and `meta.comparison` are present only with `compare:`.
- `smtp_response_group` can be used in `group_by:` but not as a filter dimension.
- Analytics can answer `503` or `504` when a query takes too long or the service is busy. Both raise a `ServerError`; see [Errors](#errors).

### Timeouts

Every method takes a `timeout:` in seconds that overrides the client's. An outer `Timeout.timeout` works too; the SDK lets its error through.

## Errors

Every error the SDK raises is a `Lettermint::Error`:

| Class | When | Attributes |
| --- | --- | --- |
| `APIError` | Any 4xx or 5xx response with a JSON (or empty) body | `status`, `code`, `message`, `details`, `body` |
| `AuthenticationError` | 401 | |
| `PermissionDeniedError` | 403 | |
| `NotFoundError` | 404 | |
| `ConflictError` | 409 | |
| `ValidationError` | 422 | `errors` (field errors) |
| `RateLimitError` | 429 | `retry_after` (seconds) |
| `ServerError` | 5xx | `retry_after` (seconds, when the API sent `Retry-After`) |
| `TimeoutError` | No complete response within the timeout | `timeout` |
| `ConnectionError` | The request failed (DNS, TLS, refused, reset) | |
| `UnexpectedResponseError` | An empty or non-JSON body where JSON was expected, or an error page such as a proxy's HTML 502 | `status`, `body_excerpt` |
| `RedirectError` | A 3xx response. Redirects are never followed, so tokens never go elsewhere. | `status` |
| `ConfigError` | A missing or unrecognised token, an invalid option or ID | |
| `ClientValidationError` | The SDK rejected the request before sending it, such as invalid tags | `field` |
| `WebhookVerificationError` | A webhook delivery is not genuine | `reason` |

The status classes are `APIError` subclasses. `code` and `message` come from the API's error body (`{"error": {"code", "message", "details"}}` or `{"message", "errors"}`).

```ruby
begin
  lettermint.emails.deliver(**email, idempotency_key: key)
rescue Lettermint::ValidationError => e
  puts e.message, e.errors
rescue Lettermint::RateLimitError => e
  sleep(e.retry_after || 1) # then retry with the same idempotency_key
rescue Lettermint::TimeoutError
  # The outcome is unknown; retry with the same idempotency_key.
rescue Lettermint::APIError => e
  puts e.status, e.code, e.message
end
```

Errors of `Net::HTTP` never escape: the SDK translates them, and its errors have no `cause`, because library errors can hold the request and its headers. No error contains a token.

## Webhooks

Verify each webhook delivery before you trust it. Use the webhook's signing secret (`whsec_…`), not an API token, and pass the **raw** request body: the signature covers the exact bytes, so parsing and re-serializing the JSON breaks it.

```ruby
webhook = Lettermint::Webhook.new(ENV.fetch("LETTERMINT_WEBHOOK_SECRET"))

event = webhook.verify(raw_body, headers)
puts event.event, event.data
```

`verify(raw_body, headers)` takes the headers as a Hash, a Rack environment, Rails' `request.headers` or a list of `[name, value]` pairs. It requires `X-Lettermint-Signature` and `X-Lettermint-Delivery` (header names are case-insensitive), checks the HMAC-SHA256 signature in constant time against every `v1` value, checks that the delivery timestamp equals the signed one and is within the tolerance, and returns the parsed payload. Otherwise it raises a `Lettermint::WebhookVerificationError` with a `reason`: `:signature_header_missing`, `:signature_header_malformed`, `:delivery_header_missing`, `:delivery_timestamp_mismatch`, `:timestamp_out_of_tolerance`, `:signature_mismatch`, `:body_invalid` or `:payload_invalid`.

### Rails

```ruby
class LettermintWebhooksController < ActionController::API
  WEBHOOK = Lettermint::Webhook.new(ENV.fetch("LETTERMINT_WEBHOOK_SECRET"))

  rescue_from(Lettermint::WebhookVerificationError) { head :bad_request }

  def create
    event = WEBHOOK.verify(request.raw_post, request.headers)
    # Handle event.event and event.data here.
    head :no_content
  end
end
```

In a controller that inherits from `ActionController::Base`, add `skip_forgery_protection`.

### Sinatra and Rack

```ruby
webhook = Lettermint::Webhook.new(ENV.fetch("LETTERMINT_WEBHOOK_SECRET"))

post "/webhooks/lettermint" do
  event = webhook.verify(request.body.read, request.env)
  # Handle event.event and event.data here.
  204
rescue Lettermint::WebhookVerificationError
  halt 400, "Invalid signature"
end
```

### Options and lower-level verification

The default tolerance is 300 seconds in either direction. Change it with `Lettermint::Webhook.new(secret, tolerance: 60)`. `0` accepts only the current second; it does not disable the check. A valid signature does not prevent a repeated delivery within the tolerance, so track `event.id` if you must not process an event twice.

If the headers are not at hand, call `webhook.verify_signature(raw_body, signature_header, delivery_header)`.

`event.data` is a plain Hash with String keys. The event names are listed in `Lettermint::Types::WebhookEvent`; unknown names pass through as strings.

## Types

Request and response types are generated from the Lettermint API specification and live in `Lettermint::Types`:

- **Responses** are immutable objects such as `DomainData` and `SendMailResponse`, with a reader per field. An optional field that the API left out reads as `nil`. `to_h` returns the plain Hash, `object["field"]` also reads fields that are newer than your SDK version, and pattern matching works (`case message in { status: "delivered" }`). `inspect` leaves out tokens and secrets.
- **Requests and queries** such as `SendMailRequest` and `ListDomainsQuery` are documentation modules that list the keyword arguments of a method.
- **Enums** such as `MessageStatus` are modules of string constants (`Lettermint::Types::MessageStatus::DELIVERED`) with a `VALUES` list. They are open: a value that the API adds later passes through as a string, so give `case` expressions an `else`.

The gem ships RBS signatures in `sig/` for Steep and for editors that read RBS.

## Requirements

- Ruby 3.2, 3.3, 3.4 or 4.0 (tested in CI).
- No runtime dependencies; the SDK uses `Net::HTTP`.
- Rails is optional. The delivery method is tested with Rails 7.2, 8.0 and 8.1.

## Development

```bash
bundle install
bundle exec rake # specs, RuboCop and RBS validation
```

`lib/lettermint/generated/` and `sig/lettermint/generated/` are generated by the private [SDK generator](https://github.com/lettermint/sdk-generator). Do not edit them by hand. With a checkout of the generator, `ruby scripts/generate.rb` regenerates the files and `ruby scripts/generate.rb --check` verifies them; set `LETTERMINT_SDK_GENERATOR` to the checkout (default `../sdk-generator`). Without the generator, as in CI, `--check` only verifies the generated headers.

## Credits

[Delano](https://github.com/delano) of [Onetime Secret](https://onetimesecret.com) wrote the first version of this SDK, the `lettermint` gem up to 0.2. Lettermint took over maintenance from 1.0 on.

## License

MIT
