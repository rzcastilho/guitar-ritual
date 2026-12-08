# Research: Light theme and theme preference

**Feature**: `011-theme-preference` (breakdown `008-design-system/002-theme-preference`) | **Date**: 2026-12-08

Every decision below was taken headless; each records the alternatives that were rejected.
Sources read: `spec.md`, constitution v1.3.0, `docs/system-design/01-foundations.md` § 8,
`02-components.md` §§ 2, 2.3, `04-patterns.md` § 3.1, `strings.*.json`, and the code delivered by
010-foundations-and-shell (`assets/css/tokens.css`, `assets/css/app.css`, `root.html.heex`,
`AccountMenu`, `FrameHooks`, `UserAuth`, `Accounts`, `FaultInjection`, error and offline pages).

No `NEEDS CLARIFICATION` remained in the Technical Context after this research.

---

## R-01 Where the preference is stored

**Decision**: a `theme` column on `users`: `text NOT NULL DEFAULT 'system'` with a check constraint
`users_theme_allowed` (`theme IN ('system', 'dark', 'light')`). The schema field is
`field :theme, Ecto.Enum, values: [:system, :dark, :light], default: :system`. A new
`User.theme_changeset/2` casts only `:theme` and validates inclusion. `identity_changeset/2` does
not cast `theme`, and the sign-in upsert's `on_conflict: {:replace, [...]}` list does not name it,
so signing in again never resets the choice. The migration's column default backfills existing
accounts to `system` (FR-002, Q "storage shape").

**Rationale**: one account-level value with three allowed values and no history is exactly what
the spec asks for. The constraint makes "unrecognized" impossible at rest. `Accounts.theme/1`
still maps `nil` (a struct built in memory without the field, e.g. old fixtures) to `:system`,
which covers FR-018 everywhere the value is read.

**Alternatives considered**:
- A separate `user_preferences` table: a join and a second schema for one column; the constitution
  asks for the simplest solution.
- A JSONB `settings` map: no database-level validation; easy to drift.
- A Postgres enum type: altering it later needs a migration with `ALTER TYPE`; a text column with a
  check constraint follows the project's existing style (`users_photo_url_https`).
- Browser `localStorage` only: violates FR-003 (account-level, every device).

## R-02 How a theme is applied, and why nothing flashes

**Decision**: the server renders the attribute that `tokens.css` already understands (01 § 8.1):

| Situation | `<html>` attributes rendered |
|---|---|
| Signed-in, preference `dark` | `data-theme="dark" data-theme-preference="dark"` |
| Signed-in, preference `light` | `data-theme="light" data-theme-preference="light"` |
| Signed-in, preference `system` (or missing) | no `data-theme`; `data-theme-preference="system"` |
| No signed-in user (sign-in, terms, privacy, landing) | no `data-theme`, no `data-theme-preference` |
| 404 / 500 pages, offline page | no `data-theme` |

`data-theme="dark"` pinned by slice 010 is removed from `root.html.heex`, `404.html.heex`,
`500.html.heex` and `offline.html.heex`. A `Layouts.theme_attrs/1` helper computes the attributes
from `assigns[:current_scope]` (and the visit override of R-06), so every document rendered for a
signed-in user — LiveViews and controller pages such as terms and privacy — uses the stored
preference (FR-008).

When the attribute is absent, the existing `@media (prefers-color-scheme: light) { :root:not([data-theme]) … }`
block of `tokens.css` applies light when the system asks for it, and the browser re-evaluates it
the moment the system changes. Following the system therefore needs **no JavaScript** and reacts
without a reload (FR-006); explicit `dark`/`light` ignore the system because the attribute wins
(FR-007). No appearance signal → the media query does not match → dark (edge case).

**Why there is no flash (FR-009, SC-004)**: the attribute is in the first bytes of the HTML, and
`app.css` (which imports `tokens.css`) is a render-blocking stylesheet in `<head>`. The browser
cannot paint any frame before both are known, so the first frame is already in the right theme.
LiveView patches never touch `<html>` (the root layout is rendered once per full load), so live
navigation keeps it.

