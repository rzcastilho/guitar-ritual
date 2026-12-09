---

description: "Task list for 011-theme-preference (light theme and account theme preference)"
---

# Tasks: Light Theme and Theme Preference

**Input**: Design documents from `/specs/011-theme-preference/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 – R-12), data-model.md, contracts/ (`theme-application.md`, `ui-theme-control.md`, `live-events.md`), quickstart.md

**Tests**: Included. plan.md and quickstart.md require ExUnit, Vitest and Playwright coverage for every rule and acceptance scenario (constitution quality gates).

**Organization**: Grouped by user story. Phases are ordered by priority (P1 stories US1, US2, US5 first, then P2 US3, US4); story numbers are the spec's.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: User story the task serves (US1 – US5)
- Paths are relative to the repository root. Single Phoenix project: `lib/`, `assets/`, `test/`, `e2e/`, `priv/`.
- `data-model.md` is the canonical source for field constraints; tasks cite `data-model.md` `Entity.field` instead of repeating them.

---

## Phase 1: Setup

**Purpose**: Shared scaffolding used by several stories.

- [X] T001 Generate the migration with `mix ecto.gen.migration add_theme_to_users` and implement it in `priv/repo/migrations/<timestamp>_add_theme_to_users.exs`: add the column and the `users_theme_allowed` check constraint exactly as defined for `users.theme` in `data-model.md` § 1 (reversible, `remove :theme` on down); then run `mix ecto.migrate`
- [X] T002 [P] Add a `theme` option (default `:system`) to the user fixture in `test/support/accounts_fixtures.ex`
- [X] T003 [P] Create Playwright helpers in `e2e/support/theme.ts`: set a user's stored preference (via sign-in as the test user plus the control or a test seam), emulate color scheme, read the applied theme (`data-theme` + computed `--gr-color-bg-page`), read `document.getAnimations().length`, and a first-paint probe that holds back `app.js` through route interception and reads the computed page background at `domcontentloaded`

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Persisted preference and its domain API. No story can start before this.

**⚠️ CRITICAL**: US1 – US5 all read or write `users.theme`.

- [X] T004 Add the `theme` field to `lib/guitar_ritual/accounts/user.ex` as specified for `data-model.md` `User.theme`, and add `User.theme_changeset/2` (casts only `:theme`; required, inclusion and `check_constraint` named `users_theme_allowed`); leave `identity_changeset/2` and the sign-in upsert replace list in `lib/guitar_ritual/accounts.ex` without `theme`
- [X] T005 Add to `lib/guitar_ritual/accounts.ex` the functions `theme/1`, `parse_theme/1` and `update_theme/2` per the Context API table in `data-model.md` § 1 (owner taken from `%Scope{}`, never from input; `FaultInjection.maybe_fail!(:theme_save)` before the write; rescue `DBConnection.ConnectionError` / `Postgrex.Error` into `{:error, :db_error}`; never `String.to_atom/1`); document the `:theme_save` key in `lib/guitar_ritual/exercises/fault_injection.ex`
- [X] T006 [P] Write `test/guitar_ritual/accounts/theme_test.exs`: default `:system` for new and pre-existing rows, constraint rejects other values, `update_theme/2` owner-only (another user's row unchanged), invalid value → `{:error, :invalid}` with no write, injected `:theme_save` fault → `{:error, :db_error}`, idempotent same-value write, `theme/1` maps `nil`/unknown to `:system`, `parse_theme/1` accepts only the three strings, sign-in upsert preserves a stored `theme`

**Checkpoint**: `mix test test/guitar_ritual/accounts/theme_test.exs` passes; foundation ready.

---

## Phase 3: User Story 1 - Follow the system theme (Priority: P1) 🎯 MVP

**Goal**: The light theme is live. Every screen follows the system by default and switches with the system, with no reload and no animation.

**Independent Test**: Emulate a light color scheme, open any screen, confirm light; flip to dark and back with no navigation.

### Tests for User Story 1

- [X] T007 [P] [US1] Write `test/guitar_ritual_web/theme_attrs_test.exs` for `Layouts.theme_attrs/1` rows of `contracts/theme-application.md` § 1: preference `dark` → `data-theme="dark"` + `data-theme-preference="dark"`; `light` likewise; `system`/missing → no `data-theme`, preference `system`; no scope → neither attribute
- [X] T008 [P] [US1] Update `test/guitar_ritual_web/design_tokens_test.exs`: no `data-theme` on the signed-out root, `404`, `500` and offline pages; offline inline styles contain the dark values on `:root` and the light values inside `@media (prefers-color-scheme: light)`, both equal to `assets/css/tokens.css`
- [X] T009 [P] [US1] Update `test/guitar_ritual_web/stylesheet_tokens_test.exs`: the only rule in `assets/css/app.css` that mentions `data-theme` is the `data-theme-switching` rule; no color literal outside `tokens.css` and `media-scope.css`
- [X] T010 [P] [US1] Write `assets/test/theme.test.ts` (part 1: `applyPreference` sets/removes `data-theme` and sets `data-theme-preference` synchronously inside a `data-theme-switching` window removed after two animation frames; `initTheme` wraps a `prefers-color-scheme` `change` event in the same window)
- [X] T011 [P] [US1] Write the US1-1/US1-2/US1-3 tests in `e2e/tests/theme-preference.spec.ts` (new user in light scheme → light page color and `System` default; `emulateMedia` dark and back switches with no navigation and `getAnimations()` empty) and update `e2e/tests/theme.spec.ts` (dark values with `data-theme=dark`; light values page `#f4f4f8`, surface `#ffffff`, raised `#ececf2` with `data-theme=light`)

