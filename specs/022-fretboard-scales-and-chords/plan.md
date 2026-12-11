# Implementation Plan: Fretboard: scales, chords and degrees

**Branch**: `feature/022-fretboard-scales-and-chords` (feature id `022-fretboard-scales-and-chords`, backlog `003-exercise-material/002-fretboard-scales-and-chords`) | **Date**: 2026-12-10 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/022-fretboard-scales-and-chords/spec.md`

## Summary

Each exercise can carry one fretboard diagram (scale, chord/arpeggio, or scale + chord layers)
with a twelve-interval degree grid, shortcuts, string toggles, note text, left-handed mirror,
legend and status line. The diagram is edited in the exercise editor and shown in the practice
session's new "Fretboard & scales" tool tab, cropped to the frets used. The app is Phoenix 1.8 /
LiveView on Elixir 1.20.5, OTP 28.5 and Node 24.23 from `mise.toml`, with PostgreSQL 18 as compose
service `db`. The approach follows the 021-tablature precedent end to end.

**Storage.** One nullable `jsonb` column `exercises.fretboard` holds the whole normalized
configuration; `NULL` is Blank, so every existing exercise and template is Blank with no data
migration (R-01, R-02).

**One theory source.** Scale and chord formulas (interval sets and spelling overrides) live in
`assets/js/music/formulas.json`. The shared TypeScript module `assets/js/music/theory.ts` imports
it and computes every position, label, family, count, crop and name for the editor and the
session. The server module `Fretmonk.Exercises.Fretboard` reads the same file at compile time only
to validate ids and normalize extras/highlights against the base (R-03, R-04).

**Editor.** A new `FretboardEditor` hook (`phx-update="ignore"`) inside `#exercise-form` renders all
controls and the board client side, applies pure transitions from `assets/js/fretboard/model.ts`,
and writes the serialized value to a hidden `exercise[fretboard]` input. The existing explicit
Save, stale-tab Overwrite, failure retry, form recovery and leave guard therefore apply unchanged
(R-05, R-06). The tuning control stays in the Tablature section; its warning now also fires for a
non-Blank diagram, and a `fm:tuning-change` event recomputes the diagram (R-10).

**Practice and Plan screen.** The practice `load` reply carries the stored configuration plus the
tuning per block; the session computes the diagram on the device, so it stays visible offline
(R-11). `Plans.Tool` makes `fretboard_scales` settable and the Plan screen gets a second tool chip
(R-12). The library material line, the editor summary and the plan copy include the diagram (R-13).

No new Hex or npm dependency, no new table, no job.

**Headless assumptions** (details in Complexity Tracking): in layers, the chord's spelling overrides
apply and scale-only columns use the default labels; interval symbols are language-neutral
notation, not catalog text; design 03 § 11's "each fret is a button" yields to the spec's
one-tab-stop keyboard model.

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; TypeScript ~5.9 bundled by esbuild 0.25.4 on Node 24.23.0. All versions come from `mise.toml` and are unchanged.

