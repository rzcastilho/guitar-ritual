---

description: "Task list for 064 Install Fretmonk on the device"
---

# Tasks: Install Fretmonk on the device

**Input**: Design documents from `/specs/064-installable-app/`

**Prerequisites**: plan.md, spec.md, research.md (R-01..R-09), data-model.md, contracts/ (`app-manifest.md`, `ui-install-entry.md`, `screen-wake-and-updates.md`), quickstart.md

**Tests**: Included. Plan R-09 and the quickstart "Automated checks" table require them (ExUnit, Vitest, targeted Playwright `test:only`). Real-device installation and screen dimming are manual pre-merge checks (quickstart), not tasks.

**Organization**: Grouped by user story. No database change (FR-019), no new route with a page, no new dependency.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1..US4 from spec.md
- Constrained fields are cited as `data-model.md` + `Entity.field` (the canonical definition); constraints are not repeated here.

## Path Conventions

Phoenix monolith: server `lib/fretmonk_web/`, client `assets/js/`, client tests `assets/test/`, server tests `test/fretmonk_web/`, browser specs `e2e/tests/`, catalogs `priv/gettext/`, design docs `docs/system-design/`.

**Browser-spec rules** (AGENTS.md): run one spec with `npm --prefix e2e run test:only -- <pattern>`; never the full suite, never plain `npm --prefix e2e test -- <pattern>`. A new spec lands in the group whose project prefix matches its name (`account-*` → account, `practice-*` → practice, otherwise `shell`); T-tasks below only verify this with `npm --prefix e2e run check:groups`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Static assets and catalog skeleton every story needs.

- [X] T001 Create `scripts/render-app-icons.mjs`: one-off script using the Playwright Chromium pinned in `e2e/` that draws `docs/system-design/brand/symbol-dark.svg` on the dark `color.bg.page` square (read from `docs/system-design/tokens.json`, no literal) and writes `priv/static/images/app/icon-192.png`, `icon-512.png`, `icon-maskable-512.png` (symbol inside the central 80 % circle) and `apple-touch-icon-180.png`, per research R-03 and `data-model.md` `App manifest.icons`
- [X] T002 Run `node scripts/render-app-icons.mjs` once and commit the four PNGs in `priv/static/images/app/`; verify each PNG header pixel size equals its file name (192, 512, 512, 180)
- [X] T003 [P] Add the five `account.install.*` keys (`menu`, `step_menu`, `step_choose`, `step_open`, `other_browser`; EN texts in `contracts/ui-install-entry.md`) with Portuguese translations to `priv/gettext/en/LC_MESSAGES/default.po`, `priv/gettext/pt_BR/LC_MESSAGES/default.po` and `priv/gettext/default.pot` (FR-017, Principle V)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Token-derived colors module used by the manifest (US1) and the head tags (US1) and read by `theme.ts`.

**⚠️ CRITICAL**: US1 cannot start before T004.

- [X] T004 Create `lib/fretmonk_web/app_manifest.ex`: compile-time module (with `@external_resource` on `docs/system-design/tokens.json` and `tokens.light.json`, same approach as `Fretmonk.Reminders.Email`) exposing `manifest/0` (map per `data-model.md` `App manifest.id`, `.name`, `.short_name`, `.start_url`, `.scope`, `.display`, `.orientation`, `.background_color`, `.theme_color`, `.icons`) and `theme_colors/0` (dark and light `color.bg.page`); MUST NOT include `orientation`, `related_applications`, `shortcuts`, `share_target` (`contracts/app-manifest.md`)

**Checkpoint**: manifest data available; stories can start.

---

## Phase 3: User Story 1 - Open practice from an icon in its own window (Priority: P1) 🎯 MVP

**Goal**: Fretmonk is installable: valid manifest, icons and head tags on every page; the window color follows the theme; signed-out launch ends on `/practice`.

**Independent Test**: `curl -i localhost:4000/manifest.webmanifest` returns the manifest; icons return PNGs of declared size; `/`, `/sign-in`, `/plan` carry manifest link, apple-touch icon and `theme-color` tags per preference; signed-out `/practice` round-trips through sign-in to `/practice`.

### Tests for User Story 1