**Alternatives considered**:
- An inline `<script>` in `<head>` reading `localStorage` (the usual SPA trick): forbidden by the
  project rules (no inline scripts), and unnecessary because the server knows the preference.
- Applying the theme from `app.js` after load: `app.js` is `defer`, so a frame in the wrong theme
  could paint first — violates FR-009.
- A `theme` cookie read by the server: duplicates the account value and goes stale across devices.

## R-03 The offline page follows the system

**Decision**: `offline.html.heex` keeps its inline `<style>` (it must render with no network — slice
010 headless assumption "Offline page") and drops `data-theme="dark"`. Its style block gains a
`@media (prefers-color-scheme: light) { :root { … } }` block that redeclares the light values of
the custom properties the page already uses. The existing equality test against `tokens.css` is
extended to the light block (FR-008 last sentence).

**Alternatives considered**: linking `app.css` (not available offline); leaving it dark (violates
US3-4).

## R-04 The control: markup, accessibility and ownership of its DOM

**Decision**: a `theme_control/1` function component inside `GuitarRitualWeb.AccountMenu`, placed
in the panel after the provider line and **before** the sign-out form (FR-004 "above the actions").
Structure (full contract in [contracts/ui-theme-control.md](./contracts/ui-theme-control.md)):

- wrapper `#theme-preference` with `phx-hook="ThemeControl"` and `phx-update="ignore"` (the hook
  owns pressed state and the indicator once mounted; LiveView re-renders of the frame cannot
  revert them);
- visible label `#theme-label` ("Theme"/"Tema") above a `role="group"` `#theme-options`
  `aria-labelledby="theme-label"`;
- three `<button type="button">` items `#theme-option-system|dark|light` with `aria-pressed` and
  `data-theme-value`; exactly one pressed. Native buttons give Tab, Enter and Space for free.
- the save indicator `#theme-save-status` directly below (R-08).

The server renders the initial pressed item from the stored preference (or the visit override,
R-06), so it is correct before the hook mounts. On mount the hook re-reads
`document.documentElement.dataset.themePreference`, the single client-side source of truth for the
current selection.

**Alternatives considered**:
- `role="radiogroup"` with roving tabindex: the clarification fixes "labeled group of buttons, each
  reporting pressed", and Tab to each item.
- A native `<select>`: not the segmented control the design and spec require.
- A LiveComponent: the project avoids them; a function component plus a hook is enough.

## R-05 Saving: transport, ownership, last-wins and failure detection

**Decision**: the `ThemeControl` hook applies the theme first, then pushes a LiveView event
`theme:set` with `{theme, seq}` and a reply callback. A `handle_event` hook attached in
`GuitarRitualWeb.FrameHooks.on_mount/4` (so every frame LiveView, in both the `:frame` and the
`:plan` live sessions, handles it) calls `Accounts.update_theme(scope, value)` and replies
`%{ok: true, theme: value, seq: seq}` or `%{ok: false, seq: seq}`. Event contract in
[contracts/live-events.md](./contracts/live-events.md).

- **Ownership (FR-016)**: the user is taken from `socket.assigns.current_scope`; the payload
  carries no user id. `UserAuth`'s existing `:require_authenticated` hook re-validates the session
  on every client event, so a revoked session cannot save.
- **Validation**: the string is matched against the three literals (`"system" | "dark" | "light"`);
  anything else replies `ok: false` without touching the database. `String.to_atom/1` is never
  used on input.
- **Last wins (FR-015)**: a LiveView channel processes events in order, so the last selection is
  the last write. The client numbers each send (`seq`) and only lets the reply of the latest `seq`
  drive the indicator, so a late "Saved" for an older value never hides a newer failure.
- **Failure detection**: the reply is `ok: false` (database error; injectable with
  `FaultInjection.fail_next!(:theme_save)`), **or** the LiveView is not connected at the time of
  choosing (`pushEvent` rejects), **or** no reply arrives within 5 s. Any of these shows "Not
  saved" (FR-015 includes offline/disconnected).
