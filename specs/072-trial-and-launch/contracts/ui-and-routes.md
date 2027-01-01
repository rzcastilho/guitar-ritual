# Contract: screens, element ids, routes and test support

Decisions: [research.md](../research.md) R-09, R-10, R-14, R-17.

## Routes

| Route | Handler | Pipeline | Notes |
|---|---|---|---|
| `POST /account/trial-announcement/dismiss` | `TrialAnnouncementController.dismiss` | `:browser`, `:require_authenticated` | New. Form param `return_to` (local path only, else `/`); sets `notice_dismissed_at`; 302 back. Signed out → sign-in redirect as any account route. |
| `GET /` | `PageController.landing` | unchanged | Branches on `Sales.open?/0` (below). |
| `GET /account/pro` | `ProLive` | unchanged (`:sales_open`) | Adds the trial note. 404 while closed as in 070. |
| `POST /test/billing/launch/open` | `TestSupportController` | test support only | `{by, terms_published, test_purchase_passed}` → JSON of `Launch.open/1`. |
| `POST /test/billing/launch/close` | `TestSupportController` | test support only | `{by}` → JSON of `Launch.close/1`. |
| `POST /test/billing/trial` | `TestSupportController` | test support only | `{email, starts_at, state}`: put the signed-in test account's trial at a given instant/state (to see "9 days left", the last 3 days, ended). `state: "none"` deletes the account's trial row and recomputes its tier through `Tier`, so a 070/071 spec keeps the trial-free account it was written for (R-17). |
| `POST /test/billing/trial-sweep` | `TestSupportController` | test support only | Runs `TrialSweep` once at an optional `now`. |
| `POST /test/billing/cancel-in-product` | `TestSupportController` | test support only | `{available}` toggles the capability flag for refusal specs. |

The new dismiss route gets a row in the screen registry of `docs/system-design/06-screens.md` only as
an action of the shell (it renders no page); the conformance audit is unaffected.

## Element ids

| Id | Where | Shown when | Content |
|---|---|---|---|
| `#account-menu-trial` | Account menu (every signed-in page) | Sales open and trial running | Link to `/account/pro`: "Pro trial, N days left" / "Teste do Pro, N dias restantes", plus " (ends Jan 4)" / " (termina em 4 de jan.)" when N ≤ 3. Replaces `#account-menu-pro` while on trial. Plain text; no colour-only meaning. |
| `#trial-announcement` | `Layouts.app`, above the page content | Sales open, `announced_at` set, not dismissed | `role="status"` informational notice: heading, the FR-024 sentences, end date, link `#trial-announcement-plans` to `/account/pro`, dismiss form `#trial-announcement-dismiss` with a button labelled "Dismiss" (keyboard, visible focus, 44-point target). Never rendered in `PracticeLive`'s session area (it sits in the shell above the page). |
| `#pro-trial-note` | `ProLive` (plans page) | Trial running | "Your trial ends on DATE. Your paid period starts today." before the buy buttons. |
| `#landing-tiers` | Landing page | Sales open | Free and Pro side by side from `Entitlements.comparison/0`; `#landing-price-usd-monthly`, `#landing-price-usd-yearly`, `#landing-price-brl-monthly`, `#landing-price-brl-yearly`; `#landing-trial-line` "14 days of Pro, no card asked"; links `#landing-terms-link`, `#landing-privacy-link`. |
| `#landing-faq-price` | Landing FAQ | Always | Closed: 056 wording (unchanged key). Open: prices, the trial, the daily loop stays free; no "nothing is paid" claim. |

All strings are Gettext keys under `trial.*` and `landing.tiers.*` with `ngettext` plurals in
`priv/gettext/{default.pot,en/LC_MESSAGES/default.po,pt_BR/LC_MESSAGES/default.po}`; money and dates
through `FretmonkWeb.Format`. Styles only with `--fm-*` tokens.

## Visibility matrix

| State | Menu line | Announcement | Plans page | Landing tiers/prices |
|---|---|---|---|---|
| Sales closed (never opened, or closed again) | no | no | 404 | no (056 wording) |
| Open, trial running | yes | until dismissed (if announced) | yes + trial note | yes |
| Open, trial ended / never had one / paid | no | no (unless announced and not dismissed, running only) | yes, 070 offers | yes |
| Open, converted | no | no | 070/071 as today | yes |
