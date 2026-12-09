---

description: "Task list for the public landing page (feature 017-landing-page)"
---

# Tasks: Public Landing Page

**Input**: Design documents from `/specs/017-landing-page/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 – R-13), data-model.md, contracts/routes.md, contracts/ui-landing.md, contracts/catalog-keys.md, quickstart.md

**Tests**: INCLUDED. plan.md (Technical Context → Testing) and research R-12 require ExUnit, Vitest and Playwright coverage of every user story; the constitution's quality gates demand automated tests for routing/rendering changes.

**Organization**: Grouped by user story. US1 and US2 are both P1 and touch the same route (`/`); they should land in the same change, because after US1 swaps `/` to the landing page, the existing producers still pointing at `/` as sign-in are repointed in US2.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1 – US4 from spec.md
- Paths are relative to the repository root (single Phoenix project; client code in `assets/`, browser tests in `e2e/`)

---

## Phase 1: Setup

**Purpose**: Confirm a green baseline before touching routing.

- [X] T001 Start the database with `docker compose up -d --wait db`, run `mix setup` and `npm --prefix assets ci && npm --prefix e2e ci`, then confirm `mix test`, `npm --prefix assets test` and `scripts/check.sh` pass on the untouched branch (record any pre-existing failure in the PR description, do not fix unrelated ones)

---

## Phase 2: Foundational (blocking prerequisites)

**Purpose**: Tokens, catalog ids and the `/sign-in` route that every story builds on.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T002 [P] Add `color.bg.band` (dark `#181922`, light `#e9e9f1`) and `color.bg.surface-tint` (dark `#1f2030`, light `#eef0fb`) to `docs/system-design/tokens.json` and `docs/system-design/tokens.light.json`, per data-model.md § 4 and research R-07
- [X] T003 Add `--gr-color-bg-band` and `--gr-color-bg-surface-tint` to the dark, light-media and light-forced theme blocks of `docs/system-design/tokens.css`, then copy it byte-for-byte to `assets/css/tokens.css` (depends on T002)
- [X] T004 [P] Add a contrast test in `test/guitar_ritual_web/design_tokens_test.exs` asserting `text.primary`, `text.secondary` and `text.tertiary` reach ≥ 4.5:1 on `color.bg.band` and `color.bg.surface-tint` in both themes, and that the two token files and both `tokens.css` copies agree (depends on T003)
- [X] T005 [P] Add every `landing.*` Gettext id and `page_title.landing` from contracts/catalog-keys.md §§ 1–8 (pt_BR and en values, interim copy where marked) to `priv/gettext/default.pot`, `priv/gettext/pt_BR/LC_MESSAGES/default.po` and `priv/gettext/en/LC_MESSAGES/default.po`; do not edit `docs/system-design/strings.*.json`; confirm `mix gettext.extract --check-up-to-date` is clean
- [X] T006 [P] Extend `test/guitar_ritual_web/catalog_test.exs` so every `landing.*` id has non-empty pt_BR and en msgstrs, matches `^[a-z0-9_]+(\.[a-z0-9_]+)+$`, contains no `!`, and the interim values equal contracts/catalog-keys.md (depends on T005)
- [X] T007 Add `GET "/sign-in"` → `PageController.sign_in` behind `:redirect_if_authenticated` in `lib/guitar_ritual_web/router.ex` (keeping `GET "/"` → `sign_in` for now so the app stays working); extend `test/guitar_ritual_web/controllers/page_controller_test.exs` with: signed out `/sign-in` → 200 sign-in screen with the `cross-origin-opener-policy: same-origin-allow-popups` header, signed in → 302 `/plan` (contracts/routes.md § 1–2)
- [X] T008 [P] Add `/sign-in` to the excluded destinations in `lib/guitar_ritual_web/return_to.ex` (`excluded?/1`, with/without trailing slash, percent-encoded or not) and in `isSafeInternalPath` in `assets/js/sign_in.ts`; add one case per entry in `test/guitar_ritual_web/return_to_test.exs` (`sanitize("/sign-in")` and `("/sign-in?x=1")` → `nil`) and in `assets/test/sign_in.test.ts` (contracts/routes.md § 3)

**Checkpoint**: Tokens, catalog and `/sign-in` exist; user stories can begin.

---

## Phase 3: User Story 1 - A new visitor understands the product before signing in (Priority: P1) 🎯 MVP

**Goal**: Signed-out `/` renders the landing page with all sections in order, shipped features only, one primary button per view.