- **Try again** re-sends the value that is selected *now*.
- After a successful save the server also updates `current_scope.user.theme` in the socket assigns
  so later server renders of the frame agree.

**Rationale**: the account menu is a LiveView screen (constitution stack table), the LiveView
socket already carries authentication and CSRF, and per-event session validation already exists.

**Alternatives considered**:
- A JSON `PUT /account/theme` endpoint called with `fetch`: works, but adds a route, a controller,
  a pipeline and a second auth path for something the LiveView socket already does.
- `phx-click` on each item straight to the server with `JS` commands for the visual change: cannot
  express the timeout/offline/last-wins rules nor the "Saved for 3 s" timer without a hook.
- A live push to other open sessions (PubSub): explicitly out of scope (other browsers learn on the
  next full load).

## R-06 Keeping an unsaved choice across in-app navigation

**Problem**: live navigation inside one `live_session` keeps `<html>` untouched, so the unsaved
theme stays. But the Plan screen lives in its own `live_session` (slice 005 R-13, for the leave
guard), so moving between Plan and the other screens is a full document load, which would render
the last *stored* preference — breaking US4-3 ("navigates within the app → stays light"). A full
reload, on the other hand, must render the stored preference.

**Decision**: a short-lived **visit-override cookie** `_gr_theme_visit`, written by the client only
while a choice is unsaved, and only at the moment of an in-app navigation:

1. While the hook holds an unsaved value, a capture-phase `click` listener on same-origin links
   (`a[href^="/"]`, including LiveView `navigate`/`patch` links) writes
   `_gr_theme_visit=<user_id>.<theme>; Path=/; Max-Age=10; SameSite=Lax` just before the browser
   (or LiveView) navigates.
2. On a full load the server (`Layouts.theme_attrs/1` via a plug-assigned value) honors the cookie
   only if the user id matches the signed-in user and the theme is one of the three literals,
   renders `data-theme`/`data-theme-preference` from it plus `data-theme-unsaved`, and deletes the
   cookie in the response. The hook, seeing `data-theme-unsaved`, starts in the "Not saved" state
   so "Try again" stays available.
3. A live navigation that did not need a full load clears the cookie on `phx:page-loading-stop`.
4. A reload (F5, address bar) involves no link click, so no cookie is present and the stored
   preference renders — exactly the rule in the clarification.
5. As soon as a save succeeds the hook stops writing the cookie.

The cookie holds no secret (user id + one of three words), is not `HttpOnly` because the client
writes it, and is ignored for any other user or value.

**Alternatives considered**:
- `sessionStorage` + apply from `app.js`: `app.js` is deferred, so a full load paints one frame in
  the stored theme first — violates FR-009.
- Moving Plan into the `:frame` live session: breaks the leave guard designed in slice 005.
- Having the server remember the unsaved value: the save failed precisely because the server could
  not take it.
- Detecting reloads with `performance.getEntriesByType("navigation")[0].type`: only known after the
  document is already painted.

## R-07 No animated color change on switch

**Problem**: slice 010 gave hover/focus/selection states a 120–150 ms `background-color`/
`border-color` transition. Changing every color token at once would animate all of those elements
(FR-005 "MUST NOT animate any color"; "no frames that mix both themes").

**Decision**: a `data-theme-switching` attribute on `<html>` and one rule in `app.css`:
`:root[data-theme-switching] *, :root[data-theme-switching] *::before, :root[data-theme-switching] *::after { transition: none !important; }`.
`assets/js/theme.ts` sets the attribute in the same task that changes `data-theme`, and removes it
after two `requestAnimationFrame` callbacks (style is recomputed with transitions off, then they
return for normal hover). For system changes, a `matchMedia("(prefers-color-scheme: light)")`
`change` listener sets the attribute; per the HTML rendering steps, media-query change events fire
before style recalculation of that frame, so the switch frame is transition-free too. Playwright
asserts `document.getAnimations().length === 0` right after both kinds of switch.

