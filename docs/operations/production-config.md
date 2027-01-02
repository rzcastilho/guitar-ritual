# Production configuration

The image is configured only through environment variables, read at start by
`config/runtime.exs` (research R-15). No secret is committed; `.env*` files are
git-ignored.

| Variable | Required | Default | Meaning |
|---|---|---|---|
| `DATABASE_URL` | yes | – | PostgreSQL connection URL, `ecto://USER:PASS@HOST/DATABASE` |
| `SECRET_KEY_BASE` | yes | – | Signs and encrypts cookies; at least 64 bytes (`mix phx.gen.secret`) |
| `PHX_HOST` | yes | – | Public host name; used for generated URLs, allowed WebSocket origin and the HTTPS redirect target |
| `PORT` | no | `4000` | Port of the plain HTTP listener (it only redirects to HTTPS) |
| `POOL_SIZE` | no | `10` | Database connection pool size |
| `DATABASE_SSL` | no | `true` | Encrypt the database connection (`true`/`false`) |
| `TRUST_FORWARDED_PROTO` | no | `false` | Honour `X-Forwarded-Proto` from a proxy that terminates TLS. Leave `false` when the app is reachable directly: the header is spoofable and would bypass the redirect |
| `TLS_CERT_PATH` | no | – | Certificate file for in-app TLS (needs `TLS_KEY_PATH`) |
| `TLS_KEY_PATH` | no | – | Private key file for in-app TLS |
| `HTTPS_PORT` | no | `443` | Port of the in-app HTTPS listener, used only when the two TLS paths are set |
| `GOOGLE_CLIENT_ID` | no | – | OAuth client ID of the Google sign-in client |
| `GOOGLE_CLIENT_SECRET` | no | – | OAuth client secret of the same client; never commit it |
| `PHX_SERVER` | no | set by `bin/server` | Starts the HTTP server inside the release |
| `ECTO_IPV6` | no | `false` | Connect to the database over IPv6 |
| `CANONICAL_HOST_REDIRECT` | no | `false` | Redirect requests for any other host to `PHX_HOST` (301 for GET/HEAD, 307 otherwise); `/health` is exempt. Use it when several domains point at the app |
| `CLIENT_IP_HEADER` | no | unset | Name of the one request header that carries the client address, for the plan-page rate limit (below). Set it only behind a proxy that always overwrites that header (Fly.io: `fly-client-ip`, set in `fly.toml`). Unset, the peer address is used |

## Fly.io

On Fly.io, `PHX_HOST`, `PORT`, `TRUST_FORWARDED_PROTO=true`, `DATABASE_SSL=false`,
`ECTO_IPV6=true` and `POOL_SIZE` are set in `fly.toml`. `DATABASE_URL`, `SECRET_KEY_BASE` and
`GOOGLE_*` are Fly secrets. See [`fly-deploy.md`](./fly-deploy.md).

## Plan-page rate limit

The four plan addresses a visitor may read (`/gallery/plans/:key`, its exercise address, and the
two `/gallery/publications/...` ones) are limited per client address: 60 openings in a sliding
60 seconds, then `429` with `retry-after` until the window has room again. The gallery list,
sign-in, copy and report actions and media are never counted. The counts live in memory only,
for the window, and are never persisted or logged; a restart empties them.

- The numbers are in one place: `config :fretmonk, FretmonkWeb.PublicPlanLimiter, limit: 60,
  window_s: 60` in `config/config.exs`.
- The client address is the peer address unless `CLIENT_IP_HEADER` names a header (Fly.io:
  `fly-client-ip`); an absent or malformed value falls back to the peer address.
  `X-Forwarded-For` is never read. Behind a proxy that does not set a trusted header, leave
  `CLIENT_IP_HEADER` unset or every visitor shares the proxy's address.

## Encrypted transport

Every address is served only over HTTPS: a plain-HTTP `GET`/`HEAD` gets `301` to
the same path and query on `https://<PHX_HOST>`, other methods get `307`, and
HTTPS responses carry `strict-transport-security: max-age=31536000`.

Choose one setup:

- **TLS terminated by a proxy** in front of the app: set `TRUST_FORWARDED_PROTO=true`
  and make sure the proxy always sets `X-Forwarded-Proto`.
- **TLS inside the app**: set `TLS_CERT_PATH`, `TLS_KEY_PATH` (and `HTTPS_PORT`).
  The `PORT` listener stays up only to redirect.

