# Implementation Plan: Loading, Saving and Offline States

**Branch**: `feature/012-system-states` (feature id `012-system-states`; breakdown `008-design-system/003-system-states`) | **Date**: 2026-12-08 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/012-system-states/spec.md`

## Summary

Give every screen built so far the same set of system states from the design's "States" board:
a **delayed skeleton** and a **load-failure block** with "Try again" (exercise list, plan, practice
session); a **one-line save indicator** (Saving… / Saved for 3 s / Not saved + Try again) for the
plan's automatic saving, the exercise editor and the tempo log; a neutral **offline banner** below
the top bar with per-screen text and a "N entries waiting to sync" tag; a dashed **pending form**
for items not yet on the server; and a **video-unavailable** box with a specific reason and
"Open on YouTube". Presentation only: what works offline and how facts are queued and resent stay
exactly as built in wave 001-mvp (FR-015).

**Approach** (decisions in [research.md](./research.md)):

- **Shared client state modules** in a new `assets/js/states/`: `save_indicator.ts` (R-01; the
  011 theme indicator's look extracted and reused), `load_state.ts` + `skeleton.ts` (R-07;
  `SKELETON_DELAY_MS = 300`, `LOAD_TIMEOUT_MS = 10_000`), `connection.ts` (R-05; replaces
  `offline_indicator.ts` with the same detection, plus a pending-count registry).
- **Save hosts**: the plan's `SyncQueue` gains an observation callback `onActivity` and a public
  `retryNow()` (R-02); the exercise editor's hook drives its indicator from a new server push
  `exercise:save_result` and a 10 s timeout (R-03); the outbox emits observation-only
  `sending`/`outcome` events for the tempo log (R-04). "Not saved" only while the browser is
  online; offline changes take the pending form and are counted in the banner.
- **Banner** moves out of the root layout into `Layouts.frame/1` and `Layouts.public/1`, right
  after the top bar, with `data-offline-context` from `current_destination` (R-05).
- **Pending form**: `data-pending="true"` → 2-point dashed `border.neutral-emphasis` + "not saved
  yet" on plan blocks/days, practice rows, tempo tokens; the five other dashed rules in `app.css`
  become solid (R-06).
- **Loads**: `ExercisesLive` rescues DB failures into an in-place failure block, pushes
  `exercises:loaded` and handles `retry_load`; `PlanLive.load` gains a `retry` reply; the plan and
  practice hooks wrap their `load` in `LoadState` (R-07).
- **Video**: `Failure` becomes `offline | removed | embedding | load` from the IFrame API error
  code and `navigator.onLine`; failure box with icon, title, reason, link via existing `watchUrl`
  (R-08).
- **Texts**: new client catalog and Gettext keys in pt-BR and en, obsolete ones removed (R-09).

**Headless assumptions** (no human to ask; each records the rejected alternative):

- *"Refusal" in "server error, refusal or no reply"*: a `retry` reply and a rejected push are
  refusals → Not saved. Validation refusals (`invalid`, `full`, `gone`, `unavailable`; editor
  changeset errors and conflicts) keep their existing specific messages and clear the indicator.
  Rejected: "Not saved … Try again" for them (a retry that can never succeed, against FR-016).
- *Automatic retries stay*: the plan queue and the outbox keep their back-off; "Not saved" shows on
  the first online failure and "Try again" skips the wait. Practice-session load keeps its
  automatic back-off behind the failure block. Rejected: removing automatic retries (changes
  resend behavior, FR-015).
- *Pending form appears only once a change is actually unconfirmed* (after a failure, while
  disconnected/offline, or restored after reload), not for the few milliseconds of a normal
  save. Rejected: dashing every item on each keystroke (flicker; "dashed means not on the server
  yet", not "being sent").
- *Waiting count is per signed-in owner* (outbox records of that owner + the plan queue on the
  plan screen). Rejected: counting other accounts' records left on a shared device (not "your"
  entries).
- *Practice header marker `#practice-sync`* is kept only while online (restyled as the outline tag
  with `offline.pending`) and hidden while the banner shows the same count. Rejected: two counters
  on screen at once.
- *Editor "View exercises" link*: the code has no such link; the existing `#back-to-list` link
  stays. Rejected: adding a new link (out of scope).
- *Skeleton row counts*: 6 rows for the exercise list, 7 for the plan (one per day), one card for
  the session. Rejected: measuring the previous result count (no shape changes when results
  vary; simpler).

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; HEEx templates; TypeScript ~5.9 bundled by esbuild (LiveView hooks in `assets/js/`); CSS via the Tailwind v4 CLI with `@import "tailwindcss" source(none)` kept; Node 24.23.0 for Vitest and Playwright. All versions pinned in `mise.toml` / `config/config.exs` / lockfiles (unchanged).