### Implementation for User Story 1

- [X] T012 [US1] Add `theme_attrs/1` to `lib/guitar_ritual_web/components/layouts.ex` (scope → attribute list per `contracts/theme-application.md` § 1; no visit override yet) and replace the hard-coded `data-theme="dark"` in `lib/guitar_ritual_web/components/layouts/root.html.heex` with a spread of `theme_attrs`
- [X] T013 [P] [US1] Remove `data-theme="dark"` from `lib/guitar_ritual_web/controllers/error_html/404.html.heex` and `lib/guitar_ritual_web/controllers/error_html/500.html.heex`
- [X] T014 [P] [US1] In `lib/guitar_ritual_web/controllers/page_html/offline.html.heex` drop `data-theme` and add the light custom-property values under `@media (prefers-color-scheme: light) { :root { … } }` in the inline `<style>`, copied from `assets/css/tokens.css`
- [X] T015 [P] [US1] Add the single transition-off rule for `:root[data-theme-switching]` (`*`, `::before`, `::after`, `transition: none !important`) to `assets/css/app.css`
- [X] T016 [US1] Create `assets/js/theme.ts` with `applyPreference(pref)` and `initTheme()` per `contracts/theme-application.md` § 3 (system `change` listener wrapped in `data-theme-switching`), and call `initTheme()` from `assets/js/app.ts`
- [X] T017 [P] [US1] Update `e2e/tests/offline.spec.ts` and `e2e/tests/not-found.spec.ts`: offline page and 404 follow the emulated color scheme in both directions

**Checkpoint**: US1 independently works: light theme appears and follows the system. Run T007 – T011, T017.

---

## Phase 4: User Story 2 - Choose a theme in the account menu (Priority: P1)

**Goal**: A labeled segmented control in the account panel applies the choice instantly, announces it, and stores it on the account (happy path: saving → saved).

**Independent Test**: Press Dark while the system is light; the page is dark in the same frame, "Tema: escuro" is announced, "Salvo" shows then clears after 3 s; a new browser context signing in as the same user is dark.

### Tests for User Story 2