**Alternatives considered**: removing all transitions (regresses slice 010 states); declaring
transitions only inside `:hover` rules (a hovered element still animates).

## R-08 Announcements and the save indicator

**Decision** (contract in [contracts/ui-theme-control.md](./contracts/ui-theme-control.md) § 3):

- A visually hidden `role="status"` `#theme-announcement` receives "Theme: dark" / "Theme: light" /
  "Theme: follows the system" on each choice (polite, FR-005).
- `#theme-save-status` is the product save indicator (04 § 3.1) on one line of 14 below the control:
  - *Saving*: 14-point ring spinner (`border.default` ring + accent arc; static ring when reduced
    motion) + "Saving…" in `text.secondary`, inside a polite `role="status"`.
  - *Saved*: check icon + "Saved" in `text.success`, polite; removed after 3 s.
  - *Not saved*: warning icon + "Not saved. Your changes are still on screen." in `text.danger`,
    inside `role="alert"` (announced immediately), plus an outline danger button
    `#theme-save-retry` "Try again"; stays until a save succeeds.
- "Saving…" is only rendered if the reply has not arrived within 300 ms, avoiding a flash on fast
  saves (the 04 § 3.1 300 ms proposal for loading, reused).
- Strings come from the client catalog (`assets/js/i18n/locales/{pt-BR,en}.json`): `theme.announce.*`,
  `state.saving`, `state.saved`, `state.not_saved`, `common.retry`; values copied from
  `docs/system-design/strings.*.json` (`state.saving`, `state.saved`, `state.notSaved`,
  `common.retry`). Server-rendered labels use Gettext ids `account.theme.label`,
  `account.theme.option.system|dark|light`.

**Alternatives considered**: one shared live region for both announcements (the save state would
overwrite "Theme: …" within the same tick); a server-rendered indicator (the client already knows
every state; rendering it from the server would need extra round trips).

## R-09 Fitting three items in the 280-point panel at 320 wide

**Measurement** (Inter 14/500, slice 010 tokens): the panel at a 320 viewport is
`min(280, 320 − 2 × space.8)` wide with `space.8` padding, so the content box is ≈ 246. With the
design's item padding of 6 × 16, "Sistema" + "Escuro" + "Claro" need ≈ 237 plus 8 track padding and
8 of gaps ≈ 253 — **does not fit**. English labels are shorter.

**Decision**: inside the account panel the track spans the panel width (the design already allows
full width for tool tabs) and items use inline padding `space.6` (12) with `flex: 1 1 auto` and
`white-space: nowrap`; all other measurements (min height 44, `radius.sm`, text 14/500, track
`bg.page`, `radius.lg`, padding/gaps `space.2`) follow 02 § 2.3. Selected item follows the
single-selection rule from the clarification: `bg.selected` background **plus** `accent.default`
border, `text.on-selected`; others transparent with a `border.control` border, `text.secondary`.
So that selection does not depend on color alone (FR-013, Principle V), the pressed item's border
uses `border-width.emphasis` (2) instead of `border-width.default` (1), with padding reduced by the
1-point difference so the item size, and therefore the 320 fit, is unchanged.
Playwright checks at 320 that each item's `scrollWidth <= clientWidth`, that all three share one
row, and that the group does not overflow the panel; a catalog test checks that every EN label is
no longer than its PT counterpart, so the PT measurement covers both languages (the product UI
cannot switch to English before 005-account-and-languages).

**Alternatives considered**: shortening labels further (the clarification fixed them); letting the
control wrap (forbidden by FR-004); shrinking text to 13 (deviates from the type scale).

## R-10 Making the existing stylesheet correct in light

**Decision**: audit `app.css` with light active and fix by role, never by theme branch (01 § 8.1
"components never branch"):

1. **Operable boundaries (FR-011)**: every field, outline button, unselected chip/key/segmented item,
   checkbox and toggle whose border uses `border.subtle|default|strong` moves to `border.control`
   (dark `#767993` is also ≥ 3:1 there, so dark stays compliant). Decorative separators keep the
   subtle tokens.