**Independent Test**: Open `/` signed out; verify section order, 3 cards, 4 facts, 3 steps, 4 closed questions, one gradient word, no forbidden terms, `#landing-start-free` and `#landing-demo-toggle` server-rendered `hidden`; scroll and confirm at most one primary button is in view.

### Tests for User Story 1

- [X] T009 [P] [US1] Create `test/guitar_ritual_web/landing_test.exs` for contracts/ui-landing.md § 1–5: section ids in order with no `#plans`; exactly 1 `h1` and one `.landing-gradient-word` with text `ritual` inside it; 3 `#landing-feature-cards > li`; 4 `.landing-fact` values `R$ 0`, `3`, `0`, `1`; `ol#landing-steps` with 3 items; 4 `details.landing-question` without `open`; every CTA except `#landing-see-how` (→ `#how`) has `href="/sign-in"`; `#landing-nav` has the catalog label and links `#features`, `#how`, `#faq`; `#landing-demo` has `role="img"` and `aria-label`, its frame has `inert` and `aria-hidden`; no focusable element, `audio`, `video` or `iframe` inside the frame; `#landing-start-free` and `#landing-demo-toggle` carry `hidden`; footer has only terms and privacy links; no forbidden term (catalog-keys § 9) in the pt_BR and en renders; no testimonial, rating or user-count markup
- [X] T010 [P] [US1] Update `test/guitar_ritual_web/catalog_coverage_test.exs` (`landing: "/"`, `sign_in: "/sign-in"`; locale `xx` coverage for both), `test/guitar_ritual_web/public_pages_test.exs` (no `landing` / `landing-*` class on sign-in, terms, privacy, offline, 404, 500) and `test/guitar_ritual_web/theme_pages_test.exs` (`<html>` of `/` and `/sign-in` has no `data-theme`)
- [X] T011 [P] [US1] Update `test/guitar_ritual_web/stylesheet_tokens_test.exs` so the new `landing` `@tokens-only` block is checked for color literals and raw units, and every landing selector in `assets/css/app.css` is `.landing`-scoped (research R-06)

### Implementation for User Story 1

- [X] T012 [P] [US1] Create `lib/guitar_ritual_web/components/landing_components.ex` (one module) with function components `fact/1`, `feature_card/1`, `step/1`, `question/1`, `demo_frame/1`, the three card illustrations and `hero_title/1`, rendering fixed sample data from data-model.md § 6 with `landing.*` Gettext ids and the DOM ids/classes of contracts/ui-landing.md §§ 4–5; reuse the product's `practice-block-item`, `practice-timer-card`, `metronome-*` and category classes; illustrations and demo frame `aria-hidden` and `inert`
- [X] T013 [P] [US1] Add `landing/1` to `lib/guitar_ritual_web/components/layouts.ex`: `<body class="landing">` content with sticky `header#landing-top-bar` (lockup via `ShellComponents.brand_lockup`, `nav#landing-nav`, `#landing-sign-in`, `#landing-start-free` with `hidden`), `main#main`, and `footer#landing-footer` (lockup, `/terms`, `/privacy`, no language switch) per contracts/ui-landing.md § 1
- [X] T014 [US1] Create `lib/guitar_ritual_web/controllers/page_html/landing.html.heex` with sections in order (hero with `#landing-hero-cta`, `#landing-see-how` → `#how`; demo section with the hidden `#landing-demo-toggle` carrying `data-label-pause`/`data-label-resume`; facts; `#features` cards `#landing-card-plan`/`-tools`/`-video`; `#how` ordered steps; `#faq` four `details` `#landing-q-free`/`-install`/`-google`/`-upload`; `#landing-closing` with `ShellComponents.pick_symbol` size 56 and `#landing-closing-cta`), and import `LandingComponents` plus the hero-title sentinel split in `lib/guitar_ritual_web/controllers/page_html.ex` (depends on T012, T013)
- [X] T015 [US1] Add `landing/2` to `lib/guitar_ritual_web/controllers/page_controller.ex` rendering `:landing` in `Layouts.landing` with `page_title.landing` and no restricted notice, and switch `GET "/"` to `PageController.landing` (still behind `:redirect_if_authenticated`) in `lib/guitar_ritual_web/router.ex` (depends on T014)
- [X] T016 [US1] Add the landing styles to `assets/css/app.css`: an `@tokens-only begin landing … end landing` block (colors from tokens or `color-mix()` of tokens only, no raw units) plus a commented literal block for the lengths and effects of contracts/ui-landing.md § 6 (clamp type, radii 20/28, 104 px fret lines, glow shadows, widths 1240/1120/880/640, outlined CSS-counter numerals), all selectors under `.landing`/`.landing-*`, `backdrop-filter` behind `@supports`, `scroll-margin-top` on sections, visible focus and 44 px targets; keep the Tailwind v4 import header unchanged (depends on T003, T014)
- [X] T017 [US1] Add `e2e/tests/landing.spec.ts` for US1: section order, sticky bar stays at the top while scrolling, at several scroll positions at most one `.primary-button` intersects the viewport and on first load only `#landing-hero-cta`, questions open/close by keyboard, anchors scroll to `#features`, `#how`, `#faq` without leaving the page; update `e2e/support/screens.ts` so `/` is "landing" and `/sign-in` is "sign-in" (depends on T015, T016)