## Google sign-in

Sign-in uses a Google OAuth web client created by hand in Google Cloud Console.
Register this authorized redirect URI on it (exact match, HTTPS only):

```text
https://<PHX_HOST>/auth/google/callback
```

The two variables are optional so the app still boots without them: if either is
missing, the boot logs one `event=google_credentials_missing` error, `/health`,
`/terms` and `/privacy` keep working, and pressing the Google button shows the
"sign-in failed" notice (counted as a provider error). The simulated Google
screen (`/__simulated_google/*`) is not compiled into the production image and
answers `404` there; `scripts/release/build_image.sh` asserts it.

## Video clips (YouTube)

Exercises can carry YouTube clips. Nothing about them needs configuration, but the network
must allow:

- **Outbound HTTPS from the app to `www.youtube.com`** (port 443): a display-only availability
  and title lookup (`/oembed`) when a clip is added and when an exercise with clips is opened.
  It times out after 3 s and a failure only shows the clip as "unknown"; adding and saving
  never wait for it or fail because of it. Nothing from the lookup is stored.
- **Browsers loading thumbnails from `i.ytimg.com`** over HTTPS. No Content-Security-Policy
  `img-src` restriction is set today; add `https://i.ytimg.com` if one is introduced. A missing
  thumbnail only leaves the placeholder.

Clip names, links, video ids and titles are never logged.

## Practice reminder emails (Postmark)

Reminder emails (spec 063) are sent through Postmark. Four variables, all read in `config/runtime.exs`:

| Variable | Needed | Meaning |
|---|---|---|
| `POSTMARK_SERVER_TOKEN` | to send | Server API token of the Postmark server. Without it the app boots, logs the warning "POSTMARK_SERVER_TOKEN is not set: reminder emails will not be sent", and every send fails as a temporary error, so each reminder is dropped after 2 hours. Production never falls back to the in-memory mailbox. The same token and mailer also send the sign-in links of Sign in with email (spec 066): without a token a sign-in link is not delivered, the person sees the same "Check your email" page, and the delivery job retries. |
| `REMINDER_FROM_EMAIL` | with the token | Sender address, on a domain verified in Postmark. The boot fails when the token is set and this is missing. Without a token it defaults to `reminders@<PHX_HOST>` (unused). |
| `POSTMARK_MESSAGE_STREAM` | no | Postmark message stream id; default `reminders`. Use a broadcast stream, not the transactional one, so unsubscribe handling applies. |
| `SIGN_IN_FROM_EMAIL` | no | Sender address of the sign-in link, on a domain verified in Postmark. Defaults to `REMINDER_FROM_EMAIL` and, without it, to `no-reply@<PHX_HOST>`. |
| `SIGN_IN_MESSAGE_STREAM` | no | Postmark message stream id of the sign-in link; default `outbound` (the transactional stream). Never use the `reminders` broadcast stream: a sign-in link carries no unsubscribe link and must not be suppressed by one. |
| `POSTMARK_WEBHOOK_SECRET` | for bounce handling | Password of the HTTP basic auth on `POST /webhooks/email/postmark` (any user name). Without it the route answers `404`, and bounces and delivery reports are not read. |

Postmark setup, by hand:

- **Domain DNS records** for the `REMINDER_FROM_EMAIL` domain, as Postmark lists them for the server: DKIM (a `TXT` record at the selector Postmark gives), the Return-Path `CNAME` (usually `pm-bounces`, so bounces align with the domain), and an SPF `TXT` record that includes Postmark (`include:spf.mtasv.net`); merge it into the existing SPF record when the domain has one. Add a DMARC `TXT` at `_dmarc` (start with `p=none`) so receivers can check alignment. Postmark shows each record as verified when the DNS has propagated.
- **Webhook**: in the message stream's settings add `https://<webhook user>:<POSTMARK_WEBHOOK_SECRET>@<PHX_HOST>/webhooks/email/postmark` for the Bounce and Delivery events (hard bounces and spam complaints stop sending to the address; a delivery resets the count).
- **Tracking**: the app sets `TrackOpens: false` and `TrackLinks: "None"` on every message; leave the stream's own tracking options off too.

Only the account's own address (the one from Google sign-in) is ever a recipient. The email names no exercise, note or tempo. Real sending, real bounce reports, one-click unsubscribe and the email's look in real mail programs are checked by a person before the pull request is merged (`specs/063-practice-reminders/tasks.md`, "Pre-merge manual verification").