- [X] T018 [P] [US2] Update `test/guitar_ritual_web/live/account_menu_test.exs`: ids from `contracts/ui-theme-control.md` § 1, group labeled by `#theme-label`, exactly one `aria-pressed="true"`, control precedes `#sign-out`; `render_hook(view, "theme:set", %{"theme" => "dark", "seq" => 1})` replies `ok: true`, persists, updates `current_scope.user.theme`; invalid value replies `ok: false` with no write
- [X] T019 [P] [US2] Update `test/guitar_ritual_web/catalog_test.exs` and `test/guitar_ritual_web/catalog_coverage_test.exs`: new Gettext ids and client catalog keys exist in `pt-BR` and `en`; each EN option label is no longer than its PT label
- [X] T020 [P] [US2] Extend `assets/test/theme.test.ts` (part 2): selecting an item applies the theme, moves `aria-pressed`, writes `theme.announce.<value>` to `#theme-announcement`, pushes `theme:set` with an incrementing `seq`; selecting the pressed item does nothing; "Saving…" renders only after 300 ms without reply; `ok:true` shows "Saved" and clears after 3 s (fake timers, fake `pushEvent`)
- [X] T021 [P] [US2] Add to `e2e/tests/theme-preference.spec.ts`: US2-1 (panel at 320 in PT: label + three items on one row, none truncated, one pressed, each ≥ 44 high, `scrollWidth <= clientWidth`, group within the panel, pressed item's computed border width greater than each unpressed item's with equal outer heights per `contracts/ui-theme-control.md` § 5), US2-2, US2-3/SC-005 (second context), US2-4 (Light with dark scheme ignores later scheme flips), rapid changes Dark → Light → System ends with System pressed and stored
- [X] T022 [P] [US2] Update `e2e/tests/account-menu.spec.ts` and `e2e/tests/keyboard.spec.ts`: Tab order trigger → System → Dark → Light → Sign out; Enter and Space select; Escape and click-away still close the panel and return focus to the trigger

### Implementation for User Story 2

- [X] T023 [P] [US2] Add Gettext ids `account.theme.label` and `account.theme.option.system|dark|light` (values in `data-model.md` § 5) to `priv/gettext/pt_BR/LC_MESSAGES/default.po`, `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/default.pot`
- [X] T024 [P] [US2] Add the client catalog keys `theme.announce.dark|light|system`, `state.saving`, `state.saved`, `state.not_saved`, `common.retry` (values in `data-model.md` § 5; reuse an existing key with the same value) to `assets/js/i18n/locales/pt-BR.json` and `assets/js/i18n/locales/en.json`
- [X] T025 [US2] Add `theme_control/1` to `lib/guitar_ritual_web/components/account_menu.ex` inside the panel after `#account-provider` and before the sign-out form, with the exact DOM of `contracts/ui-theme-control.md` § 1 (`phx-hook="ThemeControl"`, `phx-update="ignore"`, server-rendered pressed item from `Accounts.theme/1`)
- [X] T026 [P] [US2] Style the control and save indicator in `assets/css/app.css` using tokens only per `contracts/ui-theme-control.md` §§ 2 – 3 (full-width track, 12-point item padding, selected = `bg.selected` + `accent.default` border, unselected = `border.control`, min height 44 for items and for `#theme-save-retry`, `.sr-only` announcement, static ring under reduced motion)
- [X] T027 [US2] Add the `:handle_event` hook for `"theme:set"` in `lib/guitar_ritual_web/live/frame_hooks.ex` per `contracts/live-events.md` (validate with `Accounts.parse_theme/1`, owner from `socket.assigns.current_scope`, reply `%{ok: …, theme:, seq:}`, update scope user on success, log `theme_save_failed` with `user_id` only; `{:cont, socket}` for every other event)
- [X] T028 [US2] Implement the `ThemeControl` hook in `assets/js/theme.ts` (select → `applyPreference`, pressed state, announcement, `pushEvent` with `seq`, 300 ms delayed "Saving…", "Saved" for 3 s, read selection from `document.documentElement.dataset.themePreference` on mount, no-op on the pressed item) and register it in the hooks map in `assets/js/app.ts`

**Checkpoint**: US1 and US2 both work; theme is choosable and stored.

---

## Phase 5: User Story 5 - Light theme is readable and consistent (Priority: P1)

