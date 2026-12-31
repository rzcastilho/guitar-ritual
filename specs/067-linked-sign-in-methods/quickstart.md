# Quickstart: Linked Sign-in Methods (067)

Validation guide. Contracts: [http-routes](./contracts/http-routes.md),
[email](./contracts/email.md), [contexts](./contracts/contexts.md). Data:
[data-model](./data-model.md). Decisions: [research](./research.md).

## Prerequisites

```bash
mise install                       # Elixir 1.20 / OTP 28 / Node 24 from mise.toml
docker compose up --wait db        # PostgreSQL 18 on localhost:5432 (pg_isready healthcheck)
mix deps.get                       # no new dependency
mix ecto.migrate                   # user_sign_in_methods (+ backfill), sign_in_method_proofs,
                                   # sign_in_method_notices, email_sign_in_links.purpose/user_id
npm --prefix e2e ci                # Playwright 1.65.2
```

No real mailbox and no real Google account (FR-040): messages are captured by
`Fretmonk.Reminders.FakeMailbox` (`GET /__test__/reminders/mailbox`) in dev/e2e and by
`Swoosh.Adapters.Test` in ExUnit; Google is the simulated provider compiled only into dev/test/e2e
(`/__simulated_google/authorize`). A production build cannot select it (`Application.compile_env`).

Inspect data with `docker compose exec db psql -U postgres -d fretmonk_dev`.

## Migration check

1. Before migrating, note `select count(*) from users;` (N).
2. `mix ecto.migrate`. Expected: `select count(*), count(distinct user_id) from user_sign_in_methods;`
   returns N, N; every row's `kind` equals its user's `provider` and `inserted_at` equals the user's
   `inserted_at` (FR-005); `users.provider_uid` no longer exists.
3. `mix ecto.rollback` then `mix ecto.migrate` again. Expected: same counts; existing Google and email
   sign-ins still open the same accounts.

## Manual walk (dev server)

1. `iex -S mix phx.server`; sign in with the simulated Google identity `sub=g1`, email
   `g@example.com`. Open the account menu. Expected: method line "Google", a "Sign-in methods" link.
2. Open it. Expected: `/account/sign-in-methods`, Google row with `g@example.com` and today's date,
   "Remove" unavailable with the last-method sentence; Email row "Not connected" with "Add".
3. Add `E@Example.com`. Expected: neutral answer; one "Add this address" message in the mailbox, none
   about a change yet. Open its link in the same browser. Expected: back on the screen, Email row
   with `e@example.com`, status announced; one notice to `g@example.com` (time ends with "UTC"),
   none to `e@example.com`.
4. Sign out; sign in by email with `e@example.com`. Expected: same account, same content; menu shows
   "Google · Email".
5. Open a second browser signed in to the same account. In the first, remove Google and confirm.
   Expected: the second browser is sent to sign-in on its next action; the first stays signed in;
   photo back to the placeholder; notices to `g@example.com` and `e@example.com`; signing in with
   `sub=g1` now creates a new, empty account.
6. Sign out; with a Google account whose email is `a@example.com` and no email method, request an
   email sign-in link for `a@example.com` and open it. Expected: the Google-account page with
   "Continue with Google" and "Connect this address to that account". Press Connect and complete the
   simulated sign-in as that account. Expected: signed in, landing on the Plan, Email method listed,
   no notice sent.

## Automated checks