## Pro payments (Stripe)

Pro purchases (spec 070) go through Stripe. Five variables, all read in `config/runtime.exs`; none is needed to boot. Without `STRIPE_SECRET_KEY` the company counts as not configured and a purchase is refused before anything is created. Sales also stay closed until the team opens them (the `sales_state` row), all four prices are set and in-product cancelling exists (`:cancel_in_product`).

| Variable | Needed | Meaning |
|---|---|---|
| `STRIPE_SECRET_KEY` | to sell | Secret API key of the Stripe account (a restricted key that can create Checkout Sessions, PaymentIntents and read subscriptions is enough). |
| `STRIPE_WEBHOOK_SECRET` | to confirm | Signing secret (`whsec_...`) of the webhook endpoint below. Without it every call to the webhook fails verification and is dropped, so no payment is ever applied. |
| `STRIPE_API_BASE` | no | Base URL of the Stripe API; default `https://api.stripe.com`. Only for a stand-in server in a rehearsal. |
| `SELLER_NAME` | to sell | Name of the seller printed on every receipt (spec 071). Unset, sales cannot open. |
| `SELLER_IDENTIFICATION` | no | Tax identification of the seller (for Brazil, the CNPJ or CPF), printed under the name on receipts. |

Stripe setup, by hand:

- **Webhook endpoint**: `https://<PHX_HOST>/webhooks/payments/stripe`, with these events: `checkout.session.completed`, `checkout.session.expired`, `invoice.paid`, `payment_intent.succeeded`, `payment_intent.payment_failed`, `payment_intent.canceled`, `customer.subscription.deleted`, `charge.refunded` and `charge.dispute.created` (`specs/070-subscribe-to-pro/contracts/webhook.md` section 2). Copy the endpoint's signing secret into `STRIPE_WEBHOOK_SECRET`.
- **Pix**: enable it in the Stripe account's payment methods (Brazil). The product shows the Pix code and QR image itself; it never uses Stripe's hosted Pix page.
- **Webhook events added by spec 071**: add `invoice.payment_failed` (a renewal failed: opens the 7-day grace), `customer.subscription.updated` (a cancellation or plan switch was applied at the company) and, in `setup` mode, `checkout.session.completed` and `checkout.session.expired` (the card change finished or was abandoned; the first two are already on the endpoint for purchases, the product tells the two uses apart by the session mode). Without them a failed renewal or a card change is never seen by the product.
- **Retry schedule for failed renewals** (Billing settings, subscriptions and emails, "Manage failed payments"): turn Smart Retries off and use a custom schedule of at least three retries, the last one within the final 24 hours of the 7 days after the due date (for example days 1, 3, 5 and 7 after the due date), then choose "leave the subscription past due". The product, not Stripe, ends the grace: its per-minute job `ExpireRenewalGraces` moves the account to Free at exactly the 7th day and cancels the subscription at the company, so a retry after that day can never charge the card again. The 7 days and the minimum of three retries are held in `config/config.exs` (`Fretmonk.Entitlements`: `renewal_grace_days`, `minimum_renewal_retries`); changing the Stripe schedule without them leaves the customer's notice out of step with the charges.
- **Seller on receipts**: set `SELLER_NAME` (and `SELLER_IDENTIFICATION`) before opening sales. Receipts are read from the product's own payment rows, so they need no Stripe setting. The wait for Stripe on a screen action (`provider_wait_ms`, 5 seconds) is in the same config block; past it the action answers "not done" and nothing is written.

Card and bank data never reach the product or its logs, and webhook bodies are not stored. The real test purchase is checked by a person before sales open (`specs/070-subscribe-to-pro/tasks.md`, "Pre-merge manual verification").

## Opening Pro to the public and the 14-day trial (spec 072)

Sales stay closed until the team runs one deliberate action, outside the product: no screen, route or
request can run it. Running it makes sales open, gives every account without a paid history a 14-day Pro
trial, and queues the one-time announcement email (research R-01, R-03).

### Order before opening

Do these first, in this order:

1. **Prices**: all four prices set (USD and BRL, monthly and yearly) in `config/config.exs`.
2. **Seller name**: `SELLER_NAME` (and `SELLER_IDENTIFICATION`) set, see "Pro payments (Stripe)".
3. **Terms and privacy** published, in both languages.
4. **A test purchase of each period and payment method** (monthly and yearly, card and Pix) done and working.
5. **Open** with the action below.