- [X] T005 [P] [US1] ExUnit `test/fretmonk_web/app_manifest_test.exs`: manifest fields and values per `data-model.md` `App manifest.*`; `background_color`/`theme_color` equal the tokens values; each icon file exists, is a PNG and its header size equals the declared `sizes`; forbidden keys absent
- [X] T006 [P] [US1] ExUnit `test/fretmonk_web/controllers/app_manifest_controller_test.exs`: `GET /manifest.webmanifest` → 200, `application/manifest+json; charset=utf-8`, `cache-control: no-cache`, no `set-cookie`, no session/CSRF/auth needed; the four icon URLs return `image/png`
- [X] T007 [P] [US1] ExUnit `test/fretmonk_web/app_head_test.exs`: root layout on `/`, `/sign-in` and a signed-in page renders manifest link, apple-touch icon, `apple-mobile-web-app-title`; `theme-color` shape per `data-model.md` `Window color.Preference` (dark → one dark tag, light → one light tag, system/visitor → two media-scoped tags, `data-theme-color-dark/-light` on the first tag); existing `icon.svg`/`favicon.ico` links still present
- [X] T008 [P] [US1] Vitest case in `assets/test/theme.test.ts` (extend or create): `applyPreference` rewrites the `theme-color` tags to the three shapes using the `data-theme-color-*` values, with no hex literal in the source
- [X] T009 [P] [US1] Playwright `e2e/tests/app-manifest.spec.ts` (shell group): manifest fields and reachable icons; head tags on landing and sign-in; theme switch in the account menu rewrites `theme-color`; signed-out launch of `/practice` → `/sign-in?return_to=%2Fpractice` → after fake Google sign-in ends on `/practice`, and a plain sign-in still lands on `/plan` (FR-003, R-07)

### Implementation for User Story 1

- [X] T010 [US1] Create `lib/fretmonk_web/controllers/app_manifest_controller.ex` (`show/2`): JSON from `FretmonkWeb.AppManifest.manifest/0`, `application/manifest+json; charset=utf-8`, `cache-control: no-cache`
- [X] T011 [US1] Add `get "/manifest.webmanifest", AppManifestController, :show` in `lib/fretmonk_web/router.ex` inside a session-less scope with the `:crawler` pipeline style (no session, no CSRF, no cookie); extend the endpoint `no_cache_service_worker` plug in `lib/fretmonk_web/endpoint.ex` only if the controller header is not enough
- [X] T012 [US1] Edit `lib/fretmonk_web/components/layouts/root.html.heex`: add manifest link, apple-touch icon link, `apple-mobile-web-app-title`, and `theme-color` tags per `data-model.md` `Window color.Preference` using `Fretmonk.Accounts.theme/1` for the preference and `AppManifest.theme_colors/0` for values; keep `icon.svg`/`favicon.ico`; add the comment forbidding `static_changed?` reloads on `/practice` (R-06)
- [X] T013 [US1] Edit `assets/js/theme.ts`: `applyPreference(pref)` replaces `theme-color` tags in place (dark/light → one tag; system → two media-scoped tags) reading values from the first tag's `data-theme-color-dark/-light`
- [X] T014 [US1] Run T005–T008 (`mix test test/fretmonk_web/app_manifest_test.exs test/fretmonk_web/controllers/app_manifest_controller_test.exs test/fretmonk_web/app_head_test.exs`; `npm --prefix assets test -- theme`) and T009 (`npm --prefix e2e run test:only -- app-manifest`); also `npm --prefix e2e run test:only -- theme`; fix failures

**Checkpoint**: US1 independently testable; MVP.

---

## Phase 4: User Story 2 - Find and start the installation from the account menu (Priority: P1)

**Goal**: "Install app" entry between "Reminders" and "Export my data": starts the browser's prompt when offered, otherwise expands a three-step explanation; hidden when standalone or after `appinstalled`.

**Independent Test**: With `beforeinstallprompt` faked, the entry starts the prompt; without it, the entry expands the panel; with `display-mode: standalone` emulated it is hidden.

### Tests for User Story 2

- [X] T015 [P] [US2] Vitest `assets/test/install_app.test.ts`: modes hidden/prompt/manual per `data-model.md` `Install entry` state machine; `prompt()` used once and event dropped; `dismissed` → manual and entry stays (FR-008); `appinstalled` → hidden; standalone (`display-mode`, iOS `navigator.standalone`) → hidden; panel toggle and `aria-expanded`; collapse on menu close; `updated()`/`reconnected()` re-apply state; no push event, request or storage write (FR-019)
- [X] T016 [P] [US2] ExUnit `test/fretmonk_web/install_app_menu_test.exs`: `#account-install` sits after `#account-reminders-link` and before `#account-export-link`; `hidden` by default; button `#account-install-button` with `aria-expanded="false"` and `aria-controls`; panel `#account-install-help` with an ordered list of three steps and the other-browser sentence; texts present in PT and EN; no `phx-update="ignore"`
- [X] T017 [P] [US2] Playwright `e2e/tests/account-install-app.spec.ts` (account group): entry order; prompt mode via `page.addInitScript` faking `beforeinstallprompt` (prompt called once, entry hidden after `appinstalled`, still shown after dismissal); manual mode with keyboard (Enter/Space toggle, Escape closes menu and collapses panel, focus stays on button); hidden when `display-mode: standalone` is emulated (SC-004); language switch changes panel text; axe at 320 and 1440 wide in both themes and both languages (SC-009)

