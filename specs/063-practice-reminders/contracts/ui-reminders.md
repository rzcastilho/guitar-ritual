# Contract: UI — Reminders screen, turn-off pages, account menu (063)

Strings are catalog keys (Gettext, `priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po`, and the design
system string files `docs/system-design/strings.*.json`); no literal text in templates (Principle V).
Every screen starts with `<Layouts.app flash={@flash} current_scope={@current_scope}>` (signed-in) or the
system page layout (turn-off pages, signed-out allowed).

## 1. Reminders screen — `/account/reminders`

Composition (no picture; recorded in `06-screens.md` section 8, built like "Export my data"):

| Order | Element | id | Component (design system) |
|---|---|---|---|
| 1 | Back link to the previous page ("Back") above the heading | `#reminders-back` | 02 §6.4 back link |
| 2 | Page header with the level 1 heading "Reminders" | `#reminders-title` | 02 §7 page header |
| 3 | Lead text: one email on days with practice planned, never when today is done | `#reminders-lead` | 02 §7 page header (description line) |
| 4 | Stopped notice (only when `stopped_reason = :rejected`): reason, "check that your address can receive mail", "the address comes from your Google account and cannot be changed here" | `#reminders-stopped` | 02 §8 notices (info, not danger) |
| 5 | Form `#reminders-form` (`phx-change="validate"`, `phx-submit="save"`) inside a card | | 02 §5 card |
| 5a | "Email reminders": segmented control Off / On (`role="group"` labelled by its visible label, buttons `#reminders-enabled-off` / `#reminders-enabled-on` with `aria-pressed`, `phx-click="set_enabled"`), mirrored in a hidden form input `reminders[enabled]`; nothing is saved until Save | `#reminders-enabled` | 02 §2.3 segmented control, as the account menu's session-end animation control |
| 5b | Time select "Time" (96 options 00:00…23:45, 24-hour, 19:00 preselected without a saved row); hidden when off, value kept | `#reminders-time` | 02 §3 text field (a native `<select>` drawn as the text field; documented in 02 §3 as its select variant before merge if 02 does not define one) |
| 5c | Zone in use: "Time zone: America/Sao Paulo" | `#reminders-zone` | page text (02 §7 description style) |
| 5d | Save (primary, the only accent fill) | `#reminders-save` | 02 §1.1 primary button |
| 6 | Zone offer (only when device zone ≠ saved zone and a row exists): "This device is in Asia/Tokyo." + secondary button "Use Asia/Tokyo" | `#reminders-zone-offer`, `#reminders-use-device-zone` | 02 §8 notice (info) with a 02 §1.1 secondary button |
| 7 | Status region `role="status" aria-live="polite"`: "Reminders on, at 19:00 (America/Sao Paulo)." / "Reminders off." / "Time zone changed to Asia/Tokyo." | `#reminders-status` | 04 §3.1 loading and saving |
| 8 | Offline notice (shown on `phx-disconnected`, hidden on `phx-connected`; Save `aria-disabled`): "You are offline. A connection is needed to save." | `#reminders-offline` | 04 §3.2 offline |

States (`data-state` on `#reminders`): `off-never` (no row: Off selected, time and zone hidden, no email
promise), `on`, `off` (row kept: time/zone remembered, shown muted), `stopped` (notice + Off selected),
`zone-differs` (modifier on `on`/`off`), `offline`, `save-error` (inline alert "Could not save. Try
again.", form kept).

Accessibility: every control has a visible label; 44-point targets; visible focus; the status region
announces the saved result; one `h1`; works 320–1920 wide (FR-007). No tier text, price or upgrade prompt
(FR-036).

## 2. Turn-off confirmation — `/reminders/off/:token` (match)

System page layout (03 §26): logo, one `h1` "Reminders are off" (`#reminders-off-title`), text "You will
not receive reminder emails. To turn them on again, open Reminders in your account menu."
(`#reminders-off-text`), and a link "Open Reminders" to `/account/reminders` (`#reminders-off-open`; a
signed-out visitor passes through sign-in). The heading region is `role="status"` so the result is
announced (FR-031). No name, address, plan or count anywhere (FR-029).

## 3. Link no longer valid — `/reminders/off/:token` (no match)

Same layout: `h1` "This link is no longer valid" (`#reminders-off-invalid-title`), text "Sign in to
manage reminders." and a link "Sign in" (`#reminders-off-sign-in`, `/sign-in?return_to=/account/reminders`).
Identical for a malformed link and a deleted account (FR-030).

## 4. Account menu

`#account-reminders-link`, `<.link navigate={~p"/account/reminders"} class="outline-button
account-action">` with `gettext("account.reminders.menu")`, placed after `.session_end_animation_control`
and immediately before `#account-export-link` (FR-001).

## 5. Catalog keys (both languages)

`account.reminders.menu`, `reminders.title`, `reminders.lead`, `reminders.enabled.label`,
`reminders.time.label`, `reminders.zone.label`, `reminders.zone.offer`, `reminders.zone.use`,
`reminders.save`, `reminders.status.on`, `reminders.status.off`, `reminders.status.zone_changed`,
`reminders.stopped.title`, `reminders.stopped.body`, `reminders.offline`, `reminders.error.save`,
`reminders.off.title`, `reminders.off.body`, `reminders.off.open`, `reminders.off.invalid.title`,
`reminders.off.invalid.body`, `reminders.off.invalid.sign_in`, and the email keys of
[email.md](./email.md) § 3.
