# Implementation Plan: Feature-use signals for the team

**Branch**: `feature/058-feature-use-signals` | **Date**: 2026-12-27 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/058-feature-use-signals/spec.md` (backlog
`009-pro-groundwork/003-feature-use-signals`, feature id 003).

## Summary

Record, at most once per account, feature and local day, that a signed-in account used one of
nine advanced features, and give the team, through the existing protected `GET /team/metrics`,
a 12-week × 9-feature grid of accounts and share of active accounts. The person sees nothing and
loses nothing.

Technical approach (details in [research.md](./research.md)):

- **Server**: a new table `feature_use_events (account_id, feature, date)` whose primary key is the
  dedupe rule; one write function `Fretmonk.Metrics.record_feature_use/4` (validate name and
  date window D−30..D+1, lock the `users` row `FOR KEY SHARE`, `ON CONFLICT DO NOTHING`);
  `POST /metrics/feature-use` in the `:practice_json` pipeline answering `204` for
  stored/duplicate/ignored; the existing `usage_events_anonymize()` trigger function extended to
  re-key the new table with the **same** random id; `Metrics.signals/1` gains `feature_use`.
- **Device**: a new fire-and-forget module `assets/js/feature_use.ts` with its own IndexedDB queue
  (separate from the practice outbox, so no pending indicator), keyed `owner|feature|date`, one
  sender across tabs, owner-scoped, retried with the existing backoff steps, silent on every
  failure. Eight call sites in the practice engine, Note Reader, recorder, audio and clip players,
  tablature switcher and fretboard editor.
- **Server-side trigger**: `older_history` is recorded by `ProgressLive` through an Oban job when
  the week viewed is on or before the current Monday − 28 days.
- **Privacy page**: one new paragraph naming the nine features inline, Gettext PT and EN.

**Assumptions recorded** (spec ambiguities resolved here, no human available):

- `note_reader` fires when listening begins (microphone granted), not on opening the panel; a
  denied microphone means the feature never ran. Rejected: firing on the start click (would count
  a use that never happened).
- `backing_audio` and `speed_control` fire on every screen that hosts the players (practice,
  exercise editor preview, material view), since the spec says "plays an exercise's backing audio"
  without restricting the screen. Rejected: practice session only (undercounts real use).
- `fretboard_editing` covers the fretboard region / manual drawing editor (`assets/js/fretboard/`)
  only; the chord box editor (`assets/js/chords/`) is not one of the nine features. Rejected:
  counting chord edits (not in the closed list).
- Queued events are deleted on any page load whose signed-in owner differs from theirs (this
  includes the page after sign-out). Rejected: keeping them for a returning owner like the
  practice outbox (risk of misattribution outweighs a lost measurement, FR-018).

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5 and Node 24.23 (pinned in `mise.toml`);
TypeScript for the client modules.

**Primary Dependencies**: Phoenix 1.8 + Phoenix LiveView, Ecto/Postgrex, Oban (queue `metrics`,
already configured), Gettext; client: existing `assets/js/time_zone.ts`, `session_owner.ts`,
`plan/sync.ts` (`BACKOFF_SECONDS`), IndexedDB and Web Locks browser APIs. No new dependency.

**Storage**: PostgreSQL 18 (Docker Compose service `db`, port 5432, `pg_isready` healthcheck): new
table `feature_use_events`, replaced trigger function `usage_events_anonymize()`. Device:
IndexedDB database `fretmonk-feature-use` v1 (store `events`), in-memory fallback.

**Testing**: ExUnit (`mix test`), Vitest (`npm --prefix assets test`), Playwright 1.65.2 targeted
runs (`npm --prefix e2e run test:only -- feature-use`), final gate `scripts/check.sh fast`.

**Target Platform**: one Linux application node + managed PostgreSQL; evergreen desktop and mobile
browsers.

**Project Type**: Phoenix web application (server-rendered LiveView + TypeScript hooks).

**Performance Goals**: `recordFeatureUse` adds no measurable time to the caller (returns
synchronously, I/O detached); a write is one indexed insert; `GET /team/metrics` gains one grouped
query over at most 12 weeks of rows. A use is visible in the current week's figure within one
minute of the device being online (SC-009).

**Constraints**: practice never stalls (no await, no UI, works offline); event holds only account,
feature, date; at most one per account/feature/day enforced on device and server; date window
D−30..D+1; metrics reachable only with a Team identity.

**Scale/Scope**: up to 1,000 accounts → at most 9 rows per account per day (~3.3 M rows per year
worst case, realistically far fewer); 9 features × 12 weeks per answer. No new screen.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design (below).*

- [x] **I. Practice never stalls**: every client call is fire-and-forget with all errors caught
  (contract G1, G8); the tools work offline exactly as before; events queue on the device and
  resend without duplicates (primary key + device key). The "shown as pending" rule applies to
  practice facts, not to this measurement signal (spec Clarifications), so no indicator is added.
- [x] **II. Durable data on the server, timing and audio on the device**: events are durable facts
  stored on the server; the metronome, recorder, Note Reader and players keep running on the device
  with no per-event round trip; the account is always the server's `current_scope` (owner check on
  every call).
- [x] **III. Timing and audio accuracy**: no timing or audio path changes; the call sites only add
  a synchronous no-wait function call outside the audio clock scheduling. Existing timing specs
  re-run targeted (`npm --prefix e2e run test:only -- practice-metronome-timing`) as a regression
  check; no new limit to demonstrate.
- [x] **IV. Privacy and untrusted content**: rows hold only account, feature, date (FR-002, no
  content of exercises, notes or plans); audio and recordings never leave the device; the privacy
  page lists the new events; deletion anonymizes them in the existing single step; the metrics
  carry no identifier. Inputs are validated against a closed list, never `String.to_atom/1`.
- [x] **V. Accessible and bilingual**: no new control; the only visible change is privacy text,
  all of it from Gettext in PT and EN, plain paragraphs and a list (no contrast or focus change).
- [x] **VI. Agnostic specs, technical decisions in the plan**: `spec.md` stays technology-free;
  every technical choice is here and in `research.md`; the design is a table, a function and a
  module (simplest for one node and 1,000 users).
- [x] **VII. Autonomous development**: built by the autonomous tool; all verification in
  quickstart.md is automated; no human-only step is a task.
- [x] **VIII. Design system conformance**: N/A for layout: no new or changed screen layout, route
  or component. The privacy page gains one `<p>` styled by the existing `.prose-page p` rule (the
  nine names are inline in the sentence, so no list styling is needed); no raw value, no variant. The screen registry and conformance audit are
  unaffected because no route is added (the new routes are JSON endpoints and `__test__` routes).
- [x] **Technology Stack**: Elixir + Phoenix contexts (`Fretmonk.Metrics`), PostgreSQL, LiveView
  (`ProgressLive`), TypeScript client module, IndexedDB offline queue idempotent on the server,
  Oban with retry for the server-side measurement event, Gettext PT/EN. No deviation.
- [x] **Repository language**: all artifacts in en-US; UI strings only in the catalogs.
- [x] **Browser test rules**: one new spec run with `test:only`; no full-suite run scheduled;
  final gate `scripts/check.sh fast`; the spec lands in `shell`, checked with
  `check:groups -- --union` (renamed into another group's prefix if `shell` is over 400).
- [x] **Supersession (spec FR-015)**: specs 044 FR-007 and 052 FR-019 are superseded only for the
  one feature-use event; recorder storage and speed-trainer tempo rules are untouched (no tempo,
  speed or recording data in the event or request).

### Post-design re-check (after Phase 1)

All gates above still hold after `data-model.md` and the contracts: the table has no content
column; the request body is two fields and the account comes from the session; the anonymization
uses one shared random id; the client module registers no pending source; no route with a screen
was added. No violation, so Complexity Tracking lists only the recorded design trade-offs.

## Project Structure

### Documentation (this feature)

```text
specs/058-feature-use-signals/
├── spec.md
├── plan.md                         # this file
├── research.md                     # Phase 0: R-01 … R-12
├── data-model.md                   # Phase 1: table, feature list, device record, weekly figure
├── quickstart.md                   # Phase 1: automated checks and manual scenario
├── contracts/
│   ├── feature-use-api.md          # POST /metrics/feature-use, test-support routes, server trigger
│   ├── team-metrics-feature-use.md # GET /team/metrics `feature_use` member
│   └── client-feature-use.md       # assets/js/feature_use.ts API, guarantees, call sites
├── checklists/
└── tasks.md                        # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
priv/repo/migrations/
└── <timestamp>_create_feature_use_events.exs   # table, date index, CREATE OR REPLACE usage_events_anonymize()

