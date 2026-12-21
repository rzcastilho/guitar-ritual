# Implementation Plan: Metronome Speed Trainer

**Branch**: `feature/052-metronome-speed-trainer-start-tempo` | **Date**: 2026-12-20 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/052-metronome-speed-trainer-start-tempo/spec.md`
(backlog id 107, GitHub issue #119).

## Summary

Add a "Speed trainer" mode to the practice metronome: from a start BPM, the metronome rises by a
fixed increment every N bars, on a downbeat, until it reaches the target BPM, where it holds or
stops. The feature is entirely client-side (TypeScript practice engine); the server, the database
and the outbox are untouched.

Technical approach (details in [research.md](./research.md)):

1. **Pure step arithmetic** in a new `assets/js/practice/speed_trainer.ts` next to `tempo.ts`:
   strict validation (no silent correction), prefill from the focused block's range, step count,
   step BPM with a clamp to the target, and the bar → step/hold/end mapping (R-01, R-07, R-08).
2. **A bar program in `Metronome`** (`setProgram`, `onEnd`): consulted by the scheduler when it
   reaches beat 0 of a measure, it re-bases the audio-clock grid on that exact downbeat
   (`anchor ← anchor + n·60/bpm_old, n ← 0`). Clicks stay `anchor + n·60/bpm`, so no gap, no extra
   click and no drift, even with the 75 s hidden-tab horizon (R-02). The blocked-sound visual clock
   follows the same program (R-05).
3. **Heard-beat driven display**: `Beat` carries `bar` and `bpm`; the engine updates the BPM
   numeral, the "Log N bpm" button, the progress line and the polite announcement only when the
   heard step changes (R-03, R-10).
4. **Ending a run** always goes through `setProgram(null)` + the existing `setBpm` re-anchor, which
   cancels clicks scheduled ahead and keeps the tempo the player chose or heard (R-04).
5. **UI** in the existing metronome well: a pill segmented "Fixed / Speed trainer" control, four
   strict numeric text fields, a hold/stop radio chip group and a progress line; all strings from
   the PT/EN catalogs, a new `formatTempoRange` client formatter (R-06, R-09).
6. **Verification**: Vitest cases on a simulated clock for 600 s runs (Principle III), a new
   real-browser timing test in the `timing` project, and a new
   `e2e/tests/practice-metronome-trainer.spec.ts` in the `practice-tools` group (R-11, R-12).

Assumptions taken from the clarified spec and kept here: steps in bars only (no seconds); no plan or
template trainer values; "Stop at target" plays the full target step, then stops on a bar boundary;
settings last for the page only. Rejected alternatives are recorded in research.md for each
decision.

## Technical Context

**Language/Version**: TypeScript ~5.9 (client practice engine, bundled by esbuild into `app.js`);
Elixir 1.20 / Erlang OTP 28 with Phoenix and Phoenix LiveView for the host page (versions pinned in
`mise.toml`; no Elixir code changes expected); Node 24 from `mise.toml`.

**Primary Dependencies**: Web Audio API (look-ahead scheduling on the audio clock, existing
`Metronome`), existing `PracticeAudio`, `PracticeEngine` LiveView hook (`phx-update="ignore"`),
client i18n catalog (`assets/js/i18n/`). No new dependency.

**Storage**: N/A for this feature: settings, mode and run state are in memory in the engine for the
page's life (FR-019, FR-021). PostgreSQL 18 (Docker Compose service `db`) is unchanged; no
migration, no Oban job, no outbox fact.

**Testing**: Vitest 3 + happy-dom (`npm --prefix assets test`) for the pure module, the metronome
scheduler on a simulated clock, the engine and the renderer; Playwright 1.65.2
(`npm --prefix e2e run test:only -- <spec>`) for the browser; ExUnit via `mix precommit`
(unchanged server).

**Target Platform**: Current desktop and mobile browsers (Chrome, Safari, Firefox) running the
`/practice` LiveView page; offline once the session has loaded.

**Project Type**: Web application (Phoenix server + TypeScript client engine in one repository).

**Performance Goals**: Click intervals within 5 ms of the current step's tempo; no drift of one
click or more over 10 minutes; tempo changes only on a downbeat with no gap or extra click
(Principle III, FR-009, SC-002). One announcement per tempo change (SC-006).

**Constraints**: No server round trip per event, works offline (Principles I, II); `setTimeout` /
`setInterval` never time clicks; WCAG 2.x AA, 44-point targets, 320–1920 points wide (Principle V);
`--fm-*` tokens only (Principle VIII); the "Fixed" metronome behaves exactly as before (FR-001,
SC-007).

**Scale/Scope**: One panel on one screen (`/practice`); runs of 2 to 201 steps, 1 to 64 bars per
step; about 4 TypeScript source files changed, 1 added, 2 locale files, 2 design-system docs,
~4 test files changed and 2 added.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.7.0. Pre-research result: **PASS**. Post-design re-check: **PASS** (no violation;
Complexity Tracking is empty).

### Principles

- [x] **I. Practice never stalls**: the trainer runs entirely in the client engine with no network
  call; a lost connection never interrupts a run (R-13). It creates no practice fact, so there is
  nothing to queue; the existing "Log N bpm" path keeps its offline queue unchanged (FR-023).
- [x] **II. Durable data on the server, timing and audio on the device**: step timing is decided on
  the audio clock in `Metronome` (R-02); no server round trip per tempo change; no durable fact
  sent (FR-019). Owner checks are unaffected (no server endpoint touched).
- [x] **III. Timing and audio accuracy (NON-NEGOTIABLE)**: changes re-base the integer-index grid on
  the exact downbeat time (R-02); verified by 600 s simulated-clock Vitest runs with jitter and
  hidden-tab gaps, a real-browser Playwright timing test, and a documented real-device procedure in
  quickstart.md (R-11).
- [x] **IV. Privacy and untrusted content**: N/A in substance — the feature reads no microphone,
  stores and publishes nothing, and shows only numbers the player typed; inputs are parsed as
  integers and rendered via text nodes (`el(...)`), never HTML.
- [x] **V. Accessible and bilingual by construction**: native radios for the mode and end choice
  (announced state, arrow keys), labelled fields with `aria-invalid`/`aria-describedby` errors,
  immediate alert for validation, polite one-per-change announcements, 44-point targets, 320–1920
  layout checks; every string in en-US and pt-BR catalogs with a plural entry (R-06, R-09, R-10;
  contracts/ui-speed-trainer.md §3–4).
- [x] **VI. Agnostic specs, technical decisions in the plan**: spec.md stays behavioral; all
  technical choices are here and in research.md; the solution is the simplest that works — no
  server, no persistence, one optional hook in the existing scheduler.
- [x] **VII. Autonomous development by default**: built by the autonomous pipeline; every
  verification is automated (Vitest, Playwright) except the real-device timing measurement and the
  1440/320 picture comparison, which go to "Pre-merge manual verification" in tasks.md.
- [x] **VIII. Design system conformance**: builds from documented components (02 §2.1, §2.3, §3,
  §5; 03 §8, §27; 04 §4.2, §4.4, §4.5, §5.3) with `--fm-*` tokens; the new trainer part is
  documented as 03 §8 item 6 and its states in the 06-screens.md "Practice session" row in the same
  PR; tempo range uses one client formatter `formatTempoRange` (rule 3); no new route, so the
  screen registry and runtime audit keep their `/practice` row, which the conformance audit
  re-runs (see Screens below).

### Technology Stack

- [x] **Backend / Database / CRUD screens / Background jobs / Identity / Deployment**: N/A — no
  server, schema, job, sign-in or deployment change (the Google OIDC settings named in the input
  stack are untouched by this feature).
- [x] **Practice engine**: TypeScript in the existing `PracticeEngine` LiveView hook with
  `phx-update="ignore"`; no server round trip per event.
- [x] **Metronome**: Web Audio API with look-ahead scheduling on the audio clock; the trainer only
  adds a per-bar program to the scheduler and uses no timer for clicks.
- [x] **Tuner / Recorder / Video / Music theory / Tablature editors**: N/A — not touched; the video
  mute keeps working through the unchanged gain bus.
- [x] **Offline queue**: N/A — the trainer emits no fact; the tempo log's existing queue is reused
  unchanged.
- [x] **Languages**: client text catalog (en-US, pt-BR) for every new string; no Gettext change.
- [x] **Library versions**: no new library; versions stay pinned in lockfiles and `mise.toml`.

### Development Workflow and Quality Gates

- [x] **Repository language**: all artifacts in en-US; UI strings live in the catalogs.
- [x] **Client tests include the acceptance scenarios**: `practice_speed_trainer.test.ts` and the
  new metronome cases cover US1–US5 and SC-001/002/004/006 (contracts/speed-trainer-module.md).
- [x] **Timing/audio features demonstrate Principle III before merge**: automated (R-11) plus the
  documented real-device procedure in quickstart.md.
- [x] **Human-only verification not a task**: the real-device measurement and the 1440/320 picture
  comparison are listed for tasks.md's "Pre-merge manual verification" section.
- [x] **Screens named with picture and sections**: see Screens below.
- [x] **Targeted browser runs use `test:only`; full suite once**: quickstart.md lists only
  `test:only` commands, with `scripts/check.sh` as the single final row.
- [x] **Browser group size**: the new spec joins `practice-tools` (about 116 tests today, about 10
  added, far below 400 tests / 8 minutes); the timing case joins the existing `timing` project in
  `quiet`; `e2e/groups.json` is unchanged (R-12).
- [x] **Route added or changed → registry and audit task**: no route is added; `/practice` is
  already in the registry and the audit; tasks.md still re-runs `gallery-conformance-audit` for it.
- [x] **`.autonomous.toml` tooling**: no new tool needed.

### Screens

| Screen | Route | Picture | Builds from |
|---|---|---|---|
| Practice session (metronome well) | `/practice` | `docs/system-design/screens/session.png` | 02 §2, §2.1, §2.3, §3, §5; 03 §8, §27; 04 §4.2, §4.4, §4.5, §5.3 |

`session.png` does not draw the trainer; its composition and states are recorded in
`03-domain-components.md` §8 and the `06-screens.md` "Practice session" row by this feature.

## Project Structure

### Documentation (this feature)

```text
specs/052-metronome-speed-trainer-start-tempo/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01 … R-14
├── data-model.md        # Phase 1: in-memory entities, state machine
├── quickstart.md        # Phase 1: validation guide, automated checks, measurement procedure
├── contracts/
│   ├── speed-trainer-module.md   # speed_trainer.ts, Metronome bar program, formatTempoRange
│   └── ui-speed-trainer.md       # panel ids, behavior, a11y, catalog keys, design system
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
assets/
├── js/
│   ├── practice/
│   │   ├── speed_trainer.ts      # NEW: pure step arithmetic, validation, prefill, programFor
│   │   ├── tempo.ts              # unchanged (MIN_BPM/MAX_BPM, clampBpm reused)
│   │   ├── metronome.ts          # setProgram/onEnd, bar counter, Beat.bar/bpm, rewind in truncateAfter, visual clock
│   │   ├── engine.ts             # mode, draft, run; start/stop via #metronome-toggle; end-of-run paths; announcements
│   │   └── render.ts             # renderMetronomePanel: mode control, trainer form, progress line
│   └── i18n/
│       ├── format.ts             # formatTempoRange
│       └── locales/
│           ├── en-US.json        # practice.metronome.trainer.*, format.tempo_range
│           └── pt-BR.json        # same keys
├── css/
│   └── app.css                   # .metronome-trainer layout with --fm-* tokens
└── test/
    ├── practice_speed_trainer.test.ts   # NEW
    ├── practice_metronome.test.ts       # bar program cases
    ├── practice_engine.test.ts          # wiring, announcements, end-of-run paths
    ├── practice_render.test.ts          # panel structure, errors, a11y attributes
    └── language_rerender_practice.test.ts
