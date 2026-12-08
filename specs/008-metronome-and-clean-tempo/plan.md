# Implementation Plan: Metronome and Clean Tempo

**Branch**: `feature/008-metronome-and-clean-tempo` (feature id `008-metronome-and-clean-tempo`) | **Date**: 2026-12-08 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/008-metronome-and-clean-tempo/spec.md`

## Summary

Turn the metronome line of the 006 tools panel into a working metronome and add the clean tempo
log. On the device, a new `Metronome` module schedules every click on the Web Audio clock with a
look-ahead scheduler (25 ms driver loop, 0.12 s horizon while visible, 75 s while hidden so
background throttling cannot starve it), computes beat times from integer indices so drift is zero
by construction, re-anchors at the next click on tempo change, applies time-signature changes at the
next measure, mutes through a gain bus (so muting during a 007 clip never moves the grid) and drives
the indicator from `requestAnimationFrame` mapped through `getOutputTimestamp` (≤ one frame from the
click) (R-07–R-10). One `PracticeAudio` context is shared with the 006 chime; if audio cannot start
after the "turn on" gesture, the metronome stays on with a visual clock and a polite message (R-08).
Tempo stepping and tap tempo are pure functions (R-11); the opening tempo rule and screen-level on/off
are pure functions in `tempo_log.ts` (R-12).

On the server, a new table `practice_tempo_entries` in the `GuitarRitual.Practice` context stores one
row per entry, keyed by the UUID created on the device. Two new fact kinds, `tempo_logged` and
`tempo_deleted`, travel through the existing IndexedDB outbox and `POST /practice/facts`; log is
`ON CONFLICT DO NOTHING` and delete is a tombstone upsert, so resends, interrupted sends, two tabs and
out-of-order arrivals converge and nothing is resurrected (R-02). Deleting an exercise freezes its
name on its entries and unlinks them (R-03). `load`/`load_day` replies gain `start_bpm`/`target_bpm`
per block and `tempo_entries` (history of the day's exercises + a ±1-day window for the summary),
merged on the client with pending outbox facts so pending entries count as the last clean tempo
(R-06, R-13). Deleting a pending entry withdraws its unsent log under the outbox Web Lock (R-13). The
summary lists the day's tempos using the 006 local-date rule (R-14). No new dependencies; one
migration (R-17).

**Headless assumptions** (no human to ask; recorded in Complexity Tracking with rejected
alternatives): a log for another user's exercise is handled exactly like one for a deleted exercise
(stored unlinked under the sender, `200`), which is the only reading that satisfies both FR-021 and
FR-022's "same outcome as missing data"; soft-deleted rows are kept as tombstones indefinitely;
per-exercise history in the `load` reply is not capped; Principle III precision is demonstrated by
simulated-clock Vitest suites, a 60 s real-browser Playwright run and a documented 10-minute device
measurement recorded in `docs/operations/performance-log.md`.

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; TypeScript ~5.9 bundled by esbuild into `app.js`; Node 24.23.0 — all pinned in `mise.toml` (unchanged).

**Primary Dependencies**: Existing only — Phoenix ~> 1.8, Phoenix LiveView ~> 1.1 (hook `pushEvent` replies, `disconnected`/`reconnected`), Ecto SQL ~> 3.13 + Postgrex (`insert_all … on_conflict` with a query, left join + `coalesce`), Oban ~> 2.20 (no new job), Gettext ~> 1.0, Jason. Client platform APIs: Web Audio (`AudioContext`, `OscillatorNode`, `GainNode`, `getOutputTimestamp`, `outputLatency`), `requestAnimationFrame`, Page Visibility, IndexedDB + Web Locks (existing outbox), `localStorage`, `Intl.DateTimeFormat`/`PluralRules`, `crypto.randomUUID`. No new Hex or npm packages (R-17).

**Storage**: PostgreSQL 18 (compose service `db`, `localhost:5432`, `pg_isready` healthcheck so `docker compose up --wait` returns once it accepts connections; `psql`/`pg_dump`/`pg_restore` via `docker compose exec db`). New table `practice_tempo_entries` ([data-model.md](./data-model.md) § 1). Device: existing IndexedDB `outbox` (new fact kinds, no version bump); `localStorage` for the mute-during-video preference.

**Testing**: ExUnit (DataCase, ConnCase, LiveViewTest `render_hook`, CaptureLog) against compose `db`; Vitest + happy-dom with a fake `AudioContext` whose clock the test advances, fake driver and visibility (`practice_metronome`, `practice_tempo`, `practice_tempo_log`, `practice_outbox`, `practice_engine`, `practice_mute`); Playwright 1.65.2 (`@playwright/test` pinned to `1.65.2`) + `@axe-core/playwright` against the `MIX_ENV=e2e` build (fake YouTube IFrame API from 007, `context.setOffline`, two pages, `reducedMotion`, PT/EN), plus a `@timing` spec with a test-only probe. Entry points `scripts/check.sh` and `mix precommit` ([quickstart.md](./quickstart.md)).

**Target Platform**: Same as 001–007 — Linux container (`mix release`) on one node + managed PostgreSQL; current desktop, tablet and phone browsers 320–1920 px.

**Project Type**: Web application — single Phoenix/LiveView project at the repository root, client TypeScript in `assets/`, browser tests in `e2e/`.

**Performance Goals**: Click interval within 5 ms of `60/bpm` and drift < 1 click over 10 min at 40–240 bpm, including hidden tab and a playing clip (FR-008, SC-001); indicator ≤ 20 ms from the click (FR-009, SC-003); mute within 1 s of playback (scheduled gain change, ~3 ms) (SC-006); first click within 2 interactions of block focus (SC-002); tempo-log actions update the UI in one frame; `load` stays one round trip (no new event on focus change).

**Constraints**: No server round trip per metronome event; on/off, tempo, signature and mute never sent (Principle II); `setTimeout`/`setInterval` never time clicks (stack table); works offline once loaded (FR-014); exactly-once entries across retries, double taps, interrupted sends and two tabs (FR-019, SC-004); owner check on every read/write (FR-022); exercise names rendered with `textContent` (Principle IV); every string from the PT/EN catalogs (FR-024); no inline scripts; hook container keeps `phx-update="ignore"`.

**Scale/Scope**: Constitution target (1 node, ≤ 1,000 users, 100 concurrent). Per user: a handful of entries per exercise per practice day. This feature: 1 table + 1 migration, 1 schema, `Practice`/`Fact`/`Exercises`/`Plans` deltas, 2 test-only routes, 5 new TypeScript modules (`audio`, `metronome`, `tempo`, `tempo_log`, `mute_preference`) + changes to `engine`, `chime`, `material`, `outbox`, `store`, ~35 client catalog keys per locale.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.2.0. Pre-research evaluation and post-design re-check give the same result:
**PASS**, no violations. Complexity Tracking records added complexity and headless interpretations.

**Principles**

- [x] **I. Practice never stalls** — Metronome runs entirely on the device after `load`; tempo log/delete become outbox facts shown as pending (text + icon + announcement) and resent in order without duplicates (R-02, R-13); blocked audio keeps the indicator and shows what to do, no codes (R-08).
- [x] **II. Server for durable data, device for timing/audio** — Entries live in PostgreSQL; metronome, tap and mute run on the device with zero server events; only `tempo_logged`/`tempo_deleted` are sent; every query is scoped by `scope.user.id`, `user_id` never cast, foreign exercise ids never linked (R-04, practice-context-delta.md).
- [x] **III. Timing and audio accuracy (NON-NEGOTIABLE)** — Clicks scheduled on the audio clock from integer beat indices with a hidden-tab horizon (R-07); indicator via output timestamp (R-10); verified by simulated-clock Vitest at 40/120/240 bpm × 10 min, a real-browser Playwright `@timing` run and a documented 10-minute device measurement logged before merge (R-16, quickstart § 6). Clip limits are 007's; tuner N/A (not in scope).
- [x] **IV. Privacy and untrusted content** — Exercise names via `textContent`; tempo entries not part of any publication (no gallery code reads the table); no microphone; fact payloads not logged (`log: false`, `filter_parameters += entry`, CaptureLog sentinel); no measurement events.
- [x] **V. Accessible and bilingual by construction** — Native buttons/radios/switch with accessible names, `aria-pressed`/`aria-checked`, polite announcements for toggle, signature, tempo, log, delete; indicator by shape + text, never color alone; reduced motion; 44 px targets; 320–1920 px; axe + keyboard walk in Playwright; all strings in `pt-BR.json`/`en.json` with plurals (R-15, ui-metronome.md).
- [x] **VI. Agnostic specs, technical decisions in the plan** — `spec.md` stays technology-free; all choices here and in research.md. Simplest fit: one table, soft-delete tombstones instead of a ledger, no worker/AudioWorklet bundle, no audio library (R-02, R-07, R-17).
- [x] **VII. Autonomous development by default** — Built by the autonomous tool; every FR/scenario maps to an ExUnit, Vitest or Playwright check (traceability below); test seams compiled only with `:test_routes`.

**Technology Stack**

- [x] **Backend** — Elixir + Phoenix; extends the existing `GuitarRitual.Practice` context (practice-session component) (R-01).
- [x] **Database** — PostgreSQL 18, one new table; full-text search N/A (gallery only, wave 006).
- [x] **CRUD screens** — N/A: no CRUD screen changes; the Practice shell LiveView only gains reply keys.
- [x] **Practice engine** — TypeScript `PracticeEngine` hook with `phx-update="ignore"` and `disconnected`/`reconnected` (unchanged), new modules bundled into `app.js`; no round trip per event.
- [x] **Metronome** — Web Audio with look-ahead scheduling on the audio clock; timers only drive the scheduler loop, never time a click (R-07).
- [x] **Tuner** — N/A: out of scope (spec Assumptions).
- [x] **Recorder** — N/A: out of scope.
- [x] **Video** — Reuses the 007 YouTube IFrame player only to read its playing state for muting (R-09); no change to player control.
- [x] **Offline queue (IndexedDB)** — `tempo_logged`/`tempo_deleted` added to the 006 IndexedDB outbox, resent on reconnect, idempotent on the server (R-02, R-13).
- [x] **Tablature/fretboard editors** — N/A: not touched.
- [x] **Music theory module** — N/A: time signatures are a fixed list of four; no scales/chords involved.
- [x] **Background jobs** — N/A for new work: fact writes are synchronous (006 pattern); Oban unchanged.
- [x] **Identity** — Reuses the 002 `Scope` and `session_owner.ts` (outbox owner tagging, per-owner mute preference key).
- [x] **Languages** — Client catalog `pt-BR.json` and `en.json` with plurals; Gettext unchanged except catalog coverage.
- [x] **Deployment** — Same single node + managed PostgreSQL; one migration; the new table is covered by the existing `pg_dump` backup/restore scripts.
- [x] **Library versions pinned in lockfiles** — No changes to `mix.lock`, `assets/package-lock.json`, `e2e/package-lock.json`.

**Development workflow and gates**

- [x] **Repository language en-US** — All plan artifacts in en-US; Portuguese only in `pt-BR.json`/`.po`.
- [x] **Tooling declared in `.autonomous.toml`** — Needs only the mise toolchains, Docker (`db`) and Playwright 1.65.2 browsers, all declared.
- [x] **Spec Kit version / no `specify init --force`** — Untouched.
- [x] **Server domain logic has automated tests** — Fact decoding, idempotency, tombstones, ownership, exercise-deletion freeze, reply shape, logging (quickstart § 2).
- [x] **Music-theory/practice-engine client tests** — Practice engine modules have Vitest suites covering the US1–US5 acceptance rules on a simulated clock (quickstart § 3); music theory N/A.
- [x] **Timing/audio limits demonstrated before merge** — Automated (Vitest + Playwright `@timing`) and documented device measurement with results appended to `docs/operations/performance-log.md` (R-16, quickstart § 6).
- [x] **PR review of accessibility and data exposure** — Metronome and log covered by axe + keyboard walk at 320/1920 px in PT and EN; data exposure by ownership tests and log sentinel.
- [x] **Wave 006 gallery gate** — N/A: no gallery content.

## Requirement traceability

| Requirement | Design | Verification |
|---|---|---|
| FR-001 / US1-1 | ui § 1–2, R-12 | Vitest engine (area only with metronome tool); Playwright practice-metronome |
| FR-002 / US1-3, EC limits | R-11 | Vitest `step`/`canStep` (238+5, 42−5); Playwright `aria-disabled` |
| FR-003 / US1-4 | R-11 | Vitest `tap` (500 ms → 120, lone tap, >2 s, clamp); Playwright tap |
| FR-004 / US1-5 | R-07 | Vitest signature at next measure, 6 beats in 6/8; Playwright radios kept across block switch |
| FR-005, FR-009 / US1-2, SC-003 | R-07, R-10 | Vitest accent + onBeat timing; Playwright `@timing` indicator ≤ 20 ms; quickstart § 6 |
| FR-006 / US1-6 | R-12 | Vitest engine timer ⟂ metronome; Playwright practice-metronome |
| FR-007, FR-008 / US1-7, SC-001 | R-07 | Vitest 40/120/240 × 600 s incl. hidden; Playwright `@timing`; quickstart § 6 |
| FR-010 / US2-1, US2-2, US2-5, US2-6, SC-005 | R-06, R-12 | Vitest `openingTempo`/`last`; context window/ordering; Playwright practice-tempo-origin |
| FR-011 / US2-3, US2-4 | R-12 | Vitest engine on/off across focus; Playwright switch blocks |
| FR-012 / US5-3 | R-08 | Vitest blocked context → visual clock + message; Playwright with audio blocked (`--autoplay-policy` default + no gesture) |
| FR-013 / US4, SC-006 | R-09 | Vitest gain only, grid unchanged, preference; Playwright practice-metronome-mute (fake player) |
| FR-014 / US5-1 | R-07, R-13 | Playwright practice-tempo-offline (metronome + log offline) |
| FR-015, FR-016 / US3-1, US3-2 | R-02, R-05, R-06 | Context log + validation 422; Playwright log from two blocks |
| FR-017 / US3-2, US3-5 | ui § 4 | Vitest history order + empty state; Playwright list |
| FR-018 / US3-3 | R-13 | Vitest focus after delete, withdraw; context tombstone; Playwright delete + reload |
| FR-019 / US5-1, US5-2, US5-4, SC-004 | R-02, R-13 | Context same fact twice, delete-before-log, foreign delete; Vitest guard 1 s, no coalesce; Playwright offline + two tabs |
| FR-020 / US3-4 | R-14 | Vitest `ofDay` + midnight; Playwright practice-tempo-log summary |
| FR-021 / US3-6 | R-03, R-04 | Exercises test freeze + unlink; context late log unlinked; Playwright entry absent from blocks after deletion |
| FR-022 | R-04, contracts | Ownership tests (read, foreign exercise, foreign entry delete); controller 401 |
| FR-023, FR-024, SC-007 | R-15 | Catalog coverage (both locales); axe + keyboard at 320/1920 px, reduced motion |
| SC-002 | ui § 2 | Playwright: focus block → press Turn on → click scheduled (1 interaction) |

## Project Structure

### Documentation (this feature)

```text
specs/008-metronome-and-clean-tempo/
├── spec.md              # Feature spec (specify + clarify)
├── plan.md              # This file
├── research.md          # Phase 0 output (R-01 … R-17)
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/           # Phase 1 output
│   ├── practice-protocol-delta.md
│   ├── practice-context-delta.md
│   ├── metronome-module.md
│   └── ui-metronome.md
├── checklists/requirements.md
└── tasks.md             # Phase 2 output (/speckit-tasks, not created here)
```

### Source Code (repository root)

Existing directories from 001–007; *(new)* marks files this feature creates, *(changed)* files it modifies.

```text
config/config.exs                          # (changed) filter_parameters += entry
lib/guitar_ritual/
├── practice.ex                            # (changed) tempo facts, tempo_entries in open/open_day, detach_exercise_entries, list_tempo_entries
├── practice/
│   ├── tempo_entry.ex                     # (new) schema (data-model.md § 1)
│   └── fact.ex                            # (changed) tempo_logged / tempo_deleted decoding
├── exercises.ex                           # (changed) delete_exercise in a transaction + owned_exercise_ids/2
└── plans.ex                               # (changed) day_blocks selects start_bpm, target_bpm
lib/guitar_ritual_web/
├── router.ex                              # (changed) test routes tempo-entries (GET, POST seed)
├── controllers/test_support_controller.ex # (changed) tempo entries list/seed; plan seed bpm
└── live/practice_live.ex                  # (changed) data-metronome-probe attr under :test_routes
priv/repo/migrations/                      # (new) <timestamp>_create_practice_tempo_entries.exs
assets/
├── css/app.css                            # (changed) Metronome (008) section
├── js/practice/
│   ├── audio.ts                           # (new) shared AudioContext + unlock (R-08)
│   ├── metronome.ts                       # (new) look-ahead scheduler, indicator, mute bus (R-07, R-09, R-10)
│   ├── tempo.ts                           # (new) steps, clamp, tap (R-11)
│   ├── tempo_log.ts                       # (new) TempoLog, openingTempo, LogGuard (R-12, R-13)
│   ├── mute_preference.ts                 # (new) localStorage per owner (R-09)
│   ├── chime.ts                           # (changed) uses PracticeAudio
│   ├── material.ts                        # (changed) onPlayback from ClipController
│   ├── outbox.ts                          # (changed) withdraw, pendingEntryIds, no coalescing of tempo_*
│   ├── store.ts                           # (changed) FactKind + entry payload type
│   ├── session.ts                         # (changed) ServerBlock start_bpm/target_bpm, tempo_entries mapping
│   └── engine.ts                          # (changed) metronome area, tempo log, summary line, probe
├── js/i18n/locales/pt-BR.json, en.json    # (changed) practice.metronome.*, practice.tempo_log.*, practice.summary.tempos
└── test/practice_{metronome,tempo,tempo_log,mute}.test.ts   # (new); practice_{outbox,engine,chime}.test.ts (changed)
test/
├── guitar_ritual/practice/tempo_entries_test.exs            # (new)
├── guitar_ritual/practice/{ownership,constraints}_test.exs  # (changed)
├── guitar_ritual/{exercises,plans}_test.exs                 # (changed)
├── guitar_ritual_web/controllers/practice_fact_controller_test.exs  # (changed)
├── guitar_ritual_web/live/practice_live_test.exs            # (changed)
├── guitar_ritual_web/{practice_logging,catalog_coverage}_test.exs  # (changed)
└── support/practice_fixtures.ex                             # (changed) tempo entry fixtures
e2e/
├── support/practice.ts                    # (changed) seed bpm/tools, tempo entries query/seed, probe reader
├── support/onsets.ts                      # (new) onset analysis for the manual measurement (quickstart § 6)
└── tests/practice-{metronome,tempo-origin,tempo-log,metronome-mute,tempo-offline,tempo-two-tabs,metronome-a11y,metronome-timing}.spec.ts  # (new)
docs/operations/performance-log.md         # (changed) metronome timing measurement section + rows
```

**Structure Decision**: Keep the single Phoenix project at the repository root established by
001-skeleton and extended through 007. Server code extends the existing `GuitarRitual.Practice`
context in `lib/guitar_ritual/practice.ex` and `lib/guitar_ritual/practice/` (new `tempo_entry.ex`),
with small deltas to `lib/guitar_ritual/exercises.ex` and `lib/guitar_ritual/plans.ex`; web changes
stay in `lib/guitar_ritual_web/live/` and `lib/guitar_ritual_web/controllers/`; client code goes into
the existing `assets/js/practice/` folder beside the 006/007 modules; tests into the existing
`test/`, `assets/test/` and `e2e/tests/` trees; the migration into `priv/repo/migrations/`. No new
top-level project, service or bundle.

## Complexity Tracking

No constitution violations. Recorded design choices that add complexity, headless interpretations
and rejected alternatives:

| Decision / assumption | Why needed | Simpler or alternative option rejected because |
|---|---|---|
| Hidden-tab scheduling horizon of 75 s (R-07) | Chrome intensive throttling can delay chained timers to 1/min for inaudible hidden pages (metronome muted during a video); FR-008 must hold in background | Worker/AudioWorklet ticker needs a second bundle or `blob:` URL (project ships only `app.js`); a 0.1 s horizon would drop clicks in background |
| Soft-delete tombstones kept indefinitely (R-02) | A late or duplicated `tempo_logged` must never resurrect a deleted entry (clarification, FR-019) | Hard delete reopens the race; pruning tombstones reintroduces it after the prune age; rows are tiny at target scale |
| Assumption: foreign exercise id handled like a deleted one — stored unlinked under the sender, `200` (R-04) | FR-021 stores late logs for deleted exercises; FR-022 demands the same outcome as missing data for foreign ones; the server cannot tell them apart without leaking existence | `422` for foreign ids would also reject FR-021 late logs (indistinguishable without exercise tombstones) |
| `tempo_deleted` carries the whole entry (R-02) | Lets a delete arriving first create the tombstone with valid columns | A delete with only the id would need nullable columns or a separate tombstone table |
| `withdraw` under the outbox Web Lock (R-13) | "Deleting an entry that is still pending: withdrawn locally and never reaches the server" without racing another tab's in-flight send | Always sending log + delete contradicts the edge case; withdrawing without the lock could drop an in-flight log and leave a live entry |
| Shared `PracticeAudio` extracted from `chime.ts` (R-08) | One gesture unlocks both chime and metronome; one latency estimate | Two contexts double unlock prompts and complicate blocked-audio handling |
| `load` reply carries a ±1-day UTC window of entries for the summary (R-06) | The session date is computed in the browser zone (006 R-03); the summary must include other exercises' entries | Sending the zone to the server needs a tz database dependency and duplicates the 006 rule |
| Assumption: per-exercise history in `load` is not capped (R-06) | FR-017 lists all entries; realistic volume is a few hundred per exercise per year | A cap would need "show more" UI and a paging event not in the spec; Progress (later wave) owns long-range views |
| Test-only probe `window.__metronomeProbe` behind `data-metronome-probe` (R-16) | Real-browser verification of click spacing and indicator lag (Principle III) | Audio capture in headless CI is unreliable; the probe reads the scheduled times and paint times directly |