### Implementation for User Story 2

- [X] T018 [US2] Create `assets/js/install_app.ts`: module-load listeners for `beforeinstallprompt` (`preventDefault`, keep event) and `appinstalled`; standalone detection; `InstallApp` hook (`mounted`/`updated`/`reconnected` call `apply()`; button handler per mode; panel collapse when menu hides); state in module memory only (`data-model.md` `Install entry`)
- [X] T019 [US2] Edit `assets/js/app.ts`: import `install_app.ts` at module load and register `InstallApp` in the hooks map
- [X] T020 [US2] Edit `lib/fretmonk_web/components/account_menu.ex`: add the `#account-install` block from `contracts/ui-install-entry.md` between `#account-reminders-link` and `#account-export-link`, texts from `gettext("account.install.*")` (T003)
- [X] T021 [US2] Edit `assets/css/app.css`: `.account-install` and `.account-install-help` styles using only `--fm-*` tokens, 44-point target, no overflow at 320 wide, `@media (display-mode: standalone) { .account-install { display: none } }`
- [X] T022 [US2] Document the entry, its three states and the explanation panel as a variant in `docs/system-design/02-components.md` § 6.3 and in the account menu composition of `docs/system-design/06-screens.md` (FR-018, Principle VIII)
- [X] T023 [US2] Run `mix test test/fretmonk_web/install_app_menu_test.exs`, `npm --prefix assets test -- install_app`, `npm --prefix e2e run test:only -- account-install-app` and `npm --prefix e2e run test:only -- account-menu`; fix failures

**Checkpoint**: US2 independently testable (works without US1 icons).

---

## Phase 5: User Story 3 - Keep the screen on during practice (Priority: P2)

**Goal**: Wake lock held from the first started block until the summary or leaving `/practice`; renewed on return from background; silent when unsupported or refused; no timing impact.

**Independent Test**: With a faked `navigator.wakeLock`, the request appears when a block's timer starts, stays while paused, and is released on the summary and on leaving; a refusing fake leaves practice untouched.

### Tests for User Story 3

- [X] T024 [P] [US3] Vitest `assets/test/wake_lock.test.ts`: `want(true)` requests once (no duplicate while pending), `want(false)`/`destroy()` release and remove the `visibilitychange` listener, re-request on visible when wanted and no live sentinel, `release` event clears sentinel, missing API / rejection / throw swallowed with no console error (FR-011)
- [X] T025 [P] [US3] Vitest cases for `screenWakeWanted` in `assets/test/session.test.ts` (extend): false for no session, rest view, summary, untouched day; true when running, paused after start, between blocks, and when restored with `remainingMs` below duration or a completed block
- [X] T026 [P] [US3] Playwright `e2e/tests/practice-wake-lock.spec.ts` (practice group): fake `navigator.wakeLock` via `page.addInitScript`; not requested on page load or on `/plan`; requested on timer start; held while paused; re-requested on `visibilitychange`; released on summary and on leaving `/practice`; refusing fake → no banner, no disabled control (SC-006)

### Implementation for User Story 3

- [X] T027 [P] [US3] Create `assets/js/practice/wake_lock.ts` exporting `ScreenWake` (`constructor(deps?)`, `want(on)`, `destroy()`) per `contracts/screen-wake-and-updates.md` and `data-model.md` `Screen-on request`; uses `navigator.wakeLock.request("screen")` only
- [X] T028 [P] [US3] Add pure `screenWakeWanted(session, running)` to `assets/js/practice/session.ts` per the contract (`viewOf(session) === "session" && (running || started)`)
- [X] T029 [US3] Edit `assets/js/practice/engine.ts`: own one `ScreenWake`; after each state change already rendered call `wake.want(screenWakeWanted(session, timerRunning))`; `want(false)` for no session/loading; `wake.destroy()` in `destroy()` and on `pagehide`; never call it from the metronome scheduler, timer tick or outbox (FR-012)
- [X] T030 [US3] Run `npm --prefix assets test -- wake_lock session`, `npm --prefix e2e run test:only -- practice-wake-lock` and `npm --prefix e2e run test:only -- practice-metronome-timing` (SC-008, fake wake lock active); fix failures