e2e/
└── tests/
    ├── practice-metronome-trainer.spec.ts   # NEW (practice-tools group)
    ├── practice-metronome-a11y.spec.ts      # trainer keyboard and announcement cases
    └── practice-metronome-timing.spec.ts    # trainer timing case (timing project, quiet group)
docs/system-design/
├── 03-domain-components.md      # §8 item 6: Speed trainer
└── 06-screens.md                # Practice session row: trainer states
```

**Structure Decision**: Single Phoenix repository, client-only change. All code lives in the
existing `assets/js/practice/` engine and `assets/js/i18n/` catalog, tests in `assets/test/` and
`e2e/tests/`, design documentation in `docs/system-design/`. No change under `lib/`, `priv/repo/`
or `test/` (Elixir), because the feature has no server behavior.

## Phase 0 and Phase 1 outputs

- [research.md](./research.md): R-01 … R-14; every open technical question is resolved.
- [data-model.md](./data-model.md): in-memory entities only (TrainerMode, TrainerDraft,
  TrainerSettings, Step, TrainerRun, TrainerView) and the Metronome additions.
- [contracts/speed-trainer-module.md](./contracts/speed-trainer-module.md) and
  [contracts/ui-speed-trainer.md](./contracts/ui-speed-trainer.md): the feature exposes no HTTP or
  LiveView event interface; its contracts are the client module API and the panel's UI contract.
- [quickstart.md](./quickstart.md): walkthrough, targeted automated checks, Principle III procedure.

## Complexity Tracking

No constitution violation; nothing to justify.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| None | — | — |
