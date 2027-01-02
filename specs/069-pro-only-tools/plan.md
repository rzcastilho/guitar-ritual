# Implementation Plan: Pro tools and copied material

**Branch**: `feature/069-pro-only-tools` | **Date**: 2026-12-31 | **Spec**: [spec.md](./spec.md)

**Note**: This plan is the output of the `/speckit-plan` command for feature 069 (wave 013, item 002,
pro-only-tools).

## Summary

Put into effect the Pro-only capabilities that feature 057 recorded in `Fretmonk.Entitlements`
(speed trainer, Note Reader, clip and audio speed, adding backing audio, editing fretboard regions,
CAGED shapes and drawings), without hiding them, without interrupting practice and without
damaging Pro material a Free account already holds. No migration, no new tier value, no change for
Pro accounts (today: everyone).

Technical approach (details in [research.md](./research.md)):

- **One source** (R-01): every gate reads `Entitlements.capability?/2`; a new
  `Entitlements.locked_tools/1` derives the list of Pro capabilities the tier lacks (`[]` on Pro).
- **Server rule on stored material** (R-02, R-03): a pure module `Fretmonk.Exercises.ProMaterial`
  projects audio entries, the region and the marks, and `Exercise.changeset/3` refuses any write
  from a tier lacking the capability that is not "same as stored, or a removal". Baseline is the
  stored exercise on update, empty on create, the team template on customize. All or nothing, with
  a `pro` Gettext error naming the part.
- **Note Reader** (R-05): `Plans` op `set_tool` refuses turning `:note_reader` on without the
  capability; turning it off and keeping it stay allowed.
- **Copies** (R-04): plan duplicate/copy and template import already copy rows outside the user's
  changeset; tests pin that material and tools arrive whole.
- **Device** (R-06): `data-locked-tools` on the practice, plan and editor roots and `locked_tools`
  in the kept week; parsed once per mount; missing means nothing locked (Pro).
- **UI** (R-07, R-08): the Tag "Pro" (02 §8) beside each Pro control, which stays enabled; choosing
  it opens one inline Informational notice in the tool's own well (`role="status"`, no focus trap,
  never an overlay, never covering the timer), closed by Escape, a close button, another control,
  or a block change. It never calls the engine, players, recorder or the usage signal.

Assumptions recorded (spec ambiguity resolved here; rejected alternative in parentheses):

- Speed control stays Pro on copied clips and audio (spec Assumptions; making it material-bound).
- A manual-mode diagram with no marks is accepted by the server: only region and marks are Pro
  material; the screen still marks "Manual" as Pro on Free (refusing the mode server-side, which
  would make the stored `mode` a Pro part the spec does not list).
- Editing an audio entry's kind or loop default is a change and is gated by `:add_backing_audio`,
  the only audio-list capability (a new `:edit_backing_audio` capability, a new tier value).
- There is no "duplicate exercise" action in the product; FR-013's exercise duplicate holds
  vacuously and none is added (adding one, out of scope by FR-022).
- The explanation is an inline notice, not a dialog (a modal 02 §12 dialog, which traps focus and
  covers the timer).

## Technical Context

**Language/Version**: Elixir 1.20 / Erlang OTP 28, pinned in `mise.toml`; TypeScript for the
practice engine, players, plan board and fretboard editor (Node 24 from `mise.toml` for the build
and Vitest).