2. **Forbidden pairs (FR-012)**: `text.tertiary`, `text.success`, accent-as-text and
   `status.recording`-as-text are removed from anything painted on `bg.selected-on-raised`, and
   `status.recording`-as-text from `bg.selected`; those elements use `text.primary` or
   `text.secondary`.
3. **Video (FR-014)**: player areas use `bg.media` (identical in both themes). Text or icons drawn
   *on* `bg.media` (the "video unavailable" state, player overlays) must stay light-on-dark, but
   `text.primary`/`text.secondary` flip. Such containers carry a `.gr-media` class whose rule
   re-points `--gr-color-text-primary` and `--gr-color-text-secondary` to the dark values, declared
   once in a new `assets/css/media-scope.css` (the only other file allowed color literals by the
   lint; a test asserts its values equal the dark `:root` values of `tokens.css`). `tokens.css`
   itself stays a verbatim copy of the design file.
4. **Hard-coded colors**: the topbar progress color `#0b5cad` in `assets/js/app.ts` is replaced by
   reading `--gr-color-accent-default` from computed style when it is shown.
5. The stylesheet lint from slice 010 (no color literal outside `tokens.css`) keeps guarding.

Verification is automated: axe `color-contrast` with zero violations on every screen in light at
1440 and 320, plus a Playwright check that every focusable form control/button in light has a
computed border color equal to `--gr-color-border-control` or is a filled (primary/selected) item.

**Alternatives considered**: a separate `light.css` with overrides (theme branching that the design
forbids and that drifts).

## R-11 Layout identity between themes (FR-010, SC-001)

**Decision**: a Playwright spec loads each screen of `e2e/support/screens.ts` at 320 and 1440, reads
the bounding box of every element under `<body>`, switches `data-theme` between `dark` and `light`
in-page, reads again and asserts equality. Only color tokens differ in `tokens.css`, so this
guards against accidental theme-conditional layout.

## R-12 Test seams and test layering

**Decision**:
- `GuitarRitual.Exercises.FaultInjection` gains the seam key `:theme_save`; `Accounts.update_theme/2`
  calls `FaultInjection.maybe_fail!(:theme_save)` and rescues DB errors into `{:error, :db_error}`.
  A test route `POST /__test__/account/fail-next-theme-save` arms it (compiled only with
  `:test_routes`, like the other seams).
- **ExUnit**: changeset and constraint, migration default, `update_theme/2` ownership and errors,
  sign-in upsert preserves `theme`, `theme_attrs/1` for every row of R-02, visit-override cookie
  acceptance/rejection, error and offline pages without `data-theme`, LiveView `theme:set` replies
  (`render_hook/3`), control markup ids and `aria-pressed`, Gettext keys in both locales.
- **Vitest** (`assets/test/theme.test.ts`): apply + switching attribute, announcement text,
  indicator states and 3 s "Saved" (fake timers), 300 ms "Saving…" delay, timeout and
  not-connected → "Not saved", last-wins with out-of-order replies, Try again re-sends current
  value, visit cookie written on link click only while unsaved and cleared after save.
- **Playwright** (`e2e/tests/theme-preference.spec.ts`, plus updates to `theme.spec.ts`,
  `a11y.spec.ts`, `layout.spec.ts`, `account-menu.spec.ts`, `keyboard.spec.ts`, `offline.spec.ts`,
  `not-found.spec.ts`): system following with `page.emulateMedia({colorScheme})`, persistence
  across two browser contexts, no-flash (request interception holds `app.js`, so the first painted
  frame can only come from server HTML + CSS; screenshot/computed background at
  `domcontentloaded`), failure + Try again, navigation Plan ↔ Practice while unsaved, reload
  restores stored, transitions absent, control fit at 320, axe in light.

**Alternatives considered**: mocking the save in Playwright via route interception (LiveView events
travel over the WebSocket; the server-side seam is simpler and already the project pattern).
