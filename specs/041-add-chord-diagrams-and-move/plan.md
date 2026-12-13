# Implementation Plan: Chord Diagrams and Material/Tools Split

**Branch**: `feature/041-add-chord-diagrams-and-move` | **Date**: 2026-12-13 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/041-add-chord-diagrams-and-move/spec.md` (GitHub
issue #79; design source merged in `df13ca9`, "docs(design): chord diagrams; fretboard and chords
as exercise material")

## Summary

An exercise gains an ordered list of up to 12 **chord diagrams**. They are stored as one
`exercises.chords` jsonb column (`NOT NULL DEFAULT '[]'`, with a database check on the length).
Each element is a self-describing map:
- `name`;
- `starting_fret`;
- six `strings` from the 6th to the 1st, each `muted`, `open` or `fretted` with a `row` and an
  optional `finger`;
- an optional `barre`.

A pure module `Fretmonk.Exercises.Chords` validates every FR-002 rule on the server, the same way
`Fretmonk.Exercises.Fretboard` does.

**Editor.** Authoring happens in a new TypeScript `ChordEditor` LiveView hook (`assets/js/chords/`).
It works like the existing fretboard and tablature editors:
- It responds immediately and writes the list (never the draft) into a hidden
  `exercise[chords]` input.
- It reports draft changes to `ExerciseEditor`, so the exercise is marked unsaved.
- It persists only through the exercise's explicit, all-or-nothing Save, with the
  unchanged stale-tab check.

**Rendering.** One SVG renderer draws the chord box at the small (150), session (190) and editor
(≤ 300) sizes. Each box is a single `role="img"` whose label is built from the `chord.alt.*`
strings.

**Session.** The material card shows, in order:
1. tablature;
2. chords;
3. fretboard, which now appears whenever the exercise has a diagram and no tool is needed;
4. video clips;
5. audio.

The tools card drops its tabs and shows every switched-on built tool at once as wells (base 300,
max 520). The fretboard panel and its empty notice leave the tools card.

**Tools model.** `Plans.Tool` keeps `fretboard_scales` storable, so old rows keep loading and the
database check is untouched. It becomes non-settable, and a new `Tool.readable/1` filters it on
every read path:
- practice and plan payloads;
- plan, block, gallery and publication copies;
- new and existing publication snapshots (including the "unpublished changes" comparison);
- the data export.

No stored row is rewritten (C-17). The plan block editor renders only the built chips, which today
means the metronome alone (C-19).

**Copies and exports.** Chords travel through every explicit copy and serialization path:
- template customization;
- gallery and team plan copies;
- publication snapshots (key emitted only when non-empty, so existing publications stay
  "unchanged");
- data export (additive `chords` array, format version still 1);
- team content input;
- account deletion, through the existing FK cascade.

**Lists and strings.** The shared material summary adds "N chords" (localized) for the exercise list and the
published plan. Strings:
- the 46 new design strings, `editor.chords.limit` and two server error keys are added in PT and
  EN;
- two strings are reworded;
- `practice.tool.fretboard_scales` and `plan.block.fretboard` are removed.

**Assumptions taken where the spec leaves a technical choice** (rejected alternatives are in
research.md):

- Chords are stored as a jsonb column on `exercises`, not in a child table and not as
  `embeds_many` (R-01).
- The stored shape uses explicit state objects and real string numbers for the barre. The editor
  source's packed `-1/0/row` arrays are not used (R-02).
- The server reports one generic error per list (`chords.error.invalid` / `chords.error.limit`).
  The specific name/empty messages are client-side (R-03).
- Draft-only edits mark the exercise unsaved through a `draftTouched` flag carried on the
  `fm:chords-change` event (R-05).
- The snapshot omits `"chords"` when the list is empty, and the comparison ignores legacy tools.
  Together these avoid false "unpublished changes" on existing publications (R-07, R-12).
- The settable tool set on the server is metronome, tuner and recorder (the model, C-19). The
  client offers only the metronome chip (R-08).
- The spec says "the generic fallback scale is removed", but no such scale exists in the current
  code. Today's fallback is the `fretboard.empty` notice in the tools panel, and it goes away with
  the panel: no fretboard block is shown without a diagram (R-10).
- Chord presets live in `assets/js/chords/presets.ts`, not in the music-theory module. They are
  fixed fingerings from the design source, with no pitch computation (R-04).

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5 (`mise.toml`); TypeScript (hooks in
`assets/js/`, checked by `npm run typecheck`) built with Node 24.23 (`mise.toml`).

**Primary Dependencies**: Phoenix 1.8 + Phoenix LiveView (versions in `mix.lock`), Ecto/Postgrex,
Jason and Gettext. Oban is present but unused here (no job). There is no new Elixir or npm
dependency: the chord box is plain SVG and DOM.

**Storage**: PostgreSQL 18 via Docker Compose:
- `compose.yaml`, service `db`, `localhost:5432`, with a `pg_isready` healthcheck;
  `docker compose up --wait db` returns once it accepts connections.
- `psql`, `pg_dump` and `pg_restore` run through `docker compose exec db`.
- One migration, `add_chords_to_exercises`, generated with
  `mix ecto.gen.migration add_chords_to_exercises`. It adds the
  `exercises.chords jsonb NOT NULL DEFAULT '[]'` column and the check `exercises_chords_valid`
  (data-model.md § 1).
- `plan_blocks` and publication contents are not migrated (C-17).

**Testing**:
- ExUnit: `Fretmonk.DataCase`, `FretmonkWeb.ConnCase`, `Phoenix.LiveViewTest` and `LazyHTML`.
- Vitest with happy-dom (`assets/vitest.config.ts`, tests in `assets/test/`).
- Playwright 1.65.2 (`e2e/`, with `@playwright/test` pinned to the image's `1.65.2`) against the
  real app and the Compose database. This includes the shared conformance audit
  (`e2e/support/conformance.ts`).
- `mix precommit` is the final gate. It includes `gettext.extract --check-up-to-date`.

**Target Platform**: one Linux application node plus managed PostgreSQL; evergreen browsers 320–1920
points wide, in both themes.

**Project Type**: Phoenix web application, a single Mix project (`lib/`, `assets/`, `priv/`,
`config/`, `test/`, `e2e/`).

**Performance Goals**:
- Every editor interaction re-renders on the client in one frame: no server round trip per cell
  (constitution stack row "Tablature and fretboard editors").
- Session material draws from data already loaded, so it adds no request and works offline after
  load (Principle I).
- An author adds a preset chord and saves in under 1 minute (SC-001).

**Constraints**:
- The chord list is saved only with the exercise's all-or-nothing Save, under the existing stale
  check.
- Limits: at most 12 chords; name at most 30 codepoints, trimmed; starting fret 1–15.
- Legacy `fretboard_scales` values are never rewritten and never read.
- No false "unpublished changes" state on existing publications.
- The export format version is unchanged.
- Every new string exists in PT and EN.
- 44-point targets, no horizontal scroll at 320, no data colours, `--fm-*` tokens only.

**Scale/Scope**:
- Volume: ≤ 1,000 users and ≤ 100 concurrent; ≤ 12 chords × ~400 bytes per exercise.
- 1 new column and 1 new server module.
- 1 new client folder (5 files) and 1 new hook.
- 4 changed screens (exercise editor, practice session, plan block editor, exercise list) plus
  the read-only template and published-plan material.
- About 10 copy and read paths are touched. No new route.

All Technical Context items are resolved. research.md R-01 to R-19 records each decision, and no
open question remains.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.5.0. Result before Phase 0: **PASS**. Result after Phase 1: **PASS** (no change).

- [x] **I. Practice never stalls**: chords and the fretboard render from the session payload that
  is already in memory. Each material block renders inside `try/catch`, so a drawing error never
  reaches the timer (R-10). Legacy tool values are filtered before the client sees them, and the
  client also ignores unknown values (R-07, R-09). There is no new network dependency.
- [x] **II. Durable data on the server; owner checks**: chords live in PostgreSQL on the exercise
  row. They are written only through `create_exercise`/`update_exercise` with the existing scope,
  ownership and `lock_version` checks. Other users reach them only through gallery publications.
  Timing and audio code is untouched.
- [x] **III. Timing and audio accuracy**: N/A. The metronome engine, timer, clips and audio are not
  changed. Only the tools card's layout around the metronome panel changes, from tabs to a well, and
  the existing metronome timing tests are kept green.
- [x] **IV. Privacy and untrusted content**: chord names are user text rendered only as text nodes
  or `aria-label` values, never as HTML. The server validates length and shape. No new personal
  data, no notes or tempo log in publications. Chords are exercise content, which is already
  publishable and exportable to its owner.
- [x] **V. Accessible and bilingual**:
  - Every chord control is a native button with an accessible name and `aria-pressed`, at
    44 points.
  - The error is in `role="alert"`, and boxes expose one `role="img"` text alternative.
  - Chord state is not conveyed by colour: markers are ○/× glyphs and the label is text.
  - The editor reflows at 320.
  - All strings are in PT and EN catalogs (R-15, R-17, contracts/ui.md § 6–7).
- [x] **VI. Agnostic specs; simplest solution**: technical choices live only here and in
  research.md. The design adds one column and one pure validator, reuses the proven hidden-input
  hook pattern, and filters legacy values instead of running a data migration. No service, cache,
  job or dependency is added.
- [x] **VII. Autonomous development**: plan, contracts and quickstart give concrete ids, shapes
  and rules, and every acceptance scenario is automatable in ExUnit, Vitest or Playwright. The
  1440-point picture comparison and the 320 visual check go to "Pre-merge manual verification".
- [x] **VIII. Design system conformance**:
  - **Components.** Built from documented components: 03 §27 (tools wells), §28 (chord box, editor
    and list), §29 (material order); 02 toggle chip, segmented control (pressed-button form),
    stepper, card/well, text field.
  - **Tokens.** `--fm-*` tokens only; any missing chord or tool geometry value is added to
    `tokens.json` and regenerated into `tokens.css` first (R-06, R-09).
  - **Variants and components.** Chord box sizes are the documented variants. No new component
    beyond 03 §28.
  - **Registry.** The registry rows and states in `06-screens.md` are updated, and the §8 tabs
    note is replaced (R-18).
  - **Audit.** The conformance-audit visits gain the chord states.
  - **Formatters.** No new data format: the fret number is a plain integer, not a §5.3 format.
- [x] **Technology Stack**:
  - Elixir + Phoenix contexts (`Exercises`, `Plans`, `Publications`, `Gallery`, `Templates`,
    `DataExport`), LiveView for CRUD screens.
  - The editor is a client component that saves through the explicit exercise Save, as the stack
    row allows. The practice engine stays a TypeScript hook with `phx-update="ignore"`.
  - PostgreSQL, Gettext plus the client catalog in PT and EN.
  - The music-theory module is not involved, because chord boxes carry no theory (R-04). No
    deviation.
- [x] **Repository language**: all artifacts are in en-US. Portuguese appears only in
  `priv/gettext/pt_BR`, `assets/js/i18n/locales/pt-BR.json` and
  `docs/system-design/strings.pt-BR.json`.
- [x] **Workflow gates**:
  - Tooling is already declared (`.autonomous.toml`, `mise.toml`, `compose.yaml`).
  - Server domain logic (`Chords`, `Tool.readable/1`, copy paths) is covered by ExUnit, and the
    client chord model by Vitest.
  - A task updates the touched routes' registry rows and audit entries.
  - Each screen names its picture and sections (table below).
  - No timing or audio change needs a Principle III demonstration.

### Screens touched (Principle VIII, workflow rule)

| Screen | Route | Picture | Builds from |
|---|---|---|---|
| Exercise editor (new chord section; summary "Chords" row; reworded fretboard intro) | `/exercises/new`, `/exercises/:id` | `docs/system-design/screens/exercise-editor.png` (source `screens/source/Exercicio.dc.html`) | 03 §28.1–28.5 (chord data, box, text alternative, editor, list), §28.6 (summary row), §11–15 (existing editor sections); 02 toggle chip (64–79), segmented control (89–111, pressed-button form), stepper (126–136), card/well (138–156), text field + error (113–124); 04 §3.1–3.2 (unsaved/saving states), line 148 (pressed state) |
| Practice session (tools wells, no tabs; material card with chords and fretboard) | `/practice` | `docs/system-design/screens/session.png` (source `Sessao.dc.html`) | 03 §27 (tools row), §28.4 (session chords), §29 (material order), §5–15 (existing session); 02 card/well |
| Plan block editor (metronome chip only) | `/plan`, `/plan/:id` | `docs/system-design/screens/plan.png` (source `Main.dc.html`) | 03 §1–4 (block editor), §29 (three tools, no fretboard); 02 toggle chip |
| Exercise list (material column counts chords) | `/exercises` | `docs/system-design/screens/exercise-list.png` (source `Exercicios.dc.html`) | 03 §16, §28.6 |
| Template view and published plan (read-only chords in the material, summary line) | `/exercises/:id` (template), `/gallery/plans/:key`, `/gallery/publications/:id` | `docs/system-design/screens/published-plan.png` (source `Publicacao.dc.html`) | 03 §21–22, §28.2 (session size), §28.6 |

`06-screens.md` updates (R-18):
- §2: add 03 §27–29 to these rows.
- §3: add the editor chord states (empty list, list with an edited card, limit, name/empty errors,
  barre on, starting fret above 1) and the session states (chords plus fretboard without any
  tool).
- §8 "Practice": replace the tabs sentence with "every switched-on tool shows at once as a well;
  no tabs (03 §27)".

## Project Structure

### Documentation (this feature)

```text
specs/041-add-chord-diagrams-and-move/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01 … R-19
├── data-model.md        # Phase 1: exercises.chords, chord shape, client draft transitions, tools sets, snapshot/export
├── quickstart.md        # Phase 1: run and validation guide
├── contracts/
│   ├── contexts.md      # Chords, Exercises, Plans.Tool, Plans, Gallery, Snapshot, DataExport, Templates, editor LiveView/components
│   └── ui.md            # DOM ids, hook events, session/plan/list contracts, design→app string-key mapping
├── checklists/          # from specify/clarify (existing)
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── exercises/chords.ex                  # NEW: decode/normalize/valid_chord?/put_change (R-03)
├── exercises/exercise.ex                # CHANGED: field :chords, virtual :chord_count, put_chords/1, check_constraint
├── exercises.ex                         # CHANGED: chord_count in list query; material_payloads/1 + chords
├── plans/tool.ex                        # CHANGED: settable [:metronome,:tuner,:recorder]; readable/0,1
├── plans.ex                             # CHANGED: day_blocks chords + readable tools; block_view; copy_blocks SQL; block duplicate; insert_copy chords
├── gallery.ex                           # CHANGED: locked_blocks readable; locked_templates chords; material chords count
├── publications.ex                      # CHANGED: compare against Snapshot.readable/1 (:291, :487)
├── publications/snapshot.ex             # CHANGED: exercise "chords" when non-empty; template/1; detail_exercise; tools/1; readable/1
├── data_export.ex                       # CHANGED: exercise "chords"; block tools readable
├── templates.ex                         # CHANGED: display_attrs chords
└── templates/{input.ex,material_input.ex,material.ex}   # CHANGED: chords field, validation, comparison