**Checkpoint**: `/` shows the full landing page signed out; US1 independently verifiable (without script the page is fully readable).

---

## Phase 4: User Story 2 - Signed-in users go straight to their plan; every call to action leads to sign-in (Priority: P1)

**Goal**: Signed-in `/` → `/plan`; every redirect, sign-out and CTA targets `/sign-in`; old `/?return_to=…` links forwarded.

**Independent Test**: Visit `/` signed in and out, activate each CTA, open `/plan` signed out, sign out, open `/?return_to=/practice`.

### Tests for User Story 2

- [X] T018 [P] [US2] Extend `test/guitar_ritual_web/controllers/page_controller_test.exs`: signed out `/` → 200 with `#landing-hero`; signed in → 302 `/plan`; revoked/expired token → 200 landing, no restricted notice, token dropped from the session; `/?return_to=/practice` → 302 `/sign-in?return_to=%2Fpractice`; `return_to` of `https://evil.example`, `/sign-in` or `/` → 302 `/sign-in`; `/?outcome=failed` → 200 landing (contracts/routes.md § 2)
- [X] T019 [P] [US2] Update `test/guitar_ritual_web/live/user_auth_test.exs`, `test/guitar_ritual_web/controllers/session_controller_test.exs` and `test/guitar_ritual_web/controllers/auth_controller_test.exs`: restricted and session-expiry redirects go to `/sign-in?return_to=…` with the notice rendered on `/sign-in`, `DELETE /sign-out` → `/sign-in` with no flash, popup continue href `/sign-in?outcome=canceled|failed`
- [X] T020 [P] [US2] Update the Vitest specs `assets/test/sign_in.test.ts` (popup fallback navigates to `/sign-in?outcome=…`) and `assets/test/practice_engine.test.ts` (`#practice-sign-in-link` href is `/sign-in`)

### Implementation for User Story 2

- [X] T021 [US2] In `lib/guitar_ritual_web/controllers/page_controller.ex` make `landing/2` forward a signed-out request carrying `return_to` to `/sign-in?return_to=<ReturnTo.sanitize/1 result>` (bare `/sign-in` when unsafe), and ignore `outcome`; never display the value (plan headless assumptions; depends on T015)
- [X] T022 [P] [US2] Repoint `UserAuth.sign_in_path/1` and `UserAuth.log_out_user/1` to `/sign-in` in `lib/guitar_ritual_web/user_auth.ex` (restricted-area gate, LiveView `on_mount`/revalidate, sign-out; sign-out sets no flash)
- [X] T023 [P] [US2] Repoint `AuthHTML.continue_href/2` in `lib/guitar_ritual_web/controllers/auth_html.ex` to `/sign-in?outcome=…`, the popup fallback in `assets/js/sign_in.ts` to `/sign-in?outcome=${outcome}`, and the `#practice-sign-in-link` href in `assets/js/practice/engine.ts` to `/sign-in`
- [X] T024 [P] [US2] Update existing Playwright specs and helpers that opened `/` as the sign-in screen to `/sign-in`: `e2e/tests/{restricted,session-expiry,sign-in,sign-in-screen,sign-in-failures,google-sign-in,a11y,layout,theme,theme-preference,keyboard,shell,states,offline}.spec.ts`, `e2e/support/auth.ts`; sweeps list `/` as "landing" (depends on T017)
- [X] T025 [US2] Extend `e2e/tests/landing.spec.ts` for US2: each CTA (`#landing-sign-in`, `#landing-start-free` when revealed, `#landing-hero-cta`, `#landing-closing-cta`) reaches `/sign-in` in one step; Start free appears only between the hero and the closing call; signed-in `/` lands on `/plan`; `/?return_to=/practice` → `/sign-in?return_to=%2Fpractice`; sign-out lands on `/sign-in` without the notice (depends on T021, T022, T029)