**Primary Dependencies**: Existing only — Phoenix 1.8 and Phoenix LiveView 1.2 (hooks with `phx-update="ignore"`, `push_event`, `phx-auto-recover`); Ecto SQL 3.15 (`:map` field on `jsonb`, check constraints); Jason; Gettext ~> 1.0 and the client catalog `assets/js/i18n`; Vitest 3 with happy-dom; Playwright 1.65.2 (`@playwright/test` pinned to the image's 1.65.2) with `@axe-core/playwright`. Oban is present but unused here: nothing needs retry-until-confirmed.

**Storage**: PostgreSQL 18 as compose service `db` on `localhost:5432` with a `pg_isready` healthcheck (`docker compose up --wait` returns only when it accepts connections); `psql`, `pg_dump`, `pg_restore` via `docker compose exec db`. One migration adds `exercises.fretboard jsonb NULL` with one `CHECK` ([data-model.md](./data-model.md) § 1). Backup/restore scripts unchanged.

**Testing**: ExUnit (DataCase, ConnCase, LiveViewTest) against compose `db`; Vitest for `music/theory` (exhaustive SC-001 sweep), `fretboard/model`, `fretboard/view`, `fretboard/editor`, and the extended `tablature_editor`, `exercise_editor`, `practice_session`, `practice_engine`, `plan_board`, `catalog` suites; Playwright 1.65.2 with axe against the `e2e` build (`scripts/e2e/start_prod.sh`). Entry point `scripts/check.sh`; `mix precommit` before handover ([quickstart.md](./quickstart.md)).

**Target Platform**: Linux container (`mix release`) on one node with managed PostgreSQL; desktop, tablet and phone browsers from 320 to 1920 points wide.

**Project Type**: Web application — the single Phoenix/LiveView project at the repository root, client TypeScript in `assets/`.

**Performance Goals**: Every editor change repainted within 0.2 s (SC-003): pure transitions, then a re-render of at most 108 positions, 12 grid columns and the legend, with no server round trip. Practice adds < 1 KB per block to the `load` reply and zero requests per block focus.

**Constraints**: No round trip per edit; explicit all-or-nothing Save; server refuses invalid values and stores the normalized form; owner check through the exercise; diagram visible offline once the session has loaded (Principle I); every note always has text, no "none" label (Principle V); WCAG AA with keyboard operation; only `--fm-*` tokens (Principle VIII); no inline scripts; configuration never logged.

**Scale/Scope**: Constitution target of 1 node, ≤ 1,000 users, ≤ 100 concurrent. Per diagram: 6 strings × 18 frets = 108 positions max; 12 roots × 12 scales, 12 roots × 16 chords, 3 tunings. This feature adds 1 migration; 1 new Elixir module (`Fretboard`); about 9 changed Elixir modules (`Exercise`, `Exercises`, `Plans`, `Plans.Tool`, `Gallery`, `ExerciseEditorLive`, `exercise_components.ex`, `plan_live.ex` if needed, config); 1 data file + 3 new TS modules (`formulas.json`, `fretboard/model.ts`, `fretboard/view.ts`, `fretboard/editor.ts`); about 8 changed TS modules (`music/theory.ts`, `tablature/editor.ts`, `tablature/model.ts`, `exercise_editor.ts`, `practice/session.ts`, `practice/engine.ts`, `plan/render.ts`, `plan/board.ts`, `app.ts`); about 110 catalog keys per locale; 10 size tokens; 5 Playwright specs.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Checked against constitution v1.4.2. Pre-research and post-design results are the same:
**PASS**, with no unjustified violations. Interpretations made headless are recorded in
Complexity Tracking.

**Principles**

- [x] **I. Practice never stalls.** The session diagram is computed on the device from the `load` reply already in memory; block focus and tool changes make no request, and the panel render is guarded so an error never reaches the timer (R-11; Playwright offline spec).
- [x] **II. Durable data on the server, timing on the device.** The configuration is durable exercise data in PostgreSQL, written only by the scope-checked exercise save; the server validates and normalizes it (R-04). Editing runs on the device with no per-event round trip. No timing or audio is involved.
- [x] **III. Timing and audio accuracy.** N/A — the feature plays nothing and touches no metronome, timer, tuner, clip or recorder, so no Principle III limit applies.
- [x] **IV. Privacy and untrusted content.** The configuration holds only enumerated ids, integers and booleans, validated server side and rendered with `textContent`/HEEx escaping; `"fretboard"` is added to `filter_parameters` and to the log sentinel test; no measurement events; publications do not exist yet (R-16).
- [x] **V. Accessible and bilingual by construction.** Board is one tab stop with arrow-key focus and a name per position; every control is a named button with `aria-pressed` for toggles, disabled grid buttons say why; session board is `role="img"` with a description; every note carries text plus filled/hollow mark plus legend (no color-only meaning, no "none" label); 44-pt targets everywhere including degree-grid buttons (Principle V overrides the 40 pt of design 04 § 4.2, which T077 updates); only board cells are exempt, with the arrow-key alternative; board and grid scroll in their own box at 320; all strings in Gettext or the client catalog for EN and PT with plurals (R-09, R-14).
- [x] **VI. Agnostic specs, technical decisions in the plan.** `spec.md` stays technology-free; choices are here and in research.md. Simplest fit: one column on an existing row, no new table, dependency or job (R-01).
- [x] **VII. Autonomous development by default.** Built by the autonomous tool; every FR and scenario maps to an ExUnit, Vitest or Playwright check (traceability below); picture comparison, grayscale judgment and the SC-002 timing with a person are listed for the operator (quickstart § 4), not as tasks.
- [x] **VIII. Design system conformance.** Follows 03 § 11–12 and `Exercicio.dc.html` / `Sessao.dc.html`; reuses the existing degree, instrument, diagram-font and string-off tokens; the 10 missing fretboard sizes are added to `tokens.json` first, then written into both `tokens.css` copies by hand because no generator exists (departure from "regenerated", recorded in Complexity Tracking; `design_tokens_test.exs` keeps them identical); selection is `bg.selected` + `accent.default` border; § 11–12 and `06-screens.md` updated in the same PR; Playwright layout specs check overflow, targets and scroll boxes (R-15).

**Technology Stack**

- [x] **Backend.** Elixir + Phoenix; the diagram is part of the existing `Fretmonk.Exercises` context, the copy and payload stay in `Fretmonk.Plans`/`Fretmonk.Gallery`.
- [x] **Database.** PostgreSQL 18 `jsonb` + `CHECK`. Full-text search N/A (gallery only).
- [x] **CRUD screens.** Exercise editor and Plan screen stay LiveViews; the fretboard is a client hook inside the editor (the stack's "client component" for fretboard editors).
- [x] **Practice engine.** The fretboard panel is built by the existing TypeScript `PracticeEngine` hook (`phx-update="ignore"`, `disconnected`/`reconnected` unchanged), no round trip.
- [x] **Metronome, Tuner, Recorder, Video.** N/A — untouched by this feature.
- [x] **Offline queue (IndexedDB).** N/A — viewing a diagram produces no practice facts; editing is library data saved with the exercise.
- [x] **Tablature and fretboard editors.** Client component with immediate response; persistence through the explicit exercise Save the spec requires, as the stack row allows since constitution 1.4.2 (clarifying PATCH amendment made in this PR).
- [x] **Music theory.** `assets/js/music/theory.ts` remains the single shared module (scales, chords, degrees, tunings) used by editor and session; its formula data file is also read by the server for validation only (R-03).
- [x] **Background jobs.** Oban unchanged; N/A, nothing needs retry-until-confirmed.
- [x] **Identity.** The 002 `Scope` is reused; ownership comes from the exercise.
- [x] **Languages.** Server strings in Gettext (pt-BR `.po`); client strings in `assets/js/i18n/locales/{en,pt-BR}.json` with plurals.
- [x] **Deployment.** One node + managed PostgreSQL; one additive migration; the release `Dockerfile` already copies `assets` before `mix compile`, so the compile-time formula read works in the image.
- [x] **Library versions pinned in lockfiles.** `mix.lock`, `assets/package-lock.json`, `e2e/package-lock.json` unchanged.

**Development workflow and gates**

- [x] **Repository language en-US.** All artifacts in en-US; Portuguese only in catalogs.
- [x] **Tooling declared in `.autonomous.toml`.** Needs only the mise toolchains, Docker for `db` and the Playwright 1.65.2 browsers, all already declared.
- [x] **Spec Kit version, no `specify init --force`.** Untouched.
- [x] **Server domain logic has automated tests.** `Fretboard` decode/validate/normalize table and formula-file parity; save, stale, Blank removal and ownership; migration default; copy independence; `day_blocks` payload; list `has_fretboard`; `set_tool` for `fretboard_scales`.
- [x] **Music-theory module and practice engine have client tests.** `music_theory.test.ts` (exhaustive SC-001 sweep and spelling/family/crop/name tables), `fretboard_model.test.ts` (every shortcut and carry-over rule from the spec), `fretboard_view.test.ts`, extended `practice_session`/`practice_engine` suites.
- [x] **Timing and audio limits demonstrated.** N/A — no timing or audio.
- [x] **Manual verification outside tasks.** Picture comparison at 1440/320, grayscale judgment and SC-002 with a person are listed under "Pre-merge manual verification" (quickstart § 4).
- [x] **PR review of accessibility, data exposure and design conformance.** Covered by axe and keyboard Playwright walks, ownership tests, the log sentinel, and the token/layout specs.

## Requirement traceability

| Requirement | Design | Verification |
|---|---|---|
| FR-001, US1-1, US4-3 | R-01, R-05, R-06 | Migration default NULL; Vitest `setMode`; LiveViewTest Blank save → NULL; Playwright mode switch |
| FR-002, FR-003, FR-004, US1-2/3, SC-001 | R-03, R-07 | Vitest exhaustive sweep × 3 tunings; ExUnit id lists = `formulas.json` |
| FR-005, US1-4 | R-07 | Vitest layers table (kinds, intervals from chord root, chord wins) |
| FR-006, FR-007, US2-2 | R-06, R-07 | Vitest `toggleExtra`/base; view grid states; Playwright grid |
| FR-008, FR-009, US2-1/3, US3-5, SC-004 | R-07, R-08 | Vitest family/label table, legend lists only present types, every position has text |
| FR-010, US2-4/5 | R-06 | Vitest shortcut table (disabled cases, dim7, add-seventh targets) |
| FR-011, US3-1/2 | R-07, R-08 | Vitest count with strings off; Playwright "no notes marked" |
| FR-012, US3-3 | R-04, R-07 | ExUnit refuses `"none"`; Vitest note names sharps only |
| FR-013, US3-4 | R-08 | Vitest mirrored order + arrow swap; Playwright editor and session |
| FR-014, FR-022 | R-04 | ExUnit refuses region/CAGED/manual keys; UI has no such controls |
| FR-015 | R-07 | Vitest `diagramName` + plural status; Playwright status line |
| FR-016 | R-10 | Vitest `needsTuningConfirm` fretboard-only/both + recompute; Playwright tuning warning |
| FR-017, US4-1/2, SC-005 | R-01, R-04, R-05 | ExUnit validation/normalization/stale; LiveViewTest save, forged value, recovery; Playwright reopen + leave guard |
| FR-018, US5-1/2/6, SC-006 | R-07, R-11 | ExUnit `day_blocks`; Vitest crop + panel; Playwright practice + offline |
| FR-019, US5-3 | R-11 | Vitest empty notice + link; Playwright Blank exercise |
| FR-020, US6-3 | R-13 | ExUnit copy carries config, independent of source |
| FR-021, US6-1/2, SC-007 | R-09, R-15 | Vitest position names/aria-pressed; Playwright keyboard walk, axe, 320/1440 layout |
| FR-023, US5-4/5 | R-12 | ExUnit `set_tool` fretboard_scales; Vitest `toolTabs`, plan board; Playwright Plan toggle |
| FR-024 | R-13 | ExUnit `has_fretboard`; LiveViewTest material text |
| SC-002 | R-05 | Playwright scripted flow ≪ 1 min; first-use timing with a person is manual (quickstart § 4) |
| SC-003 | R-05, R-06 | Playwright click → repaint latency < 200 ms |

## Project Structure

### Documentation (this feature)

```text
specs/022-fretboard-scales-and-chords/
├── spec.md              # Feature spec (specify + clarify)
├── plan.md              # This file
├── research.md          # Phase 0 output (R-01 … R-17)
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/           # Phase 1 output
│   ├── exercises-context.md
│   ├── editor-form.md
│   ├── practice-payload.md
│   ├── theory-and-model.md
│   └── ui-fretboard.md
└── tasks.md             # Phase 2 output (/speckit-tasks, not created here)
```

### Source Code (repository root)

All directories already exist from 001–021. *(new)* marks files this feature creates and
*(changed)* marks files it modifies.

```text
config/config.exs                          # (changed) filter_parameters += "fretboard"
lib/fretmonk/
├── exercises.ex                           # (changed) has_fretboard in list queries
├── exercises/
│   ├── exercise.ex                        # (changed) :fretboard map field, has_fretboard virtual, put_fretboard
│   └── fretboard.ex                       # (new) formulas from formulas.json; decode/validate/normalize/payload
├── plans.ex                               # (changed) day_blocks fretboard + tuning; insert_copy carries fretboard
├── plans/tool.ex                          # (changed) @settable [:metronome, :fretboard_scales]
└── gallery.ex                             # (changed) locked_templates selects fretboard
lib/fretmonk_web/
├── components/exercise_components.ex      # (changed) fretboard_section, summary row, material_text/3
└── live/exercise_editor_live.ex           # (changed) validate drops key, recovery, baseline, fretboard:stored, error
priv/
├── gettext/                               # (changed) default.pot, errors.pot, pt_BR .po files
└── repo/migrations/                       # (new) <timestamp>_add_fretboard_to_exercises.exs
assets/
├── css/app.css                            # (changed) .fretboard*, .degree-grid*, legend (tokens only)
├── css/tokens.css                         # (changed) --fm-size-fretboard-*, degree-grid sizes
├── js/app.ts                              # (changed) register FretboardEditor hook
├── js/music/formulas.json                 # (new) scale/chord intervals, spelling, labels, families
├── js/music/theory.ts                     # (changed) pitches, labels, families, positions, crop, names
├── js/fretboard/model.ts                  # (new) config state + pure transitions + normalize
├── js/fretboard/view.ts                   # (new) board, degree grid, legend renderers (editor + session)
├── js/fretboard/editor.ts                 # (new) FretboardEditor hook
├── js/tablature/model.ts                  # (changed) needsTuningConfirm(state, fretboardActive)
├── js/tablature/editor.ts                 # (changed) warning variants, fm:tuning-change
├── js/exercise_editor.ts                  # (changed) fretboard dirty by value, fm:fretboard-change, summary
├── js/practice/session.ts                 # (changed) PracticeBlock.fretboard, BUILT_TOOLS, toolTabs
├── js/practice/engine.ts                  # (changed) fretboard tool panel / empty notice
├── js/plan/render.ts, js/plan/board.ts    # (changed) #block-fretboard chip, toggleTool(tool)
├── js/i18n/locales/en.json, pt-BR.json    # (changed) fretboard.* keys, tuning warning variants
└── test/                                  # (new) fretboard_model, fretboard_view, fretboard_editor tests
                                           # (changed) music_theory, tablature_editor, exercise_editor,
                                           #           practice_session, practice_engine, plan_board, catalog
docs/system-design/
├── 03-domain-components.md                # (changed) § 11–12 built states, keyboard model, legend families
├── 06-screens.md                          # (changed) editor + session fretboard rows
├── tokens.json                            # (changed) fretboard and degree-grid sizes
└── tokens.css                             # (changed) same lines as assets/css/tokens.css
test/
├── fretmonk/exercises/fretboard_test.exs  # (new)
├── fretmonk/exercises_test.exs, plans_test.exs, gallery_test.exs, migrations_test.exs  # (changed)
├── fretmonk_web/live/exercise_editor_live_test.exs, exercises_live_test.exs, plan_live_test.exs  # (changed)
├── fretmonk_web/exercises_logging_test.exs, catalog_coverage_test.exs  # (changed)
└── support/exercises_fixtures.ex          # (changed) fretboard attrs helper
e2e/
├── support/fretboard.ts                   # (new) board/grid helpers
└── tests/fretboard-{editor,save,practice,a11y,layout}.spec.ts  # (new)
```

**Structure Decision**: Keep the single Phoenix project at the repository root set up by 001.
Domain code goes into the existing `Fretmonk.Exercises` context (`lib/fretmonk/exercises/`), with
the practice payload, copy and tool toggle in `lib/fretmonk/plans.ex`, `lib/fretmonk/plans/tool.ex`
and `lib/fretmonk/gallery.ex`. Web code goes into the existing `lib/fretmonk_web/live/` and
`lib/fretmonk_web/components/`. Client code goes into `assets/js/`: the existing `music/` folder
(021) gains the formula file and theory functions, and a new `fretboard/` folder sits next to
`tablature/`, `practice/` and `plan/`. Tests go into `test/`, `assets/test/` and `e2e/tests/`. No
new top-level project or service.

## Complexity Tracking

There is one recorded departure (Principle VIII, hand-written `tokens.css` lines; first row below), justified here. This plan ran headless with no human to ask, so its
interpretations, assumptions and rejected alternatives are recorded here:

| Decision / assumption | Why | Simpler or alternative option rejected because |
|---|---|---|
| Principle VIII: the ten new size tokens are added to `tokens.json` first, then the matching `--fm-size-*` lines are written by hand into `docs/system-design/tokens.css` and `assets/css/tokens.css` instead of being regenerated (T012) | The repository has no token generator; `tokens.json` stays the source of truth and `design_tokens_test.exs` fails if the two `tokens.css` copies differ, so the hand-written lines cannot drift between copies | Writing a generator is out of scope for this feature and adds a build step for ten lines; skipping `tokens.json` or hard-coding sizes in `app.css` breaks Principle VIII outright |
| Constitution PATCH 1.4.1 → 1.4.2 clarifies the stack row "client components with … background saving": editing never waits on the server, persistence may go through the explicit exercise Save | Spec FR-017 and the derived clarification require explicit, all-or-nothing Save counted as an unsaved change (021 precedent); the amendment replaces the earlier interpretation so no stack deviation remains | Autosave contradicts the spec and bypasses the stale-tab check; leaving it as an interpretation is a stack deviation without amendment |
| Server reads `assets/js/music/formulas.json` at compile time (R-03) | Server must validate ids and normalize against the base; one data file prevents drift while `theory.ts` stays the single computing module | Duplicated Elixir tables can drift; skipping normalization breaks Principle II and the spec's stored-form rule |
| Whole configuration in one `jsonb` column, `NULL` = Blank (R-01) | 1:0..1, always read/written whole, covered by `lock_version`; later slices add keys without a migration | A child table adds queries and a second row per save; scalar columns need a migration per slice |
| All ten keys always stored, whatever the mode (R-02) | Spec: fields not applying to the mode are "stored as given" so switching back restores them | Optional per-mode keys make validation conditional and "as given" ambiguous |
| In layers, the chord's spelling overrides apply; scale-only columns use default labels (R-07) | Intervals are measured from the chord root, so the scale's own spelling (relative to its root) does not map; the clarification only lists per-formula overrides | Applying scale overrides after transposition would mislabel (e.g. Lydian ♯4 is not ♯4 from the chord root) |
| Interval symbols (1, ♭3, ♯5, ♭♭7, 9) are notation in `formulas.json`, not catalog text | Language-neutral musical notation, same as 021's string names; family words used in names ("third") are in the catalog | Catalog keys for 14 symbols add translation work with identical values in every language |
| Editor board is one tab stop with `aria-activedescendant` (R-09), not "each fret is a button" (design 03 § 11) | Spec keyboard clarification (derived from NFR-5.4 and design 04) wins; positions have no action in this slice; § 11 updated in the PR | 108 buttons in the tab order with no action |
| Tuning control stays in the Tablature section; fretboard follows via `fm:tuning-change` (R-10) | One tuning per exercise; no picture shows a second control | A duplicate tuning control in the fretboard section creates two writers of one field |
| Session tab shown whenever the tool is on, with the notice when Blank or no notes (R-11) | FR-019 requires the notice and edit link when the tool is on without a diagram | Hiding the tab would make FR-019 unreachable |
| `practice.tool.fretboard_scales` text changed to "Fretboard & scales" | Spec names the tool "Fretboard & scales"; the design catalog says "Fretboard and scales" | Keeping "Scales on the fretboard" mismatches the spec and the new Plan chip |
| Legend adds Third, Fifth, Seventh entries not in the design catalog | FR-009 lists them; design 03 § 11 requires each type present to be legended | Using the single "Highlight" entry would make colors the only distinction between families |
| Copy verified with a source exercise given a diagram; templates stay Blank | Spec scope: team templates carry no diagram in this wave | Extending template push is out of scope |
| Default-config choice when leaving Blank for the first time per exercise; Blank→mode before saving restores unsaved choices client side only | Spec clarification; after a reload of a Blank exercise there is nothing to restore | Persisting a hidden "last config" would store data while Blank, contradicting "saving while Blank stores no diagram" |
