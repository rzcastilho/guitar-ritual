# Quickstart: Sign in with Email (066)

Validation guide. Contracts: [http-routes](./contracts/http-routes.md),
[email](./contracts/email.md), [contexts](./contracts/contexts.md). Data:
[data-model](./data-model.md). Decisions: [research](./research.md).

## Prerequisites

```bash
mise install                       # Elixir 1.20 / OTP 28 / Node 24 from mise.toml
docker compose up --wait db        # PostgreSQL 18 on localhost:5432 (pg_isready healthcheck)
mix deps.get                       # no new dependency
mix ecto.migrate                   # email_sign_in_links, email_sign_in_requests, users_google_email_lower_index
npm --prefix e2e ci                # Playwright 1.65.2
```

No mail credential and no real mailbox: dev and e2e capture messages in
`Fretmonk.Reminders.FakeMailbox` (`GET /__test__/reminders/mailbox`), ExUnit uses
`Swoosh.Adapters.Test`. Google stays the simulated provider in dev/test/e2e.

Inspect the database with `docker compose exec db psql -U postgres -d fretmonk_dev`.

## Manual walk (dev server)

1. `iex -S mix phx.server`, open `http://localhost:4000/plan` signed out. Expected: `/sign-in` with
   the restricted notice, the unchanged Google card, an "or" divider, the email field and
   "Send me a link".
2. Type `  New.Person@Example.com ` and send. Expected: "Check your email" state with no address on
   it; "Send again" disabled with a seconds countdown; one message in
   `/__test__/reminders/mailbox` (subject "Your Fretmonk sign-in link", one "Sign in" button, the
   15-minute sentence, the ignore sentence, terms and privacy links only).
3. `select email, token_hash is not null, return_to from email_sign_in_links;` Expected: address
   `new.person@example.com`, a hash, `/plan`; `select kind, key_hash from email_sign_in_requests;`
   shows two opaque hashes, no address or IP.
4. Open the message link in the same browser. Expected: `/account/name`; only "Sign out" beside the
   form; `/progress` redirects back to the name step; `/` and `/gallery` render as for a visitor.
5. Save `a@b.co` → error (shaped like an email); save 61 characters → error; save `Rita` → lands on
   `/plan`; the account menu shows a neutral placeholder, "Rita", the address and "Email".
6. Open the same link again. Expected: "This link has expired or was already used" with
   "Send me another link" → `/sign-in?link=expired` with the email field focused.
7. Sign out; request a link; open it in a private window. Expected: "Sign in on this device?"
   confirmation, no address or name; reload twice, then press the button → signed in there; the
   first window stays signed out.
8. With a simulated Google account whose email is `g@example.com`, request and open a link for
   `G@example.com`. Expected: "This address signs in with Google" with "Continue with Google"
   (popup flow), nobody signed in, no new `users` row.

## Automated checks

| Check | Command | Expected |
|---|---|---|
| Address normalization and format | `mix test test/fretmonk/accounts/email_address_test.exs` | trim/lower case, 254-byte limit, malformed refused |
| Request, limits, replacement, consume, resolution | `mix test test/fretmonk/accounts/email_sign_in_test.exs` | 5/address/hour, 20/place/hour, 60 s, only accepted requests counted, longest wait + rounding, newest link only, concurrent consume → one winner, concurrent first sign-in → one account, email account wins over Google, Google match → no account |
| Delivery worker | `mix test test/fretmonk/accounts/workers/deliver_sign_in_link_test.exs` | sent within one job, retry with fresh token, cancelled when expired or rejected, no token/address in job args |
| Prune and deletion | `mix test test/fretmonk/accounts/workers/prune_sign_in_records_test.exs test/fretmonk/accounts_test.exs` | rows past the window removed; deleting an account erases its link and address rows |
| Display name rules and gate | `mix test test/fretmonk_web/live/display_name_live_test.exs test/fretmonk_web/user_auth_test.exs` | 1–60, no email shape; pending → name step on gated routes, visitor on public ones, 403 on JSON |
| Routes and pages | `mix test test/fretmonk_web/controllers/email_sign_in_controller_test.exs test/fretmonk_web/controllers/email_link_controller_test.exs` | neutral answer identical for known/unknown address; refusal identical; confirm page consumes nothing; expired page for every dead token; no address/token in logs (`ExUnit.CaptureLog`) |
| Google unchanged | `mix test test/fretmonk_web/controllers/auth_controller_test.exs test/fretmonk/accounts_test.exs` | all existing Google cases pass |
| Export includes method and address | `mix test test/fretmonk/data_export_test.exs` | `sign_in_provider = "email"`, `email` present |
| Registry has the new routes | `mix test test/fretmonk_web/screen_registry_test.exs` | `/sign-in/email/sent`, `/auth/email/open`, `/account/name` have rows |
| Browser: return with a link (US1) | `npm --prefix e2e run test:only -- sign-in-email-return` | lands on the restricted destination, signed in |
| Browser: new account + name step (US2) | `npm --prefix e2e run test:only -- sign-in-email-new-account` | name step gate, validation, destination |
| Browser: dead links (US3) | `npm --prefix e2e run test:only -- sign-in-email-expired` | reused, aged (`/__test__/sign-in/links/age`), replaced and invented links → one page |
| Browser: Google-held address (US4) | `npm --prefix e2e run test:only -- sign-in-email-google-account` | page + Continue with Google; no account |
| Browser: other device (US5) | `npm --prefix e2e run test:only -- sign-in-email-other-device` | second context needs the button; load alone leaves link usable |
| Browser: neutral answer and limits (US6, US7) | `npm --prefix e2e run test:only -- sign-in-email-limits` | identical screens; 6th address / 21st place refused with wait text; 60 s countdown |
| Browser: parity (US8) | `npm --prefix e2e run test:only -- sign-in-email-account-parity` | menu shows "Email" + address, export, deletion, then a new account at the name step |
| Browser: layout and a11y of new screens | `npm --prefix e2e run test:only -- sign-in-email-layout` | 320–1920 no horizontal overflow, 44-pt targets, labels, both themes and languages |
| Browser: existing sign-in specs | `npm --prefix e2e run test:only -- sign-in google-sign-in restricted session-expiry account-menu account-delete data-export` | unchanged results |
| Browser: conformance audit of new routes | `npm --prefix e2e run test:only -- gallery-conformance-audit design-conformance-layout` | new registry routes audited in both themes at 1440 and 320 |
| Groups still valid | `npm --prefix e2e run check:groups -- --union` | new `sign-in-email-*` specs run in `account` only; group under 400 tests |
| Final gate | `scripts/check.sh fast` | passes |

The full browser suite is not run in a session; CI runs it when the `e2e` label is added to the pull
request.
