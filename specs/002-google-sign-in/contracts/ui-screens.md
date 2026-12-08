# Contract: UI screens and client messages (002-google-sign-in)

DOM contract used by ExUnit (`has_element?`, LazyHTML) and Playwright. IDs are stable. All visible text comes from Gettext keys listed in [research.md R-16](../research.md); literal Portuguese is never in templates.

## 1. Sign-in screen (`GET /`, `Layouts.public`)

| Element | Selector | Contract |
|---|---|---|
| Heading | `main h1` | unchanged from 001 |
| Introduction | `#introduction` | unchanged from 001 |
| Social-only statement | `#social-only` | `sign_in.social_only` — access uses a social account, Google only for now |
| Data-use statement | `#data-used` | `sign_in.data_used` — only name, email and photo are used |
| Sign-in button | `#google-sign-in` | The **only** `button` in `main`. `type="button"`, Google brand styling (R-16), mark `<img src="/images/google-g.svg" alt="">`, label in `<span id="google-sign-in-label">`. Attributes `data-label-initial`, `data-label-retry`, `data-return-to` (sanitised or empty). ≥ 44×44 px. |
| Notice region | `#sign-in-notice` | `role="status" aria-live="polite" aria-atomic="true"`. Always present (empty when no notice). Contains at most one visible child below. |
| Restricted notice | `#notice-restricted` | Visible when flash `:restricted` is set. `sign_in.notice.restricted`. |
| Canceled notice | `#notice-canceled` | Hidden template; shown by `sign_in.ts` or `?outcome=canceled`. Title + "nothing was changed". Button label → retry. |
| Failed notice | `#notice-failed` | Hidden template; shown on `failed` or `?outcome=failed`. Title + "check your connection and try again". Button label → retry. |
| Blocked notice | `#notice-blocked` | Hidden template; shown when `window.open` returns `null`. Explains the window was blocked and how to allow pop-ups for this site, then press the button again. Label unchanged. |
| Legal links | `#terms-link`, `#privacy-link` | unchanged from 001 |

Rules: showing any notice hides the others; a successful sign-in navigates away (notices disappear with the page). Focus stays on the button (never moved by a notice). No error codes appear in any notice.

## 2. Outcome page (`/auth/google` failure, `/auth/google/callback`; `Layouts.popup`)

Rendered inside the popup. No frame, no menu, no user data.

| Element | Selector | Contract |
|---|---|---|
| Root | `#sign-in-outcome` | `data-outcome="success|canceled|failed"`; on success `data-destination="<sanitised path or /plan>"` |
| Status text | `#sign-in-outcome-text` | `sign_in.popup.working` ("finishing sign-in…") — the window normally closes before it is read |
| Continue link | `#sign-in-outcome-continue` | `href` = destination (success) or `/?outcome=<outcome>`; `sign_in.popup.continue`. No-JS fallback. |

## 3. Client message contract (`assets/js/sign_in.ts`)

BroadcastChannel name `guitar-ritual-auth`, and `window.opener.postMessage(msg, location.origin)`:

```ts
type SignInOutcomeMessage =
  | { type: "sign-in-outcome"; outcome: "success"; destination: string }
  | { type: "sign-in-outcome"; outcome: "canceled" | "failed" }
```

Receivers ignore messages whose `origin !== location.origin` (postMessage) or whose shape does not match. `destination` is re-validated client-side (`isSafeInternalPath`: starts with `/`, not `//` or `/\`, not `/`, `/sign-out`, `/auth/…`); invalid → `/plan`.

Sign-in screen state machine (Vitest covers every transition):

```text
idle ──press──▶ window.open null ──▶ blocked (notice-blocked)
idle|canceled|failed|blocked ──press──▶ waiting (popup open)
waiting ──press──▶ waiting (popup.focus(), no new attempt)
waiting ──msg success──▶ navigate(destination)
waiting ──msg canceled──▶ canceled (label = retry)
waiting ──msg failed──▶ failed (label = retry)
waiting ──focus ∧ popup.closed──▶ GET /auth/status ─signed_in─▶ navigate(return_to || /plan)
                                                    └─not─────▶ canceled (label = retry)
any ──focus/visible ∧ GET /auth/status signed_in──▶ navigate(return_to || /plan)   (cross-tab)
any ──BroadcastChannel success from another tab──▶ navigate(return_to || /plan)
```

## 4. Simulator consent screen (dev/test/e2e builds only)

`GET /__simulated_google/authorize`. Not product UI; text may be English literals (excluded from the catalog-coverage test by path).

| Element | Selector |
|---|---|
| Form | `#simulated-google-form` |
| Fields | `#sim-sub`, `#sim-name`, `#sim-email`, `#sim-picture` (default persona pre-filled: `sub=sim-0001`, `name=Ana Simulada`, `email=ana@example.test`, `picture=https://example.test/ana.png`) |
| Omit toggles | `#sim-omit-name`, `#sim-omit-email`, `#sim-omit-picture` |
| Actions | `#sim-continue`, `#sim-decline`, `#sim-fail` |
| Test knobs | `#sim-tamper-state`, `#sim-reuse-code` |

## 5. Internal frame additions (`Layouts.frame`, all frame LiveViews)

`Layouts.frame` gains a required `current_scope` attr; `<body>` gets `data-user-id={@current_scope.user.id}` via the root layout when a scope is present (R-15).

| Element | Selector | Contract |
|---|---|---|
| Menu trigger | `#account-menu-trigger` | `button`, `aria-expanded="false|true"`, `aria-controls="account-menu-panel"`, accessible name = display name (`account.menu.open` interpolates it). Shows `#account-menu-avatar` (img, `alt=""`, `referrerpolicy="no-referrer"`) or `#account-menu-placeholder` (icon `hero-user-circle`, `aria-hidden`) plus the display name text. ≥ 44 px tall. |
| Panel | `#account-menu-panel` | `hidden` when closed. Contains `#account-photo` or `#account-photo-placeholder`, `#account-name`, `#account-email`, `#account-provider` (text `account.provider.google`), `#sign-out`. |
| Sign out | `#sign-out` | `<a href="/sign-out" data-method="delete" data-csrf=…>`; `account.sign_out`. |
| Close behaviours | — | Trigger click toggles; `phx-click-away` on panel closes; `Escape` (window keydown) closes and focuses the trigger. All client-side `JS` commands, no server round trip. |

Excluded from the menu (FR-010): account deletion, data export, language switching.

**Email exposure rule (FR-006, SC-007)**: `#account-email` is the only place an email is rendered. No other template, JSON (`/auth/status`), log line or `data-*` attribute contains it. ExUnit asserts this for every route.