lib/fretmonk/
├── metrics.ex                                  # features/0, record_feature_use/4, record_feature_use_later/3, signals/1 + feature_use
├── metrics/feature_use.ex                      # new Ecto schema (composite primary key)
├── metrics/workers/record_feature_use.ex       # new Oban worker (queue :metrics)
└── exercises/fault_injection.ex                # new :feature_use_write seam key

lib/fretmonk_web/
├── router.ex                                   # POST /metrics/feature-use (:practice_json); __test__ routes
├── controllers/feature_use_controller.ex       # new
├── controllers/team_metrics_json.ex            # feature_use member
├── controllers/test_support_controller.ex      # list rows of the signed-in account, fail-next seam
├── controllers/page_html/privacy.html.heex     # #privacy-feature-use paragraph
└── live/progress_live.ex                       # older_history trigger

priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po   # privacy texts, nine feature names

assets/js/
├── feature_use.ts                              # new queue module
├── app.ts                                      # startFeatureUse()
├── account_delete.ts                           # discardOwnerData + discardFeatureUse
├── practice/engine.ts                          # speed_trainer, multiple_active_plans
├── practice/note_reader.ts                     # note_reader
├── practice/recorder_capture.ts                # recorder
├── audio_player/controller.ts                  # backing_audio, speed_control
├── clip_player/controller.ts                   # speed_control
├── tablature/switcher.ts                       # tab_variation_switching
└── fretboard/editor.ts                         # fretboard_editing

