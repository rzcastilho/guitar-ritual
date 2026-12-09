# Data Model: Sign-in Screen

**Feature**: `013-sign-in-screen` | **Date**: 2026-12-09

This feature changes presentation and copy only. **No database table, column, migration or
persisted device storage changes.** The entities below are the view-state the screen derives
from existing inputs; they are documented so tests can enumerate every state.

## 1. Sign-in outcome (client view state)

Owned by `assets/js/sign_in.ts` (`SignInState`), seeded by the server from `?outcome=`.

| State | Entered when | Visible notice | Region | Button label key |
|---|---|---|---|---|
| `idle` | page load without `?outcome=` | `notice-restricted` if the server rendered it, else none | polite `#sign-in-notice` | `login.with_google` |
| `waiting` | button pressed and the Google window opened | none (all hidden) | — | `login.with_google` (`aria-busy="true"`) |
| `canceled` | outcome message `canceled`, closed popup with no session, or `?outcome=canceled` | `notice-canceled` (neutral) | polite `#sign-in-notice` | `login.retry_with_google` |
| `failed` | outcome message `failed` or `?outcome=failed` | `notice-failed` (error) | assertive `#sign-in-alert` | `login.retry_with_google` |
| `blocked` | `window.open` returned null/closed | `notice-blocked` (informational) | polite `#sign-in-notice` | `login.with_google` |
| *(success)* | outcome message `success` or session found | page navigates away | — | — |

Transitions (unchanged from 002):

```text
idle ──click/open ok──▶ waiting ──canceled──▶ canceled ──click──▶ waiting …
  │                       │  └──failed────▶ failed   ──click──▶ waiting …
  │                       └──success──▶ (navigate to return address or /plan)
  └──click/open blocked──▶ blocked ──click──▶ waiting | blocked
canceled|failed|blocked ──click/open blocked──▶ blocked
```

Invariants (tested):

- At most one element with class `notice` is visible inside `#sign-in-card` in every state.
- `notice-restricted` is visible only in `idle` and never after the first click.
- Only `notice-failed` is inside the `role="alert"` region.
- Restricted + `?outcome=` on the same load: the outcome wins (state ≠ `idle` hides restricted).

## 2. Return address (server, unchanged)

| Field | Source | Rule |
|---|---|---|
| `return_to` | `?return_to=` query, set by `UserAuth` when a restricted GET is denied | `GuitarRitualWeb.ReturnTo.sanitize/1` (same-site path only); carried in `data-return-to` on the button; never displayed. |
| `restricted?` | flash `:restricted` set by `UserAuth` | Renders `notice-restricted` on that response only. |

## 3. Notice (presentation entity)

Rendered by `StateComponents.notice/1` ([contracts/ui-sign-in.md](./contracts/ui-sign-in.md) § 3).

| Attribute | Values | Notes |
|---|---|---|
| `kind` | `:info` \| `:neutral` \| `:error` | Border token: `accent.default` / `border.neutral-emphasis` / `border.danger`. Icon: none / `hero-information-circle` (`text.secondary`) / `hero-exclamation-triangle` (`text.danger`). |
| `id` | `notice-restricted`, `notice-canceled`, `notice-failed`, `notice-blocked`, `provisional-notice` | Stable ids used by `sign_in.ts` and tests. |
| `hidden` | boolean | Toggled by the client; the live region stays in the DOM. |
| `title` slot | catalog text, weight 600 | Required; names the situation. |
| text | catalog text | What to do. No codes, no `!`. |

Instances on the sign-in card:

| Notice | Kind | Title key | Text key |
|---|---|---|---|
| restricted | info | `login.restricted.title` | `login.restricted.text` |
| blocked | info | `sign_in.notice.blocked.title` | `sign_in.notice.blocked.body` |
| canceled | neutral | `login.cancelled.title` | `login.cancelled.text` |
| failed | error | `login.failed.title` | `login.failed.text` |

## 4. Catalog string

A Gettext entry (`default` domain) with `msgid` matching `^[a-z0-9_]+(\.[a-z0-9_]+)+$`, a
non-empty pt_BR `msgstr` and a non-empty en `msgstr`, no `!` in either. The complete list, its
design-catalog origin and the obsolete ids removed are in
[contracts/catalog-keys.md](./contracts/catalog-keys.md).

## 5. Compiled offline stylesheet (build-time value)

`PageHTML.offline_css/0` returns a compile-time string =
`assets/css/tokens.css` ⧺ `assets/css/fonts.css` ⧺ `assets/css/offline.css`, declared as
`@external_resource`s. Invariant: `offline.css` uses only `var(--gr-*)` values (checked by
`stylesheet_tokens_test.exs`); the `/offline` response's single `<style>` equals this string.