lib/fretmonk_web/
├── live/exercise_editor_live.ex         # CHANGED: chords params, baseline, recover, template_values, chords:stored
├── components/exercise_components.ex    # CHANGED: chord_section/1 (new), summary row, material_view chords, material_text chords
├── fretboard_catalog.ex                 # CHANGED: drop plan.block.fretboard; declare dynamic chord keys if any
└── controllers/test_support_controller.ex   # CHANGED: seed chords; still seed legacy fretboard_scales

assets/js/
├── chords/{model.ts,presets.ts,alt.ts,view.ts,editor.ts}   # NEW (R-04, R-06)
├── app.ts                               # CHANGED: register ChordEditor
├── exercise_editor.ts                   # CHANGED: chordsDirty + draftTouched; summary row; materialParts chords
├── material_view.ts                     # CHANGED: data-chords part
├── practice/{material.ts,engine.ts,render.ts,session.ts}   # CHANGED: material order, fretboard as material, wells, ToolKey
├── plan/{render.ts,board.ts,model.ts}   # CHANGED: PLAN_TOOL_CHIPS = ["metronome"], no fretboard chip
└── i18n/locales/{pt-BR,en-US}.json      # CHANGED: new/removed keys
assets/css/app.css                       # CHANGED: chord box, editor, list, tool wells (tokens only)