### Commands

In production, where Mix is absent, from the release:

```sh
bin/fretmonk eval 'Fretmonk.Release.open_sales(by: "Name", terms_published: true, test_purchase_passed: true)'
bin/fretmonk eval 'Fretmonk.Release.close_sales(by: "Name")'
bin/fretmonk eval 'Fretmonk.Release.sales_status()'
```

In dev: `mix sales.open --by "Name" --terms-published --test-purchase-passed`, `mix sales.close --by "Name"`
and `mix sales.status`.

- `by` is the name of the person running it. The two statements (`terms_published`,
  `test_purchase_passed`) are theirs: they are stored with the name and the instant in `sales_openings`,
  a table the product never writes.
- **Refusal**: the action checks everything and writes nothing if any item is missing. It lists every
  missing one, in this order: `prices` (an unset price), `seller_name` (`SELLER_NAME` unset),
  `cancel_in_product` (in-product cancelling not enabled), `terms_statement` (`terms_published: true` and a
  non-blank `by` are both required) and `test_purchase_statement` (`test_purchase_passed: true`). The
  exit status of the Mix task is 1; fix the items and run it again.
- **Running it again is safe**: a second run on open sales reports "already open since ..." and only
  completes what a first, interrupted run left undone (missing trials, announcement emails not yet
  queued); it never grants a second trial or sends a second email.
- **Closing** (`close_sales/1`) pauses every running trial with its days left, and puts every account on
  Pro while sales are closed. Subscriptions are untouched. Opening again resumes each paused trial with
  the same days left and does not repeat the announcement.
- `sales_status/0` prints open or closed, the first opening instant, the trials per state and the
  announcement and ending emails per state (`pending`, `sent`, `failed`). The email counts are final
  only after the email jobs have run.

### Trial values

The defaults are in `config/config.exs` (`config :fretmonk, Fretmonk.Entitlements`). To change one in
production, set its variable and restart; no release is needed. Unset keeps the default; a value that is
not a positive integer stops the start.

| Variable | Default | Meaning |
|---|---|---|
| `TRIAL_DAYS` | `14` | Length of a trial, in days |
| `TRIAL_NOTICE_HOURS` | `72` | How long before the end the "trial ends soon" notice and email go out |
| `SESSION_BOUND_MS` | `14400000` (4 hours) | The longest an open session can keep a stale tier after the tier changed |
| `TRIAL_CONVERSION_WINDOW_DAYS` | `7` | A payment this many days after a trial ended still counts as its conversion in the team figures |
| `EMAIL_RETRY_WINDOW_HOURS` | `24` | How long a failed announcement or ending email is retried before it stays `failed` |

Changing `TRIAL_DAYS` affects only trials granted after the restart; running trials keep their end.

## Running the image

```text
docker run -e DATABASE_URL=… -e SECRET_KEY_BASE=… -e PHX_HOST=… -p 4000:4000 fretmonk:<tag>
docker run -e DATABASE_URL=… -e SECRET_KEY_BASE=… -e PHX_HOST=… fretmonk:<tag> /app/bin/migrate
```

## Fretmonk rename (feature 020): actions outside the repository

The application was renamed from Guitar Ritual to Fretmonk. These steps happen outside the
repository and need an operator:

- **Google Cloud OAuth consent screen**: set the application name to "Fretmonk" (a logo is
  optional, the reduced hood).
- **Authorized JavaScript origins and redirect URI**: unchanged unless the host changes. The
  redirect URI stays `https://<PHX_HOST>/auth/google/callback`.
- **Team token variable**: wherever `GUITAR_RITUAL_TEAM_TOKEN` is set (operator shells, CI
  secrets), set `FRETMONK_TEAM_TOKEN` to the same `grt_…` value. The old variable is no longer
  read and there is no fallback.
- **Container image**: build and push `fretmonk:<tag>`, and update deploy targets and service
  names that reference `guitar-ritual`.
- **`DATABASE_URL`**: unchanged. The app keeps its production database.
- **Developers keeping local data** (stop the dev server first):
  `docker compose exec db psql -U postgres -c "ALTER DATABASE guitar_ritual_dev RENAME TO fretmonk_dev"`
- **Expected after deploy**: every user is signed out once, and pending Oban jobs named after
  old workers fail once and are pruned.