**Goal**: Every existing screen is correct in light: bordered operable controls, valid contrast, dark video area, identical layout between themes.

**Independent Test**: axe has zero violations on every screen in both themes at 1440 and 320; element boxes are identical between themes.

### Tests for User Story 5

- [X] T029 [P] [US5] Extend `e2e/tests/a11y.spec.ts`: axe (including `color-contrast`) zero violations for every screen in `e2e/support/screens.ts` in both themes at 1440 and 320, with the account panel open
- [X] T030 [P] [US5] Extend `e2e/tests/layout.spec.ts` (SC-001): at 320 and 1440 read every element's bounding box under `<body>`, flip `data-theme` dark ↔ light in-page, and assert identical boxes
- [X] T031 [P] [US5] Add to `e2e/tests/theme-preference.spec.ts`: US5-1 (in light every focusable field, button, unselected chip/key/segment item has computed border color equal to `--gr-color-border-control` unless filled) and US5-3 (practice with a clip: player area background `#0c0d12` in both themes)
- [X] T032 [P] [US5] Add `.gr-media` assertions to `test/guitar_ritual_web/design_tokens_test.exs`: `assets/css/media-scope.css` token values equal the dark `:root` values of `assets/css/tokens.css`

### Implementation for User Story 5

- [X] T033 [P] [US5] Create `assets/css/media-scope.css` with the `.gr-media` scope re-pointing `--gr-color-text-primary` and `--gr-color-text-secondary` to the dark values, and import it from `assets/css/app.css` keeping the `@import "tailwindcss" source(none)` header unchanged
- [X] T034 [US5] Audit `assets/css/app.css` in light (R-10): move operable-control borders (fields, outline buttons, unselected chips/keys/segmented items, checkboxes, toggles) to `border.control` and keep subtle tokens only on decorative separators
- [X] T035 [US5] In `assets/css/app.css` (and any template that sets these classes under `lib/guitar_ritual_web/`) remove `text.tertiary`, `text.success`, accent-as-text and `status.recording`-as-text from anything on `bg.selected-on-raised`, and `status.recording`-as-text from `bg.selected`, using `text.primary`/`text.secondary` instead (FR-012)
- [X] T036 [US5] Apply `bg.media` and the `.gr-media` class to every video/player area and overlay text container (clip player, "video unavailable" state) in `lib/guitar_ritual_web/` templates and `assets/css/app.css` (FR-014)
- [X] T037 [US5] Replace the hard-coded topbar progress color `#0b5cad` in `assets/js/app.ts` with the computed value of `--gr-color-accent-default`
- [X] T038 [US5] Fix every axe or box regression reported by T029 – T031 in `assets/css/app.css` and templates, then re-run until zero violations (verify data colors always keep their text name, FR-013)

**Checkpoint**: All existing screens correct in light; SC-001 and SC-002 hold.

---

## Phase 6: User Story 3 - No flash and signed-out pages (Priority: P2)

**Goal**: No frame is ever painted in the wrong theme; signed-out, error and offline pages follow the system; signed-in terms/privacy use the preference.

**Independent Test**: With a stored preference opposite to the system, repeated loads with `app.js` held back always paint the preferred theme.

### Tests for User Story 3

- [X] T039 [P] [US3] Extend `test/guitar_ritual_web/theme_attrs_test.exs`: signed-in terms and privacy render the stored preference; signed-out sign-in, terms, privacy, the simulated consent page and the auth outcome popup render neither attribute
- [X] T040 [P] [US3] Add to `e2e/tests/theme-preference.spec.ts`: US3-1/SC-004 (preference opposite to scheme, `app.js` held back, 10 loads plus Plan ↔ Practice navigations, first-paint page background always the preferred theme), US3-2 (signed-out sign-in, terms, privacy, 404, 500 follow both schemes), US3-3 (signed-in Light + dark scheme → terms and privacy light), US3-4 (offline fallback via service worker follows both schemes)

### Implementation for User Story 3

