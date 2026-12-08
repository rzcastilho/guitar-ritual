# Quickstart: validating Google Sign-In (002-google-sign-in)

Runnable checks proving the feature end to end against the **simulated Google**. No Google credentials or account are needed (FR-020). Contracts: [http-routes](./contracts/http-routes.md), [ui-screens](./contracts/ui-screens.md), [observability](./contracts/observability.md), [identity-provider](./contracts/identity-provider.md). Data: [data-model.md](./data-model.md).

## Prerequisites

- Toolchain from `mise.toml` (`mise install` already done in the agent image); Docker available.
- `docker compose up -d --wait db` (PostgreSQL 18 on `localhost:5432`, healthy).
- `mix setup` (deps, DB, migrations incl. `create_users` and `create_user_sessions`, assets); `npm --prefix assets ci`; `npm --prefix e2e ci`.

## 1. Full automated gate

```bash
scripts/check.sh
```

Expected: exit 0. It runs format, `compile --warnings-as-errors`, gettext up-to-date, ExUnit, `tsc --noEmit`, Vitest and Playwright (Playwright now starts an `MIX_ENV=e2e` release via `scripts/e2e/start_prod.sh`, R-13). Before handing over, also run `mix precommit` (AGENTS.md).

## 2. Focused server checks (ExUnit)

```bash
mix test test/guitar_ritual/accounts_test.exs            # upsert, refresh, concurrency → one account, normalisation (R-05/R-06)
mix test test/guitar_ritual/accounts/session_test.exs    # 14 d + 1 min expired, 13 d valid + renewed, ≤ 1 write/hour (R-07)
mix test test/guitar_ritual/accounts/sign_in_monitor_test.exs  # 11 → one alert, 10 → none, cancels never count, re-arm (SC-008)
mix test test/guitar_ritual/accounts/google_test.exs     # Req.Test stubs: token OK, 4xx/5xx/timeout, bad iss/aud/exp/nonce, not configured
mix test test/guitar_ritual_web/return_to_test.exs       # open-redirect table (//, /\, https:, javascript:, encoded, /sign-out, /auth/*)
mix test test/guitar_ritual_web/controllers/auth_controller_test.exs   # every outcome row of data-model § 3, no DB writes on failure, logs contain no PII
mix test test/guitar_ritual_web/live/user_auth_test.exs  # gate, return_to, reconnect/event re-validation, no-store headers
mix test test/guitar_ritual_web/live/account_menu_test.exs     # menu contents, email only in #account-email, sign-out revokes only this session
mix test test/guitar_ritual/production_build_test.exs    # prod config has no simulator/test routes (FR-019)
```

## 3. Client checks (Vitest)

```bash
npm --prefix assets test -- sign_in session_owner
```

Expected: every transition of the state machine in [ui-screens § 3](./contracts/ui-screens.md) passes, including blocked (`window.open` → `null`), second press focuses the open popup, origin/shape filtering of messages, `isSafeInternalPath` table.

## 4. Browser scenarios (Playwright, `e2e/tests/google-sign-in.spec.ts` and friends)

```bash
npm --prefix e2e test -- google-sign-in restricted account-menu sign-in-failures session-expiry
```

| Scenario | Expected outcome |
|---|---|
| US1-1/2: open `/`, press `#google-sign-in`, Continue in popup | popup closes, opener lands on `/plan` without reload; menu shows persona name/photo |
| US1-3/4: sign in again with changed name/photo/email | same account (DB count 1), menu shows new values |
| US2-1/2/3: open `/practice` signed out | `/` with `#notice-restricted`; after sign-in → `/practice` |
| US2-4/5: sign in from `/` directly; open `/` signed in | `/plan`; `/` redirects to `/plan` |
| US3-1…4: open/close menu (trigger, outside, Esc); Sign out | panel contents match contract; `/` without restricted notice; second tab redirected on next interaction |
| US3-5: two browser contexts signed in, sign out in one | other context still reaches `/plan` |
| US3-6: back button after sign-out | sign-in screen, no internal content |
| US4-1: close popup / Decline | `#notice-canceled`, label = retry, users count unchanged |
| US4-2: Fail | `#notice-failed`, label = retry |
| US4-3: `window.open` overridden to return `null` (init script) | `#notice-blocked` |
| US4-4: retry after any failure | notice gone, lands on `/plan` |
| Edge: tampered state / reused code | `#notice-failed`, no session |
| Edge: omit picture / insecure picture / omit name / omit email | placeholder / placeholder / `#account-name` shows the `account.default_name` catalog entry / `#notice-failed` and no account |
| Edge: second tab on `/`, sign in in first tab, focus second | second tab shows `/plan` |
| US5-1/2: `POST /__test__/session/age minutes=20161`, click a menu link | `/` with restricted notice; after sign-in back on same screen |
| US5-4: IndexedDB + localStorage markers, expire, sign in again | markers intact, same `data-user-id`, same screen |
| A11y: axe on `/` (each notice visible) and on `/plan` with menu open | no violations; notices in `role=status` region; focus stays on button |

## 5. Manual smoke (dev server)

```bash
mix phx.server   # http://localhost:4000
```

1. Open `http://localhost:4000/plan` → sign-in screen with the restricted notice.
2. Press "Entrar com o Google" → simulator popup → **Continue** → popup closes, Plan opens.
3. Open the account menu → name, email, "Google", "Sair"; Esc closes it. Sign out → sign-in screen, no notice.
4. Repeat with **Decline** and **Fail** → canceled / failed notices and retry label.

## 6. Production-build checks

```bash
scripts/release/build_image.sh   # now also asserts GET /__simulated_google/authorize → 404 on the prod image
```

Start the prod image without `GOOGLE_CLIENT_ID`/`GOOGLE_CLIENT_SECRET`: `/health` → `up`, `/terms` → 200, exactly one `event=google_credentials_missing` error line at boot, and pressing the button yields `#notice-failed`.