| Check | Command | Expected |
|---|---|---|
| Migration backfill and rollback | `mix test test/fretmonk/accounts/sign_in_methods_migration_test.exs test/fretmonk/migrations_test.exs` | one method per user, kinds and dates as `users`; `down` restores `provider_uid` |
| Methods context | `mix test test/fretmonk/accounts/sign_in_methods_test.exs` | add/remove/connect rules of data-model § 10; last method refused; concurrent removals leave ≥ 1 (two tasks, `Ecto.Adapters.SQL.Sandbox` shared mode); concurrent adds of one address/identity → one holder; own Google email accepted; recipients table of contracts/email.md § 4; nothing about the other account changes on refusal |
| Google sign-in via methods | `mix test test/fretmonk/accounts_test.exs` | existing cases pass; email-created account keeps its name; freed `sub` creates a new account |
| Email link purposes | `mix test test/fretmonk/accounts/email_sign_in_test.exs` | shared limits across purposes; newer link of either purpose replaces; `consume/2` refuses add links; `consume_addition/2` wrong account consumes nothing |
| Notice worker | `mix test test/fretmonk/accounts/workers/deliver_method_notice_test.exs` | sent once, retried on failure without duplicate, dropped after 15 min, args hold only `notice_id`, no address in logs |
| Prune and deletion | `mix test test/fretmonk/accounts/workers/prune_sign_in_records_test.exs test/fretmonk/accounts_test.exs` | expired proofs/notices pruned; deletion erases methods, links, proofs, notices; freed methods re-usable |
| Auth controller intents | `mix test test/fretmonk_web/controllers/auth_controller_test.exs` | add/connect/fallback outcomes of http-routes § 2; existing cases unchanged |
| Email link controller | `mix test test/fretmonk_web/controllers/email_link_controller_test.exs` | add link states; wrong-account page shows no address; Google-account page writes the connect proof |
| Screen LiveView | `mix test test/fretmonk_web/live/sign_in_methods_live_test.exs` | rows, last-method rule, neutral answer identical for held/unheld addresses, stale remove, flash mapping, visitor redirect, name gate |
| Export | `mix test test/fretmonk/data_export_test.exs` | `sign_in_methods` lists both methods with dates |
| Registry | `mix test test/fretmonk_web/screen_registry_test.exs` | `/account/sign-in-methods` has a row |
| Browser: add email (US1) | `npm --prefix e2e run test:only -- sign-in-methods-add-email` | add, same account by email, neutral answer |
| Browser: add Google (US2) | `npm --prefix e2e run test:only -- sign-in-methods-add-google` | add, cancel, signed-out return |
| Browser: remove (US3) | `npm --prefix e2e run test:only -- sign-in-methods-remove` | confirm/cancel focus, last method, other session revoked, removed method opens a new account |
| Browser: refusals (US4) | `npm --prefix e2e run test:only -- sign-in-methods-refused` | Google and email held by B refused; A and B unchanged; nothing about B shown |
| Browser: connect at sign-in (US5) | `npm --prefix e2e run test:only -- sign-in-methods-connect` | connect, other Google account, has email, aged proof (`/__test__/sign-in-methods/age-proofs`) |
| Browser: notices (US6) | `npm --prefix e2e run test:only -- sign-in-methods-notices` | recipients, contents, "UTC", sending failure does not block |
| Browser: screen + deletion (US7, US8) | `npm --prefix e2e run test:only -- sign-in-methods-screen` | rows for three account shapes, menu entry by keyboard, deletion frees both methods, export |
| Browser: layout and a11y | `npm --prefix e2e run test:only -- sign-in-methods-layout` | 320–1920 no horizontal overflow, 44-pt targets, labels, dialog keyboard, both themes and languages |
| Browser: affected existing specs | `npm --prefix e2e run test:only -- sign-in-email google-sign-in restricted session-expiry account-menu account-delete data-export` | unchanged results (FR-044, SC-010) |
| Browser: conformance audit | `npm --prefix e2e run test:only -- gallery-conformance-audit design-conformance-layout` | `/account/sign-in-methods` audited in both themes at 1440 and 320 |
| Groups still valid | `npm --prefix e2e run check:groups -- --union` | new specs in `account` only; group ≤ 400 tests (else split, research R-16) |
| Final gate | `scripts/check.sh fast` | passes |

The full browser suite is not run in a session; CI runs it when the `e2e` label is added to the pull
request.