**Checkpoint**: US1 + US2 working; the whole existing suite passes with `/sign-in` as the sign-in address.

---

## Phase 5: User Story 3 - The demo shows the practice screen in motion and can be paused (Priority: P2)

**Goal**: Silent animated demo (timer 07:42 countdown, 104 bpm beat) with Pause/Resume toggle and the "Start free" visibility rule.

**Independent Test**: Load the page, watch timer and beat move, press "Pause demo", verify both stop; reload with reduced motion and verify it starts paused.

### Tests for User Story 3

- [X] T026 [P] [US3] Create `assets/test/landing.test.ts`: 07:42 → 07:41 after 1000 ms of `advance`; `formatTimer` rounds up (`ceil(remainingMs / 1000)`); beat advances every ≈ 577 ms through 1–4 and wraps; `beatElapsedMs` stays within 0 ≤ x < BEAT_MS after any `advance` (including a single `dt` spanning several beats) and carries the remainder; 00:00 wraps to 07:42; paused ignores `advance`; toggle flips `aria-pressed` and label; hidden-then-visible does not count hidden time; reduced motion at load starts paused on 07:42 and beat 1; no `AudioContext` constructed and no import from `assets/js/practice/`; fake `IntersectionObserver` hides Start free while the hero or closing CTA intersects and shows it otherwise; no-op when `#landing-demo` is absent
- [X] T027 [P] [US3] Create `e2e/tests/landing-demo.spec.ts`: timer text changes and `data-current` moves between beats; after "Pause demo" neither changes for 2 s, the button reads "Retomar demonstração" with `aria-pressed="true"`; resume continues from the paused values; `reducedMotion: "reduce"` starts paused on 07:42 and beat 1; an init-script spy confirms no `AudioContext` is created (SC-004)

### Implementation for User Story 3

- [X] T028 [US3] Create `assets/js/landing.ts` with pure `advance(state, dt)` and `formatTimer(ms)` implementing the DemoState machine of data-model.md (constants `TIMER_START_MS` 462000, `BPM` 104, `BEATS` 4; invariants per data-model.md `DemoState.remainingMs`, `DemoState.beat`, and `DemoState.beatElapsedMs` (0 ≤ beatElapsedMs < BEAT_MS, carrying the remainder after each beat increment)), a `requestAnimationFrame` driver that resets its timestamp on visibility return, reduced-motion read once at load, toggle wiring on `#landing-demo-toggle` (reveal it, `aria-pressed`, labels from `data-label-pause`/`data-label-resume`), and DOM updates to `#landing-demo-timer` and `#landing-demo-beat-1…4` (`data-current`); no storage, no audio, no practice imports
- [X] T029 [US3] In `assets/js/landing.ts` add the `IntersectionObserver` controller that shows `#landing-start-free` (removing `hidden`) only when neither `#landing-hero-cta` nor `#landing-closing-cta` intersects the viewport below the sticky bar (data-model.md § 3), and call `initLanding()` from `assets/js/app.ts` (no-op on pages without `#landing-demo`) (depends on T028)
- [X] T030 [US3] Add the demo-specific landing CSS to `assets/css/app.css`: `[data-current]` beat glow, frame glow shadow, and `scroll-behavior: smooth` on `.landing` disabled under `prefers-reduced-motion: reduce` (research R-05) (depends on T016)

**Checkpoint**: Demo animates, pauses and resumes; Start free follows the single-primary rule.

---

## Phase 6: User Story 4 - The page works on a phone (Priority: P2)

**Goal**: 320–1920 px with no sideways scroll; nav links hidden below 900 px.

**Independent Test**: Render at 320, 360, 768, 1280, 1920 and 200 % text zoom; check overflow.

### Tests for User Story 4

- [X] T031 [P] [US4] Create `e2e/tests/landing-layout.spec.ts`: `expectLayoutSound` from `e2e/support/layout.ts` at 320, 360, 768, 1280, 1920 and 200 % text zoom; at 360 `#landing-nav` is hidden while the lockup and `#landing-sign-in` are visible and `#landing-hero-cta` is reachable

### Implementation for User Story 4