**Primary Dependencies**: Existing only — Phoenix ~> 1.8, Phoenix LiveView ~> 1.1 (`push_event/3`, hook `handleEvent`/`pushEvent`, `phx-update="ignore"`, `reconnected()`), Ecto SQL + Postgrex (only rescued errors), Gettext; Oban and Req untouched. Client: phoenix_live_view JS, happy-dom + Vitest for unit tests. No new Hex or npm package (R-13).

**Storage**: No schema change, no migration. PostgreSQL 18 as the Docker Compose service `db` (`compose.yaml`, `localhost:5432`, `pg_isready` healthcheck so `docker compose up --wait` returns only when it accepts connections; `psql`/`pg_dump`/`pg_restore` via `docker compose exec db`) is used as before. Existing device storage is observed, not changed: IndexedDB practice outbox, in-memory plan `SyncQueue` ([data-model.md](./data-model.md)).

**Testing**: ExUnit against compose `db` (exercise list failure/retry + `exercises:loaded`, editor `exercise:save_result`, plan `load` `retry`, banner placement/context in both layouts, state components, stylesheet dashed/reduced-motion rules, catalogs); Vitest for `states/*`, `SyncQueue`, plan board, outbox, engine, tempo log, editor and list hooks, clip model/view, theme; Playwright 1.65.2 (`@playwright/test` pinned to `1.65.2`, the version in `.autonomous.toml`) + `@axe-core/playwright`: new `system-states-save`, `system-states-offline`, `system-states-load` specs and updated `offline`, `practice-tempo-offline`, `plan-resilience`, `exercises-resilience`, `practice-clips-failures`, `a11y`, `layout`, `motion` specs. Entry points `scripts/check.sh` and `mix precommit` ([quickstart.md](./quickstart.md)).

**Target Platform**: Same as 001–011 — Linux container (`mix release`) on one node + managed PostgreSQL; current desktop, tablet and phone browsers 320–1920 wide (all support `navigator.onLine` events, `aria-busy`, `role="alert"`, `prefers-reduced-motion`).

**Project Type**: Web application — single Phoenix/LiveView project at the repository root; client modules in `assets/js/`, styles in `assets/css/`, browser tests in `e2e/`.

**Performance Goals**: Skeleton visible by 300 ms + one frame for slow loads and never for loads under 300 ms (SC-002); banner shown/hidden within 1 s of the connection change — event-driven, effectively immediate (SC-004); indicator updates in the same task as the reply; no added server work beyond one `push_event` per load/save.

**Constraints**: FR-015 — no change to what works offline, queue order, back-off, idempotency or resend; no frame of blank area on load failure; "Saved" exactly 3 s; Not saved persists; nothing typed discarded; dashed borders only for pending items; WCAG 2.x AA, 44-point targets, keyboard operation, reduced motion, 320–1920 (Principle V); no inline `<script>`, only the `app.js`/`app.css` bundles; `tokens.css` stays byte-identical to the design file; every string from Gettext / the client catalog in PT and EN; the existing 001–011 suites keep passing (updated where they assert the replaced markers/texts).

**Scale/Scope**: Constitution target (1 node, ≤ 1,000 users, 100 concurrent) — unaffected. This feature: 4 new TS modules + 1 new hook module, changes to 8 TS modules, 1 new component module, changes to 2 layouts + root layout, 4 LiveViews, `FaultInjection`, `TestSupportController`, router (2 test-only routes); ~25 client catalog keys and ~4 Gettext ids × 2 locales; `app.css` additions (skeleton, failure, indicator, banner, pending, clip failure) and 5 rule changes; ~6 updated ExUnit files + 1 new; ~10 Vitest files; 3 new + 8 updated Playwright specs.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.3.0. Evaluated before research and re-evaluated after Phase 1 design; result
unchanged: **PASS**, no violations (Complexity Tracking empty).