assets/test/
├── feature_use.test.ts                         # new
└── practice_engine, practice_speed_trainer, note_reader_controller, recorder_capture,
    audio_controller, clip_controller, tablature_switcher, fretboard_editor, account_delete .test.ts  # trigger cases

test/fretmonk/metrics/
├── feature_use_test.exs                        # new
├── feature_use_metrics_test.exs                # new
└── anonymization_test.exs                      # extended
test/fretmonk_web/controllers/
├── feature_use_controller_test.exs             # new
├── team_metrics_controller_test.exs            # extended
└── page_controller_test.exs                    # privacy texts
test/fretmonk_web/live/progress_live_test.exs   # older_history boundary
test/fretmonk/data_export_test.exs              # feature-use rows not exported

e2e/tests/feature-use.spec.ts                   # new, group `shell`
```

**Structure Decision**: the existing single Phoenix application layout. Server code goes in the
`Fretmonk.Metrics` context (`lib/fretmonk/metrics.ex`, `lib/fretmonk/metrics/`) that already owns the
usage events of spec 029, web code in `lib/fretmonk_web/controllers/` and
`lib/fretmonk_web/live/`, client code in `assets/js/` with Vitest tests in `assets/test/`, ExUnit in
`test/fretmonk/` and `test/fretmonk_web/`, browser tests in `e2e/tests/`. All these directories exist.

## Screens touched

No new or changed screen layout. The privacy page (`/privacy`, `PageController.privacy/2`) gains
one paragraph (`#privacy-feature-use`) styled by the existing `.prose-page p` rule in
`assets/css/app.css`. Per the Privacy row of the screen registry (`docs/system-design/06-screens.md`):
picture in `docs/system-design/screens/`: none; composition: `06-screens.md` §8; builds from
`02-components.md` §6.4 and §8; nothing from `03-domain-components.md` or `04-patterns.md`. The
change is text only, inside the existing composition, so no picture comparison, CSS or registry
change is needed. Pre-merge manual verification (in `tasks.md`): read the privacy page in
PT and EN at 1440 and 320 points.

## Complexity Tracking

No constitution violation. Design trade-offs recorded for `analyze`:

| Decision | Why needed | Simpler alternative rejected because |
|---|---|---|
| A second device queue (`fretmonk-feature-use`) next to the practice outbox | The practice outbox counts every fact in the connection banner and pending markers; the spec forbids any indicator (FR-006) and a held measurement must not delay practice facts | Reusing the outbox would show measurement events as pending and share their in-order line |
| A new table instead of new `usage_events` types | The primary key enforces FR-003 for every path; the four signals cannot see the rows (FR-012) | New types need a new column or constraint changes per feature and a partial unique index |
| One server-side trigger (`older_history`) via Oban, eight client triggers via HTTP | The progress history is server-rendered and needs the server anyway; the practice tools run offline on the device | Sending `older_history` from the client would add a hook to a screen that has none |
| Spec ambiguities resolved in the Summary (Note Reader moment, player screens, chord editor excluded, discard on owner change) | Headless session, no human to ask | See the "Rejected" note on each assumption in the Summary |