- [X] T041 [US3] Verify that the terms and privacy controllers and every other full-document controller page (consent, auth popup) pass `current_scope` (or deliberately none) to the root layout in `lib/guitar_ritual_web/controllers/` and `lib/guitar_ritual_web/user_auth.ex`, so `theme_attrs/1` yields the rows of `contracts/theme-application.md` § 1; fix any page that does not
- [X] T042 [US3] Add the 500 page test route usage and ensure `e2e/support/screens.ts` includes `404`, `500` (test route), sign-in, terms, privacy and offline so T029, T030 and T040 cover them

**Checkpoint**: FR-008, FR-009 and SC-004 verified.

---

## Phase 7: User Story 4 - Choice cannot be saved (Priority: P2)

**Goal**: A failed save keeps the chosen theme for the visit, shows "Not saved" with "Try again", and survives in-app navigation (including the full loads into and out of Plan) but not a reload.

**Independent Test**: Arm the fault seam, press Light; theme applies and "Não salvo…" with retry shows; Try again saves.

### Tests for User Story 4

- [X] T043 [P] [US4] Extend `test/guitar_ritual_web/theme_attrs_test.exs` for the visit override: cookie `_gr_theme_visit=<user_id>.<theme>` accepted only for the signed-in same user with a valid value (renders `data-theme`, `data-theme-preference`, `data-theme-unsaved`), ignored for another user, malformed value or signed-out page, and deleted by the response in every case
- [X] T044 [P] [US4] Extend `test/guitar_ritual_web/live/account_menu_test.exs`: `theme:set` with the armed `:theme_save` fault replies `ok: false` with `seq` echoed and writes nothing
- [X] T045 [P] [US4] Extend `assets/test/theme.test.ts` (part 3): `ok:false`, not-connected rejection and 5 s timeout → "Not saved" in `role="alert"` with `#theme-save-retry`; only the latest `seq` reply drives the indicator (out-of-order replies); Try again sends the currently selected value; visit cookie written on same-origin link click only while unsaved, cleared after a successful save and after `phx:page-loading-stop`; `data-theme-unsaved` on load starts in "Not saved"
- [X] T046 [P] [US4] Add to `e2e/tests/theme-preference.spec.ts`: US4-1 (arm `POST /__test__/account/fail-next-theme-save`, press Light → applied, alert + retry visible, `#theme-save-retry` bounding box height ≥ 44), US4-2 (Try again → "Salvo", new context sees light), US4-3 (fail, navigate Practice → Exercises → Plan → Practice stays light; reload renders stored preference), offline choice (`context.setOffline(true)`, press Dark → dark applied, "Não salvo…" shown)

### Implementation for User Story 4

- [X] T047 [US4] Add the `fail_next_theme_save` action to `lib/guitar_ritual_web/controllers/test_support_controller.ex` and the route `POST /__test__/account/fail-next-theme-save` (only inside the `:test_routes` scope) to `lib/guitar_ritual_web/router.ex`, calling `FaultInjection.fail_next!(:theme_save)`
- [X] T048 [US4] Complete failure handling in the `ThemeControl` hook in `assets/js/theme.ts`: reply `ok:false`, rejected `pushEvent` and 5 s timeout → "Not saved" (`role="alert"`, warning icon, `#theme-save-retry` with min height 44); latest-`seq` rule; Try again re-sends the current value; stays until a save succeeds (`contracts/ui-theme-control.md` § 3)
- [X] T049 [US4] Implement the visit override on the client in `assets/js/theme.ts`: while unsaved, a capture-phase click listener on same-origin `a[href^="/"]` writes `_gr_theme_visit=<user_id>.<theme>; Path=/; Max-Age=10; SameSite=Lax` (cookie shape in `data-model.md` § 3); clear it after a successful save and on `phx:page-loading-stop`; read `data-theme-unsaved` on mount
- [X] T050 [US4] Implement the visit override on the server: read and validate `_gr_theme_visit` in `lib/guitar_ritual_web/user_auth.ex` (`fetch_current_scope`: same user id, theme via `Accounts.parse_theme/1`, signed-in only), always delete the cookie in the response, expose the override to `Layouts.theme_attrs/1` in `lib/guitar_ritual_web/components/layouts.ex` (adds `data-theme-unsaved`) and use it for the initially pressed item in `lib/guitar_ritual_web/components/account_menu.ex`