- [x] **I. Practice never stalls** — The session keeps running offline exactly as before; the banner names timer and metronome as working; outbox and plan queue logic are untouched (observation-only events); load failures show a sentence and "Try again" without error codes, and practice keeps its automatic load retry.
- [x] **II. Durable data on the server, timing and audio on the device** — No new data or endpoint; all states are computed on the device from existing replies; the only server additions are a load rescue, a `retry_load` event and a `push_event` per save/load, all scoped to the signed-in user's own data through the existing `current_scope` calls.
- [x] **III. Timing and audio accuracy** — N/A for new limits: the metronome, timer and clip timing code are not changed; the only change in the clip player is the failure box content and the failure classification, which runs after playback has already failed; existing timing specs (`practice-metronome-timing`, `practice-timer`, clip specs) stay in the gate.
- [x] **IV. Privacy and untrusted content** — No new data collected or sent; banner and indicators show only counts and catalog text; the YouTube link is built by the existing `watchUrl` from the validated 11-character id (plain `href`, `rel="noopener noreferrer"`); no content of notes/exercises/plans enters logs or events.
- [x] **V. Accessible and bilingual by construction** — Polite status regions for Saving…/Saved/banner, `role="alert"` for Not saved, busy regions with names and hidden skeleton shapes, icons + words for every state (no color alone), 44-point Try again/link targets, reduced-motion static spinner, 320–1920 wrapping, all strings in pt-BR/en catalogs with plurals; axe in dark and light ([contracts/ui-states.md](./contracts/ui-states.md) § 7).
- [x] **VI. Agnostic specs, technical decisions in the plan; simplest solution** — spec.md stays technology-free; the design reuses the 011 indicator, the existing detection, queues and seams; three small client modules and one component module, no new dependency, table, service or live session.
- [x] **VII. Autonomous development by default** — Built by the autonomous pipeline; every acceptance scenario maps to an ExUnit, Vitest or Playwright check ([quickstart.md](./quickstart.md) § 4); the three human-only checks are listed for `### Pre-merge manual verification`.
- [x] **Technology Stack** — Elixir + Phoenix, PostgreSQL, LiveView for the exercise screens, TypeScript hooks with `phx-update="ignore"` and `disconnected`/`reconnected` for plan and practice, IndexedDB outbox unchanged, YouTube IFrame API error codes, Gettext + client catalog; Oban and OAuth untouched; no deviation, no amendment.
- [x] **Repository language** — All artifacts of this feature are en-US; Portuguese appears only as catalog values and test expectations.
- [x] **Quality gates: automated tests** — Server logic changes (list rescue/retry, editor result event, plan load rescue, test seams) have ExUnit tests; the practice engine, outbox and every new client module have Vitest tests including the spec's acceptance scenarios; Playwright covers each user story.
- [x] **Quality gates: PR review of accessibility and data exposure** — New visual surfaces on every screen; the review checklist is in [contracts/ui-states.md](./contracts/ui-states.md) § 7; no new data exposure.
- [x] **Timing/audio features demonstrate Principle III limits** — N/A: no timing or audio behavior changes (see III); existing timing specs keep running in the gate.
- [x] **Tooling declared in `.autonomous.toml`** — No new tool: Elixir/Erlang/Node from `mise.toml`, PostgreSQL via `compose.yaml`, Playwright 1.65.2 Chromium already declared.
- [x] **Spec Kit / constitution integrity** — `specify init --force` is not run; `.specify/` is untouched by this feature.
- [x] **Human-only verification kept out of task lists (v1.3.0)** — The three manual checks in [quickstart.md](./quickstart.md) § 5 (visual board review, SC-007 comprehension, real YouTube failures) are bullets for `### Pre-merge manual verification`; everything automatable is a task.
- [x] **Wave 006 gallery gate** — N/A: this feature does not touch the gallery (not built yet).

## Project Structure

### Documentation (this feature)

```text
specs/012-system-states/
├── plan.md              # This file
├── research.md          # Phase 0: starting point + decisions R-01 – R-13
├── data-model.md        # Phase 1: save/connection/load state machines, pending entry, video failure, catalog keys, test seams
├── quickstart.md        # Phase 1: validation guide (ExUnit, Vitest, Playwright, manual pre-merge list)
├── contracts/
│   ├── ui-states.md         # DOM ids/structure/appearance/a11y of skeleton, failure, indicator, banner, pending form, video box
│   ├── live-events.md       # exercises:loaded, retry_load, exercise:save_result, plan load retry, test-only routes
│   └── client-modules.md    # TS public surface: states/*, outbox/sync observation, clip failure, hooks
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks — not created here)
```

### Source Code (repository root)