- [X] T032 [US4] Add the responsive rules of contracts/ui-landing.md § 7 to the landing literal block in `assets/css/app.css`: auto-fit grids that collapse to one column, facts 4 → 2 → 1, demo panels stacking list → timer → metronome and scaling down, `#landing-nav` `display: none` below 900 px, fluid headline minimum 40 px, text wrapping for 200 % zoom; fix any overflow found by T031 (depends on T016, T031)

**Checkpoint**: All five widths pass without horizontal scroll.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [X] T033 [P] Create `e2e/tests/landing-a11y.spec.ts`: axe zero AA violations in dark and light, JavaScript enabled and disabled; Tab reaches every link/button with visible focus; demo exposed as one `img`; with JS disabled the toggle and Start free are absent and questions still toggle; at least one run per scroll position confirming a single primary button in view
- [X] T034 [P] Create `e2e/tests/landing-isolation.spec.ts` (FR-013): on sign-in, terms, privacy, offline, 404, 500, plan, exercises, exercise editor and practice, no `landing-` class, no 20/28 px radius, no text-clip gradient and no glow shadow
- [X] T035 [P] Update `docs/system-design/06-screens.md`: landing row built at `/`, sign-in at `/sign-in`, new tokens noted
- [X] T036 Run `mix gettext.extract --merge` and confirm no drift, then run `mix precommit` and `scripts/check.sh`, fixing any pending issue (format, warnings-as-errors, ExUnit, tsc, Vitest, Playwright)
- [X] T037 Walk through quickstart.md §§ 1–5 (automated checks only; § 6 manual run is covered by T025's Playwright assertions) and confirm every expected outcome; confirm `git status` shows no migration and no new dependency

### Pre-merge manual verification

Operator checks (not tasks; record results in the PR description):

- Designer's visual review against `docs/system-design/screens/source/Landing.dc.html` at 1440 px, and of the undesigned 320/360 px and light-theme layouts
- Screen-reader walkthrough (VoiceOver or NVDA): landmarks, heading outline, demo announced as one image, toggle state announced, questions operable
- SC-003 first-screen comprehension check with one person who has not seen the product

---

## Dependencies & Execution Order

- **Phase 1 → Phase 2 → stories → Polish.** Phase 2 blocks everything.
- **US1 (P1)** after Phase 2. **US2 (P1)** after Phase 2; T021 needs US1's T015, T024 needs T017. Ship US1 + US2 together.
- **US3 (P2)** after US1 (needs the demo markup and CSS: T014, T016); T025 needs T029 for the Start-free assertion.
- **US4 (P2)** after US1 (T016).
- Within a story: tests, then components/layout, then template, controller/route, CSS, e2e.
- Same-file serialization: `assets/css/app.css` (T016 → T030 → T032), `landing.ts` (T028 → T029), `page_controller.ex` (T015 → T021), `router.ex` (T007 → T015), `assets/js/sign_in.ts` (T008 → T023).

## Parallel Examples

```text
Phase 2:  T002 | T005 | T008          then  T003, T004 | T006
US1:      T009 | T010 | T011 | T012 | T013   then T014 → T015 → T016 → T017
US2:      T018 | T019 | T020 | T022 | T023   (T021 after T015)
US3:      T026 | T027 (tests)   then T028 → T029, T030
Polish:   T033 | T034 | T035
```

## Implementation Strategy

**MVP**: Phase 1–2, US1 and US2 together (a landing page whose CTAs all reach a working `/sign-in`). Validate with `mix test` and `landing.spec.ts`, then add US3 (demo) and US4 (phone layout), then Polish. Commit after each task or logical group; stop at each checkpoint to validate.

## T001 baseline notes (pre-existing failures on the untouched branch, for the PR description)

- `mix test`, `mix format --check-formatted`, `mix compile --warnings-as-errors`, `gettext.extract --check-up-to-date`, `npm --prefix assets run typecheck`: pass. Vitest: 660/660 tests pass, but one unhandled error (`document is not defined` from `test/practice_material.test.ts`, after teardown) makes `npm --prefix assets test` exit non-zero, so `scripts/check.sh` stops there.
- `npm --prefix e2e test`: 664 passed, 2 failed (`layout.spec.ts:139` system states at 320px pt-BR horizontal scroll; `system-states-offline.spec.ts:42` pending count), 3 skipped, 21 did not run.
- Port 4000 is held in this environment, so `mix setup` was run with `PORT=4010`.