**Primary Dependencies**: Phoenix, Phoenix LiveView, Ecto/Postgrex, Gettext, the existing
`Fretmonk.Entitlements` (057) and 068 growth rules; Oban present, not used by this feature;
Playwright 1.65.2 (`@playwright/test` pinned to the image's version). No new dependency.

**Storage**: PostgreSQL 18 via Docker Compose (`compose.yaml`, service `db`, port 5432 on
localhost, `pg_isready` healthcheck, `docker compose up --wait`; psql/pg_dump/pg_restore through
`docker compose exec db`). No migration ([data-model.md](./data-model.md)). Device: the 065 kept week
in IndexedDB gains an optional `locked_tools` field.

**Testing**: ExUnit (contexts, changeset, controller, LiveView with `Phoenix.LiveViewTest` and
LazyHTML), Vitest (`assets/test/*.test.ts`), Playwright targeted runs with
`npm --prefix e2e run test:only -- <pattern>`, `scripts/check.sh fast` as final gate.

**Target Platform**: One Phoenix node (Linux) and evergreen desktop and mobile browsers, 320–1920
points wide.

**Project Type**: Web application (Phoenix monolith with LiveView screens and TypeScript hooks).

**Performance Goals**: A save comparison over up to 20 audio entries and tens of marks is a
linear pass in memory (well under 1 ms); choosing a Pro tool costs 0 timer seconds and 0 metronome
changes (SC-002); Principle III limits unchanged (no timing code touched).

**Constraints**: No server round trip per practice event (constitution II); offline practice
follows the last delivered tier (FR-018); tier never read from client input (FR-012); no price or
purchase (FR-004); WCAG AA, PT and EN (FR-020).

**Scale/Scope**: Up to 1,000 users / 100 concurrent; 3 screens changed (Practice session, Exercise
editor, Plan), no new route; ~2 new server modules/functions, 1 new client module, ~6 client views
touched.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- [x] **I. Practice never stalls** — The explanation is inline, never pauses or alters timer,
  metronome, players, recorder or session; the locked list is read once per mount so a tier change
  never interrupts a session; offline uses the kept week's list (R-06, R-07).
- [x] **II. Server durable, device timing/audio** — Gates for stored data run in the contexts on
  every write; device-only tools use the delivered list with no round trip; ownership checks
  unchanged (`get_exercise/2`, `fetch_block/2`).
- [x] **III. Timing and audio accuracy** — The metronome module (`metronome.ts`), the clip and
  audio controllers and `practice/engine.ts` are edited (T035–T037, T039), but only in their mode
  and rate selection and block-transition hooks: no scheduling, tick, timer, tuner or clip timing
  logic changes, and the locked trainer path stops before any engine call. Because those modules
  are touched, the existing timing and player specs (`practice-metronome-timing` and the other
  affected specs listed in T073) are re-run as targeted `test:only` runs; no new measurement needed.
- [x] **IV. Privacy and untrusted content** — No new data collected or published; choosing a Pro
  tool sends no usage signal (FR-023); audio addresses unchanged; publications unchanged.
- [x] **V. Accessible and bilingual** — "Pro" is a text Tag, control stays focusable with
  `aria-describedby`; explanation polite, no focus trap, Escape closes; refusal `role="alert"`;
  every string in Gettext domain `pro` and client catalog in PT and EN.
- [x] **VI. Agnostic specs, technical plan** — Spec stays behavioural; decisions here follow the
  stack table; no infrastructure added, simplest design (a comparison in the changeset).
- [x] **VII. Autonomous development** — Built by the autonomous tool; every assumption recorded in
  this plan; all verification automatable except the 1440/320 visual comparison (pre-merge).
- [x] **VIII. Design system conformance** — Built only from documented components (Tag and
  Informational notice of 02 §8, Neutral Limit notice of 068); the two Pro uses are recorded as
  variants in 02 §8 and per screen in 06-screens.md; screens and sections named below; conformance
  audit extended to the Free states.
- [x] **IX. Free practice, fair Pro** — Daily loop untouched (FR-005); copied material viewable and
  practicable; nothing deleted or altered at a tier change; all values from `Fretmonk.Entitlements`
  (`entitlements_single_source_test.exs` stays green); server enforces on every write; every
  account remains Pro.
- [x] **Technology Stack** — Elixir/Phoenix contexts, LiveView CRUD screens, TypeScript hooks with
  `phx-update="ignore"`, IndexedDB kept week, Gettext + client catalog; no deviation.
- [x] **Repository language** — All artifacts in en-US; UI strings in PT and EN catalogs only.
- [x] **Browser test rules** — Only targeted `test:only` runs and `scripts/check.sh fast` are
  scheduled; new specs named to land in existing groups (`practice-tools`, `practice`,
  `exercises`, `diagrams`, `plans`, `shell` for conformance), each adding a handful of tests, no
  group pushed past ~400 tests.
- [x] **Screen registry and audit (route tasks)** — N/A for new routes: no route is added or
  changed; the touched screens' rows in `06-screens.md` gain the Free states and the existing audit
  spec is extended.
- [x] **Wave 013 sales gate** — N/A: this feature opens no sales, shows no price and moves no
  account (FR-022).

### Screens touched (Principle VIII)

| Screen | Picture | Builds from |
|---|---|---|
| Practice session (`/practice`) | `docs/system-design/screens/session.png` | 02 §8 (Tag, Informational notice), 02 §2.3 (segmented control); 03 §8 (metronome well), §14 (clip/audio player), §30 (Note Reader well); 04 §4.4 (announcements), §4.5 (not relying on color), §5 (copy), §5.3 (speed formatter, unchanged) |
| Exercise editor (`/exercises/new`, `/exercises/:id`) | `docs/system-design/screens/exercise-editor.png` | 02 §8 (Tag, Informational notice, Limit notice); 03 §11–15 (fretboard region and manual blocks, audio rows), §27–29; 04 §4.4 (announcements), §4.5 (not relying on color), §5 (copy) |
| Plan (`/plan`, `/plan/:id`) | `docs/system-design/screens/plan.png` | 02 §2.1 (toggle chip), §8 (Tag, Informational notice); 03 §4, §29 (block tools); 04 §4.4 (announcements), §4.5 (not relying on color), §5 (copy) |

### Post-design re-check

All gates still pass after Phase 1: the contracts add no route, no table and no tier value; the
only device-side data is the delivered list, and the explanation is specified as in-flow DOM with
no focus trap.

## Project Structure

### Documentation (this feature)

```text
specs/069-pro-only-tools/
├── plan.md              # This file
├── research.md          # Phase 0 output
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/
│   ├── server-write-rules.md
│   ├── client-capabilities.md
│   └── ui-pro-tools.md
├── checklists/          # From specify/clarify
└── tasks.md             # Phase 2 output (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── entitlements.ex                 # + locked_tools/1
├── exercises.ex                    # create/update pass the baseline (stored, empty, template)
├── exercises/
│   ├── exercise.ex                 # changeset calls ProMaterial.validate/3
│   └── pro_material.ex             # NEW: projection + comparison rules
└── plans.ex                        # set_tool refuses note_reader on without capability

lib/fretmonk_web/
├── controllers/practice_week_controller.ex   # + locked_tools in the week body
├── live/practice_live.ex                     # + data-locked-tools
├── live/plan_live.ex                         # + data-locked-tools
├── live/exercise_editor_live.ex              # + data-locked-tools, pro refusal notice
└── components/exercise_components.ex         # Pro tag on audio add/rows

assets/js/
├── pro_tools.ts                    # NEW: parse, Pro tag, inline explanation
├── practice/{render,engine,host,kept_week,note_reader}.ts
├── clip_player/view.ts, audio_player/view.ts
├── plan/render.ts
├── fretboard/{editor,view}.ts
└── i18n/locales/{en-US,pt-BR}.json # pro.* keys

priv/gettext/{en,pt_BR}/LC_MESSAGES/pro.po (+ priv/gettext/pro.pot)
docs/system-design/02-components.md, 06-screens.md

test/fretmonk/          # entitlements_test, exercises/pro_material_test, exercises_pro_material_test, plans_pro_tools_test
test/fretmonk_web/      # controller and LiveView tests
assets/test/            # pro_tools.test.ts and view tests
e2e/tests/              # practice-metronome-pro, practice-pro-tools, exercises-pro-material,
                        # fretboard-pro-material, plan-pro-note-reader; design-conformance-free-limits extended
```

**Structure Decision**: The existing Phoenix monolith layout is kept: server rules in the
`Fretmonk` contexts under `lib/fretmonk/` (`entitlements.ex`, `exercises/`, `plans.ex`), screen
wiring in `lib/fretmonk_web/live/` and `lib/fretmonk_web/controllers/`, client behaviour in
`assets/js/` (one new module `pro_tools.ts`), translations in `priv/gettext/` and
`assets/js/i18n/locales/`, tests in `test/`, `assets/test/` and `e2e/tests/`. No new directory.

## Complexity Tracking

No constitution violation. Recorded decisions with a rejected alternative:

| Decision | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Compare against stored material in the changeset (`ProMaterial`) | FR-009/FR-010: keep Pro parts byte-for-byte, refuse changes by any route, all or nothing | Stripping Pro fields from Free params hides stale changes instead of refusing them |
| Send the *locked* list, not the granted set | FR-018: absence must mean Pro | Granted set would lock everything on a failed or missing read |
| Inline notice instead of dialog | FR-003: never cover the timer, no focus trap | A modal dialog traps focus and overlays the session |
| Speed control Pro on copied media | Spec default (brief open question) | Material-bound speed would need a per-item flag; reversible by one capability change |