priv/repo/migrations/<ts>_add_chords_to_exercises.exs   # NEW (mix ecto.gen.migration add_chords_to_exercises)
priv/gettext/{default.pot,errors.pot,en/LC_MESSAGES/*.po,pt_BR/LC_MESSAGES/*.po}   # CHANGED
docs/system-design/{03-domain-components.md,06-screens.md,strings.en-US.json,strings.pt-BR.json}   # CHANGED
docs/system-design/{tokens.json,tokens.css}   # CHANGED only if a chord/tool geometry token is missing

test/fretmonk/exercises/chords_test.exs  # NEW
test/fretmonk/{exercises_test,plans_test,gallery_test,publications_test,data_export_test,templates_test,team_content_test,accounts_test}.exs   # CHANGED
test/fretmonk_web/live/{exercise_editor_live_test,exercises_live_test,plan_live_test,practice_live_test}.exs   # CHANGED
test/fretmonk_web/{exercise_components_test,catalog_coverage_test}.exs   # CHANGED
test/support/{exercises_fixtures,plans_fixtures,publications_fixtures}.ex   # CHANGED: chord and legacy-tool fixtures
assets/test/chords_{model,alt,view,editor}.test.ts   # NEW
assets/test/{practice_material,practice_render,practice_session,practice_engine,plan_render,plan_board,exercise_editor,material_view,catalog}.test.ts   # CHANGED
e2e/tests/chords-{editor,practice,a11y,layout,copy}.spec.ts   # NEW
e2e/tests/{fretboard-practice,fretboard-layout,fretboard-a11y,audit-052-layout,practice-tools,plan-block}.spec.ts   # CHANGED
e2e/support/{chords.ts (NEW),practice.ts,conformance.ts}       # CHANGED: chord helpers; toolTab → well helper; audit visits
```

**Structure Decision**: a single Phoenix project, as in every prior feature. Code goes in these
existing directories:
- Server domain code: `lib/fretmonk/exercises/`, `lib/fretmonk/plans/`,
  `lib/fretmonk/publications/` and `lib/fretmonk/templates/`, plus the context files in
  `lib/fretmonk/`.
- Web code: `lib/fretmonk_web/live/`, `lib/fretmonk_web/components/` and
  `lib/fretmonk_web/controllers/`.
- Client code: `assets/js/` (new subfolder `assets/js/chords/`, beside the existing
  `assets/js/fretboard/` and `assets/js/tablature/`) and `assets/css/`.
- Migration: `priv/repo/migrations/`. Catalogs: `priv/gettext/` and `assets/js/i18n/locales/`.
- Server tests: `test/fretmonk/`, `test/fretmonk_web/` and `test/support/`. Client tests:
  `assets/test/`. Browser tests: `e2e/tests/` and `e2e/support/`.
- Design records: `docs/system-design/`.

All parent directories exist today. Only `assets/js/chords/` is new.

## Phase 0 and Phase 1 outputs

- [research.md](research.md):
  - R-01 storage
  - R-02 chord shape
  - R-03 server validation
  - R-04 client modules and hook
  - R-05 unsaved state
  - R-06 renderer and tokens
  - R-07 tool sets and read paths
  - R-08 plan chips
  - R-09 tools wells
  - R-10 material order
  - R-11 copy paths
  - R-12 snapshot compatibility
  - R-13 export
  - R-14 material summary
  - R-15 strings
  - R-16 tests
  - R-17 accessibility
  - R-18 docs
  - R-19 out of scope
- [data-model.md](data-model.md), [contracts/contexts.md](contracts/contexts.md),
  [contracts/ui.md](contracts/ui.md), [quickstart.md](quickstart.md).

### Requirement traceability

| Requirement | Where |
|---|---|
| FR-001, FR-002, FR-004 | R-01, R-02, R-03; data-model § 1; `Exercises.Chords` |
| FR-003 | data-model § 1.5, § 7; ui.md § 1 (`#chord-add`, `#chord-limit`) |
| FR-005, FR-023 | R-11, R-12, R-13; contexts.md § 4–8 |
| FR-006, FR-007, FR-008 | R-04, R-05; data-model § 2; ui.md § 1 |
| FR-009 | ui.md § 1 summary card |
| FR-010, FR-011, FR-022 | R-06, R-17; `assets/js/chords/view.ts`, `alt.ts` |
| FR-012, FR-013 | R-10; ui.md § 3 material card |
| FR-014, FR-020 | R-09; ui.md § 3 tools card; `06-screens.md` §8 |
| FR-015 | R-07, R-08; ui.md § 4 |
| FR-016 | R-07 read-path table; R-12; R-13 |
| FR-017 | R-14; ui.md § 5 |
| FR-018, FR-019 | R-15; ui.md § 7 |
| FR-021 | R-06, R-16 layout specs; Pre-merge manual verification |

### Notes for `tasks`

- **Order of work.**
  1. Migration, then `Exercises.Chords` with ExUnit.
  2. `Exercise` changeset and context.
  3. `Tool.readable/1` and the read paths, with ExUnit per path (US3 server).
  4. Copy and serialization paths: snapshot, gallery, export, templates (US4).
  5. Client `chords/` model, alt text and view with Vitest.
  6. `ChordEditor` hook, editor LiveView and components (US1).
  7. Practice material and tool wells (US2, US3 client).
  8. Plan chips.
  9. Material summary and strings (US5).
  10. Playwright.
  11. Docs (`06-screens.md`, 03 §28 limit note, strings files).
- **Registry and audit.** A task updates the `06-screens.md` §2 registry rows and the
  `e2e/support/conformance.ts` audit visits for `/exercises/new`, `/exercises/:id`, `/practice`,
  `/plan/:id` and `/exercises`, covering the chord and tool-well states in both themes at 1440
  and 320.
- **Existing e2e specs.** The specs that seed `tools: ["fretboard_scales"]` are rewritten:
  - the fretboard now shows as material with no tool;
  - one spec keeps the legacy seed to prove it runs with no error (SC-004).
- **PR description.** The pull request description states the C-17 choice: legacy values are kept
  and ignored on read.
- **Manual checks.** The 1440-point picture comparison and the 320 visual check go under
  `### Pre-merge manual verification`, never as checkbox tasks.

## Complexity Tracking

There is no constitution violation to justify. Recorded design choices a reviewer could question:

| Choice | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| jsonb column for chords instead of a child table | Chords have no identity, are saved whole with the exercise and are copied in ~10 places (R-01) | A table adds positions, `cast_assoc` and an extra copy step per path, with no query need |
| `Tool.readable/1` applied on every read path, instead of a data migration | C-17 / 03 §29: stored rows are not rewritten, and publication content is frozen | A migration rewriting `plan_blocks.tools` and snapshots is destructive and changes published content |
| Snapshot omits `"chords"` when empty; comparison uses `Snapshot.readable/1` | Prevents every existing publication from reporting "unpublished changes" on release (R-12) | Always emitting `"chords": []` or bumping `"v"` breaks the 038/040 change detection |
| Server settable set `[:metronome, :tuner, :recorder]` while the client offers only the metronome | C-19: the model's settable set is three tools, chips only for built tools | Server-side `[:metronome]` would force a server change in wave 007 and contradict C-19's model statement |
| Draft dirtiness carried as an event flag beside the baseline comparison | C-9: draft edits mark the exercise unsaved, yet the draft is never stored | Serializing the draft into the form would make Save and Recover persist or resurrect it |
| Generic server errors (`chords.error.invalid`/`limit`) instead of per-field messages | The client blocks every invalid chord before it joins the list; a server error implies a tampered or stale client | Per-field server messages duplicate client copy for paths users cannot reach |