```text
lib/guitar_ritual/exercises/fault_injection.ex       # {:load, screen} fail seam + one-shot maybe_delay!/1 (no-op outside test routes)

lib/guitar_ritual_web/components/
├── state_components.ex                          # NEW: list_skeleton/1, load_failed/1, offline_banner/1
├── layouts.ex                                   # frame/1 + public/1 render offline_banner after the top bar (context from current_destination)
├── layouts/root.html.heex                       # remove #offline-indicator (keep #server-error)
└── plan_components.ex                           # (if needed) header aside slot for #plan-save-indicator
lib/guitar_ritual_web/live/
├── exercises_live.ex                            # #exercises-region, rescue → load_failed?, exercises:loaded, retry_load
├── exercise_editor_live.ex                      # #exercise-save-indicator; push exercise:save_result; drop saved/failed paragraphs
├── plan_live.ex                                 # #plan-save-indicator in header; load rescue → retry; load seams
└── practice_live.ex                             # load seams; drop practice-loading text (skeleton instead)
lib/guitar_ritual_web/controllers/test_support_controller.ex   # fail_next_load, delay_next_load
lib/guitar_ritual_web/router.ex                  # POST /__test__/loads/fail-next, /__test__/loads/delay-next (test_routes only)

assets/js/
├── states/                                      # NEW directory
│   ├── save_indicator.ts                        # SaveIndicator + renderIndicator
│   ├── load_state.ts                            # LoadState, SKELETON_DELAY_MS, LOAD_TIMEOUT_MS
│   ├── skeleton.ts                              # listSkeleton, cardSkeleton, loadFailed
│   └── connection.ts                            # banner, detection, pending-count registry (replaces offline_indicator.ts)
├── offline_indicator.ts                         # REMOVED
├── exercise_list.ts                             # NEW: ExerciseList hook
├── exercise_editor.ts                           # indicator, save_result, timeout, offline Not saved, Try again
├── app.ts                                       # register ExerciseList; initConnection(...)
├── theme.ts                                     # render through states/save_indicator
├── plan/sync.ts                                 # onActivity, public retryNow, isUnsaved
├── plan/board.ts                                # LoadState, SaveIndicator, data-pending, pending source
├── practice/outbox.ts                           # sending/outcome events, ownerPending; registers pending source
├── practice/engine.ts                           # LoadState, tempo SaveIndicator, data-pending rows/tokens, #practice-sync tag
├── clip_player/clip_model.ts                    # Failure offline|removed|embedding|load; failureOf(code, online)
├── clip_player/controller.ts, view.ts           # failure box: icon, title, reason, retry (load only), Open on YouTube
└── i18n/locales/{pt-BR,en}.json                 # new keys; obsolete keys removed
assets/css/app.css                               # skeleton, load-failed, save-indicator (from theme-save-*), offline-banner, tag, pending rule, clip-failure; 5 dashed rules → solid

priv/gettext/default.pot, {en,pt_BR}/LC_MESSAGES/default.po   # state.loading.exercises, state.load_failed.*, common.retry; removed exercise.saved / exercise.save.failed

test/guitar_ritual_web/state_components_test.exs                 # NEW
test/guitar_ritual_web/live/{exercises_live,exercise_editor_live,plan_live,practice_live}_test.exs,
  shell_components_test.exs, stylesheet_tokens_test.exs, catalog_test.exs, catalog_coverage_test.exs,
  controllers/offline_test.exs                                   # updated
assets/test/{save_indicator,load_state,connection,exercise_list}.test.ts       # NEW
assets/test/offline_indicator.test.ts                                           # REMOVED (replaced by connection.test.ts)
assets/test/{plan_sync,plan_board,practice_outbox,practice_engine,practice_tempo_log,exercise_editor,
  clip_model,clip_view,clip_controller,theme,catalog}.test.ts                   # updated
e2e/tests/system-states-save.spec.ts, system-states-offline.spec.ts, system-states-load.spec.ts   # NEW
e2e/tests/offline.spec.ts, practice-tempo-offline.spec.ts, plan-resilience.spec.ts, exercises-resilience.spec.ts,
  practice-clips-failures.spec.ts, a11y.spec.ts, layout.spec.ts, motion.spec.ts                    # updated
e2e/support/states.ts                                            # NEW: arm load seams, wait for indicator states, offline helpers
```

**Structure Decision**: Single Phoenix/LiveView project at the repository root, unchanged. Web
code in the existing `lib/guitar_ritual_web/components/`, `lib/guitar_ritual_web/live/`,
`lib/guitar_ritual_web/controllers/`; the test seam extends the existing
`lib/guitar_ritual/exercises/fault_injection.ex`; client code in `assets/js/` with one new
subdirectory `assets/js/states/` for the shared state modules, tests in `assets/test/`; styles in
`assets/css/app.css`; catalogs in `priv/gettext/` and `assets/js/i18n/locales/`; browser tests in
`e2e/tests/` + `e2e/support/`. No migration, no new context, no new live session, no new runtime
route (only two test-only routes), no new dependency.

## Complexity Tracking

No Constitution Check violations; nothing to justify.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| — | — | — |

Recorded design choices beyond the minimum (not constitution violations): observation-only events
added to `SyncQueue` (`onActivity`) and `Outbox` (`sending`/`outcome`) instead of new queues
(FR-015 forbids changing queueing; R-02, R-04); banner moved from the root layout into the two
page layouts so it sits below the top bar (R-05); five existing dashed rules restyled so dashed is
reserved for pending items (R-06); two test-only load seams (R-12).