**Checkpoint**: US3 independently testable.

---

## Phase 6: User Story 4 - Stay up to date without interruption (Priority: P2)

**Goal**: A release during a session never reloads or interrupts it; the new version is used at the next full load.

**Independent Test**: Start a block, simulate a socket drop/restore and a new service worker; timer keeps running with no reload or banner; reload shows the new worker.

### Tests for User Story 4

- [X] T031 [P] [US4] Playwright `e2e/tests/practice-release.spec.ts` (practice group): session running; force a LiveView disconnect/reconnect and register an updated worker; assert no navigation/reload event, no banner/prompt, timer, metronome, recorder and outbox state preserved; after a full reload the new worker is active (SC-007)

### Implementation for User Story 4

- [X] T032 [US4] Edit `assets/js/sw.ts`: remove `clients.claim()`, keep `skipWaiting()`, bump cache to `fm-offline-v2` (old cache removed on activation); fetch handler unchanged
- [X] T033 [US4] Verify `assets/js/app.ts` adds no `controllerchange`, `updatefound` or version-check reload, and that no LiveView calls `static_changed?/1` (`grep -rn "static_changed" lib assets/js`); fix if found (R-06)
- [X] T034 [US4] Run `npm --prefix e2e run test:only -- practice-release` and `npm --prefix e2e run test:only -- offline system-states-offline` (offline notice unchanged, FR-016); fix failures

**Checkpoint**: all stories independently functional.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [X] T035 Run `npm --prefix e2e run check:groups` to confirm each new spec runs in exactly one project and group (`account-install-app` → account, `practice-wake-lock` and `practice-release` → practice, `app-manifest` → shell); add a project to `e2e/groups.json` only if a spec is unassigned
- [X] T036 [P] Verify quickstart scenarios 1–2 locally with `mix phx.server` (manifest, icons, head tags) and record any gap
- [X] T037 Run `mix precommit` and fix every pending issue
- [X] T038 Run `scripts/check.sh fast` (final gate; never the full browser suite in this session) and fix failures

---

## Dependencies & Execution Order

### Phase dependencies

- Setup (T001–T003): T002 needs T001; T003 independent.
- Foundational (T004): independent of Setup except the icon files referenced by T005; blocks US1.
- US1 (needs T002, T004) · US2 (needs T003 only; independent of US1) · US3 (independent) · US4 (independent; T012's `static_changed?` comment is in US1 but not required).
- Polish needs the stories chosen for the release.

### Within a story

Tests (written first, expected failing) → implementation → run task. In US1: T010 → T011; T012 and T013 independent files; T014 last. In US2: T018 → T019; T020, T021 independent; T022 after T020. In US3: T027 and T028 first, then T029.

### Story order

US1 (P1) → US2 (P1) → US3 (P2) → US4 (P2); after Foundational they can run in parallel by different people.

## Parallel Examples

- **Setup**: T003 beside T001/T002.
- **US1 tests**: T005, T006, T007, T008, T009 together (separate files).
- **US2**: T015, T016, T017 together; then T020 beside T018 and T021.
- **US3**: T024, T025, T026 together; T027 beside T028.
- **Across stories**: US2 (T015–T023), US3 (T024–T030) and US4 (T031–T034) touch disjoint files except `assets/js/app.ts` (T019 only) and can proceed concurrently.

## Implementation Strategy

- **MVP**: Setup + Foundational + US1 (installable app with correct icon, name, window color, `/practice` launch). Stop and validate with quickstart scenarios 1, 2, 5.
- **Increment 2**: US2 (in-product entry; most people never find the browser command, so ship it with MVP when possible).
- **Increment 3**: US3 (screen on), then US4 (service worker release safety; small, but ship before wide promotion of installation).
- Final: Polish, `mix precommit`, `scripts/check.sh fast`; CI runs the full browser suite when the `e2e` label is added.

### Pre-merge manual verification

Not checkbox tasks; the operator performs them before merging (quickstart.md "Pre-merge manual verification"). Record results in `docs/operations/` with the wave's production check.

- Install on Android Chrome, desktop Chrome/Edge and iPhone/iPad Safari ("Add to Home Screen"): check icon (maskable crop on Android), name, standalone window, landing on today's practice, and status-bar color in Dark and Light
- On a real tablet, a 60-minute practice session with the screen never dimming; dimming resumes within 5 s after the summary; with battery saver on, practice is unaffected
- Compare the account menu with its new install entry and explanation panel against the top bar of `docs/system-design/screens/plan.png` (components 02 §6.3) at 1440 points wide, and check it at 320 points wide, in both themes and both languages (Principle VIII)