**Checkpoint**: All five stories independently functional.

---

## Phase 8: Polish & Cross-Cutting Concerns

- [X] T051 [P] Confirm every new interface string comes from Gettext or the client catalog in PT and EN, and run `MIX_ENV=test mix gettext.extract --check-up-to-date`, fixing `.pot`/`.po` drift in `priv/gettext/`
- [X] T052 [P] Run `npm --prefix assets test` and `npx tsc --noEmit` in `assets/`; fix failures in `assets/js/theme.ts` and `assets/test/theme.test.ts`
- [X] T053 Run the whole Playwright suite (`npm --prefix e2e test`, `MIX_ENV=e2e`) and confirm the 001 – 010 specs still pass; fix regressions caused by `data-theme` no longer being pinned
- [X] T054 Run `scripts/check.sh` and `mix precommit` and fix all reported issues
- [X] T055 Run the validation steps of `specs/011-theme-preference/quickstart.md` §§ 1 – 4 (including the `\d users` database check) and fix any mismatch

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (1)**: none. **Foundational (2)**: after T001 (T002 and T003 may run alongside it). Blocks all stories.
- **US1 (3)**: after Phase 2. **US2 (4)**: after Phase 2; shares `assets/js/theme.ts` and `app.ts` with US1, so T028 follows T016.
- **US5 (5)**: after US1 (needs light rendering) and benefits from US2 (panel open in axe/layout tests).
- **US3 (6)**: after US1 (and US2 for the stored-preference flows).
- **US4 (7)**: after US2 (extends the same hook, hook event handler and control).
- **Polish (8)**: after all stories.

### Within a Story

Tests are written first and must fail before implementation. Server before client where they touch the same contract (T027 before T028). Tasks touching the same file (`assets/js/theme.ts`, `assets/css/app.css`, `layouts.ex`, `theme-preference.spec.ts`) are sequential even where marked [P] across different files.

### Parallel Opportunities

- Setup: T002, T003. Foundational: T006 after T004/T005.
- US1: T007 – T011, T013 – T015, T017 together after T012 / T016 where noted.
- US2: T018 – T022 together; T023, T024, T026 together before T025 / T028.
- US5: T029 – T032 together; T033 alongside T034 prep.
- US3 and US4 may proceed in parallel by different developers once US2 is done (they touch different files except `theme_attrs_test.exs`, `theme.ts` and `theme-preference.spec.ts`, where edits must be merged in order).

## Parallel Example: User Story 2

```bash
Task: "T018 account_menu_test.exs control + theme:set tests"
Task: "T019 catalog tests for new keys"
Task: "T020 theme.test.ts selection/announce/save tests"
Task: "T023 Gettext ids in priv/gettext/*"
Task: "T024 client catalog keys in assets/js/i18n/locales/*"
```

## Implementation Strategy

### MVP First (US1)

1. Phases 1 – 2, then US1. **Validate**: light follows the system on every screen, no reload.
2. Add US2 so users can choose and persist (the pair US1 + US2 is the minimum shippable feature).
3. Add US5 before any release, since light must be readable and accessible, not merely present.
4. Add US3 and US4 (verification of no-flash and failure behavior), then Polish.

### Incremental Delivery

Each story adds value without breaking the previous: US1 (light via system) → US2 (choice + storage) → US5 (quality of light) → US3 (no flash proof, signed-out pages) → US4 (failure handling).

---

### Pre-merge manual verification

Human-only checks per constitution v1.3.0; to be recorded in the PR description, not executed as tasks:

- First visual review of every real screen in the light theme (the design has no drawn light screen); note any surface that looks wrong.
- Confirm the placement of the control in the account menu panel at PR review.
- On a real phone and a desktop, toggle the OS appearance with "System" selected and confirm the product follows without a reload.
