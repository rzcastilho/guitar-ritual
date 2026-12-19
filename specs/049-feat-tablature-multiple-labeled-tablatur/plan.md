# Implementation Plan: Multiple Labeled Tablatures per Exercise

**Branch**: `feature/049-feat-tablature-multiple-labeled-tablatur` | **Date**: 2026-12-18 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/049-feat-tablature-multiple-labeled-tablatur/spec.md`
(backlog id 104, GitHub issue #112).

## Summary

An exercise moves from exactly one tablature (021) to an ordered list of **1 to 8 labeled
tablatures** (variations). Each tablature has its own label, time signature, measures, notes and
an optional tempo hint (40–240 BPM). The tuning stays one per exercise.

**Storage**: one jsonb column, `exercises.tablatures`, replaces `tab_signature`, `tab_measures`
and `tab_notes`. A single reversible migration turns every existing tablature into the first and
only element, with no label and no tempo hint (R-01, R-02).

**Server**: the pure rules module `Fretmonk.Exercises.Tablature` gains list validation. It refuses
the whole value and names the offending tablature (R-03). The exercise's explicit, all-or-nothing
Save stays the only write path, as in 021 FR-016.

**Client editor**: the editor gains a pure variations state module and a WAI-ARIA tab strip with
Add (Blank / Copy of current), rename, tempo hint, reorder, duplicate and remove (R-04 to R-06).

**Practice and read-only views**: these views get a switcher only when there are two or more
tablatures, so single-tablature exercises render exactly as today (R-07). In practice, the last
selected variation per block is kept in `sessionStorage` for the session, and the selected
tablature's tempo hint drives the block's metronome through the existing `setBpm` path, which keeps
Principle III intact (R-08).

**Sharing**: publications keep the legacy document shape for single unlabeled tablatures, so
digests do not change (R-09). Copies, team templates (both shapes accepted) and the data export
(an additive `tablatures` field) carry every variation (R-10, R-11).

**Assumptions recorded** (no human available; each is the most defensible option, see Complexity
Tracking):
- (a) The data export keeps `"tablature"` (the first tablature) and adds `"tablatures"` without
  bumping `format_version`.
- (b) The practice memory stores the selected **label**, not the index.
- (c) The switcher uses the tabs pattern, not the segmented control, and is documented as a new
  variant.

## Technical Context

**Language/Version**: Elixir 1.20 / Erlang OTP 28 (`mise.toml`: `elixir 1.20.5-otp-28`, `erlang 28.5.0.9`); TypeScript on Node 24 (`node 24.23.0`)

**Primary Dependencies**: Phoenix 1.8, Phoenix LiveView 1.1, Ecto SQL 3.13 (embedded schemas, jsonb), Oban 2.20 (untouched by this feature), Gettext, Jason; client hooks bundled with esbuild (`TablatureEditor`, `MaterialView`, `PracticeEngine`)

**Storage**: PostgreSQL 18 (Docker Compose service `db`, port 5432, `pg_isready` healthcheck). This feature adds one jsonb column with a check constraint and removes three columns. On the client, `sessionStorage` holds the practice variation memory only.

**Testing**: ExUnit (contexts, rules, migration, LiveView), Vitest with happy-dom (`assets/test/*.test.ts`), Playwright 1.65.2 (`e2e/tests/*.spec.ts`, targeted runs with `npm --prefix e2e run test:only -- <pattern>`, and the full suite once through `scripts/check.sh`)

**Target Platform**: A single Phoenix node serving modern browsers from 320 to 1920 points wide; practice runs offline once loaded

**Project Type**: Web application (Phoenix monolith with LiveView screens and TypeScript hooks)

**Performance Goals**: The staff appears in under 1 s after a switch with no connection (SC-003). After a switch, the metronome is at the hint tempo within 1 s, with click intervals within 5 ms and no drift of one click or more over 10 minutes (SC-004, Principle III). An editor switch is instant (in-memory state).

**Constraints**:
- 1–8 tablatures per exercise, 1–16 measures each, ≤ 1536 notes each;
- labels of 1–40 code points, unique case-insensitively, required with ≥ 2 tablatures;
- tempo hint an integer in 40..240 or empty;
- whole-value refusal, with no rounding or clamping;
- no server round trip while editing or switching;
- the practice memory never leaves the device.

**Scale/Scope**: Up to 1,000 users and 100 concurrent (Principle VI). There are 4 screens touched and no new routes. About 12 server modules and 10 client modules change, plus 1 migration.

No open clarification remains. The design questions are resolved in [research.md](./research.md),
R-01 to R-13.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Pre-design evaluation and post-design re-check (after data-model.md and contracts/) give the same
result: **PASS**, no violations.

- [x] **I. Practice never stalls**: switching variations is client-only, with every tablature
  already in the loaded block payload. It works offline (US1-AS6). A `sessionStorage` failure
  falls back to the first tablature (R-08). The client also reads the legacy cached `tablature`
  payload shape, so a session cached before the deploy still renders.
- [x] **II. Durable data on the server, timing and audio on the device**: tablatures are stored
  only on the server through the exercise Save, and ownership is checked by the existing
  `Exercises` scope queries (FR-019). The variation memory and the metronome tempo change stay on
  the device, with no per-event server call.
- [x] **III. Timing and audio accuracy**: a switch applies the hint through the existing
  `metronome.setBpm` look-ahead path, with no `setTimeout` timing (R-08). The limits are verified
  by an engine Vitest on a fake audio clock and by a switch-while-running case in
  `practice-metronome-timing.spec.ts` (`test:only`).
- [x] **IV. Privacy and untrusted content**: labels are untrusted plain text, inserted as text
  nodes and escaped by HEEx. Publications carry labels, which are exercise content like the name,
  and no notes, logs or email. The practice memory is never uploaded. Labels are not sent in usage
  metrics.
- [x] **V. Accessible and bilingual**:
  - tabs pattern with roving focus, arrow, Home and End keys, and Enter or Space to select;
  - `aria-selected`, plus a polite "{label}, {n} of {total}" announcement;
  - accessible names on the icon buttons, 44-point tabs, state not shown by color alone;
  - internal horizontal scroll from 320 to 1920 points;
  - every string in the PT/EN catalogs with plurals (R-05, R-12, contracts/ui-tablature-variations.md).
- [x] **VI. Agnostic specs, technical decisions in the plan**: spec.md stays behavioral, and every
  technical choice is here and in research.md. It is the simplest design (one jsonb column, no new
  table, no new service) at the target scale.
- [x] **VII. Autonomous development by default**: built by the autonomous tool. Every rule is
  traceable from spec.md to plan.md to tasks.md. Person-only checks (picture comparison at
  1440/320, screen reader listening) go to "Pre-merge manual verification", not to checkbox tasks.
- [x] **VIII. Design system conformance**:
  - built from 03 §13 (Tablature), 02 §1.2, §2, §3, §12 and 04 §1.3, §4.2–4.5, §5.3;
  - the tab strip is a new variant documented as 02 §2.4 in the same PR (rule 4);
  - tokens only, with no raw values;
  - the touched screens are recorded in `06-screens.md` and visited by
    `gallery-conformance-audit.spec.ts` with a two-tablature exercise (rules 1 and 2);
  - the tempo hint uses the one tempo formatter (rule 3).
- [x] **Technology stack**:
  - Elixir/Phoenix contexts and LiveView screens;
  - PostgreSQL;
  - the TypeScript practice engine hook (`phx-update="ignore"`);
  - Web Audio metronome unchanged;
  - client tablature editor with the explicit Save (stack row "Tablature and fretboard editors");
  - Gettext plus the client catalog.

  No deviation.
- [x] **Repository language (en-US)**: every artifact of this feature is in en-US. PT strings live
  only in the catalogs.
- [x] **Quality gates (browser runs)**: the quickstart's "Automated checks" list targeted
  `test:only` commands, with the full suite only as the final `scripts/check.sh` row. Tasks must
  not schedule extra full-suite runs. The new spec falls in the default `chromium` project
  (group `bulk`), with no `e2e/groups.json` change, and `check:groups` confirms this.
- [x] **Screens touched (plan must name picture and sections)**:

  | Screen | Picture | Sections |
  |---|---|---|
  | Exercise editor | `docs/system-design/screens/exercise-editor.png` | 03 §13.1–13.6, 02 §1.2, §2, §2.4 (new), §3, §12, 04 §1.3, §4 |
  | Practice session | `session.png` | 03 §13.6, §29, §8 (metronome origin), 02 §2.4, 04 §3.2, §4.4 |
  | Library template view | covered by the `exercise-editor.png` row, composition in 06 §8 | 03 §15 read-only variant, 02 §2.4 |
  | Gallery exercise | no picture; its composition in `06-screens.md` §8 is updated by this feature | 03 §21, 02 §2.4 |
- [x] **Route registry task**: no route is added or changed, so the registry rows stay as they
  are. tasks.md still carries a task that adds the two-tablature states to the conformance audit
  and to the `06-screens.md` rows of the touched screens.

## Project Structure

### Documentation (this feature)

```text
specs/049-feat-tablature-multiple-labeled-tablatur/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01..R-13
├── data-model.md        # Phase 1: exercises.tablatures, TabVariation, rules, migration, formats
├── quickstart.md        # Phase 1: validation guide and automated checks
├── contracts/
│   ├── editor-form.md            # exercise[tablatures] value, payload, dirty tracking
│   ├── practice-payload.md       # block payload, switcher, memory, tempo hint
│   ├── sharing-formats.md        # publication document, template item, data export, copies
│   └── ui-tablature-variations.md# ids, controls, copy, screens touched
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
priv/repo/migrations/
└── <ts>_replace_tab_columns_with_tablatures.exs   # new (mix ecto.gen.migration)

lib/fretmonk/
├── exercises/
│   ├── tab_variation.ex        # new embedded schema (label, signature, measures, tempo_hint, notes)
│   ├── tab_note.ex             # unchanged
│   ├── tablature.ex            # decode_list/1, list rules, to_payload/1 with tablatures, has_notes?/1
│   └── exercise.ex             # embeds_many :tablatures; put_tablatures/2; template_changeset
├── exercises.ex                # has_tablature SQL helper; material_payloads/1
├── plans.ex                    # practice block payload (tablatures); template copy
├── gallery.ex                  # copy and detail reads (tablatures, has_tablature)
├── publications/snapshot.ex    # legacy-or-list write, normalizing reader
├── templates/
│   ├── material_input.ex       # tablatures | legacy tablature, conflict, limits
│   ├── material.ex             # list comparison
│   ├── input.ex                # item field tablatures
│   └── (templates.ex)          # template upsert with tablatures
└── data_export.ex              # additive "tablatures"

lib/fretmonk_web/
├── live/exercise_editor_live.ex           # tablatures param, stored push, draft recovery
├── components/exercise_components.ex      # editor host inputs, read-only host data-tablatures
├── components/gallery_components.ex       # gallery detail host
├── controllers/test_support_controller.ex # seed accepts tablatures | tablature
└── tablature_catalog.ex                   # pending gettext ids

assets/js/
├── tablature/
│   ├── model.ts                # Variation wire types
│   ├── variations.ts           # new pure state: add/copy/rename/move/remove/select/validate/serialize
│   ├── switcher.ts             # new tablist builder (editor strip, practice, read-only)
│   ├── editor.ts               # strip, dialogs, label/tempo fields, swaps TabState per selection
│   └── staff.ts                # unchanged rendering per tablature
├── exercise_editor.ts          # dirty baseline {tuning, tablatures}
├── material_view.ts            # read-only switcher
├── practice/
│   ├── session.ts              # tablatures on PracticeBlock, legacy shape accepted
│   ├── material.ts             # practice switcher, selection callback
│   ├── variation_memory.ts     # new sessionStorage memory
│   ├── tempo_log.ts            # Opening.origin "variation"
│   └── engine.ts               # selectVariation, hint tempo, origin text, forget on summary
└── i18n/locales/{en-US,pt-BR}.json

priv/gettext/ (default.pot, errors.pot, en/ and pt_BR/ .po)   # new tablature keys
docs/system-design/ (02-components.md §2.4, 03-domain-components.md §13, 06-screens.md)
specs/035-export-data/contracts/export-file.md                # additive field

test/fretmonk/exercises/{tablature_test,exercise_test,tablatures_migration_test}.exs
test/fretmonk/{exercises_test,data_export_test,templates_test}.exs
test/fretmonk/publications/snapshot_test.exs
test/fretmonk/templates/{material_input_test,material_test}.exs
test/fretmonk_web/live/exercise_editor_live_test.exs
assets/test/{variations,variation_memory,tablature_editor,tablature_model,practice_material,practice_metronome,material_view}.test.ts
e2e/tests/tablature-variations.spec.ts (new), e2e/tests/practice-metronome-timing.spec.ts,
e2e/tests/gallery-conformance-audit.spec.ts, e2e/support/tablature.ts
```

**Structure Decision**: this is the existing Phoenix monolith layout, with no new top-level
directory:
- server domain code in `lib/fretmonk/` (the `Exercises` context and its `exercises/` folder; the
  callers in `plans.ex`, `gallery.ex`, `publications/`, `templates/` and `data_export.ex`);
- web layer in `lib/fretmonk_web/`;
- client hooks in `assets/js/` (`tablature/`, `practice/`);
- the migration in `priv/repo/migrations/`;
- tests in `test/` (ExUnit), `assets/test/` (Vitest) and `e2e/tests/` (Playwright).

All the directories listed above exist today. The only new files are `tab_variation.ex`,
`variations.ts`, `switcher.ts`, `variation_memory.ts`, the migration and their tests.

## Implementation Phases (for /speckit-tasks)

1. **Data**:
   - the migration (R-02) and its backfill test;
   - `TabVariation` and the `Exercise` schema change;
   - `Tablature.decode_list/1` with every rule of data-model § 3 (ExUnit first);
   - the `has_tablature` SQL helper.
2. **Server read and write paths**:
   - the changeset `put_tablatures`, the editor LiveView param and push, draft recovery;
   - practice payload, `material_payloads`, gallery reads;
   - copies (plan, template, gallery);
   - snapshot write and read (R-09);
   - template input and material (R-10);
   - export (R-11);
   - test-support seed;
   - gettext keys.
3. **Client editor**:
   - `variations.ts` (Vitest with US2 scenarios);
   - `switcher.ts`;
   - `editor.ts` strip, dialogs, fields, tuning warning across tablatures;
   - dirty tracking.
4. **Client practice and read-only views**:
   - session payload normalization;
   - `material.ts` and `material_view.ts` switchers;
   - `variation_memory.ts`;
   - engine tempo hint and origin;
   - forgetting the memory at the summary.
5. **Design system and audit**:
   - 02 §2.4, 03 §13 and 06 updates;
   - conformance audit states;
   - layout checks at 320 and 1440.
6. **Browser specs (targeted)**:
   - `tablature-variations.spec.ts`;
   - the timing case;
   - the 021 specs re-run with `test:only`.
7. **Gate**: `mix precommit`, then `scripts/check.sh` once.

**Pre-merge manual verification** (goes to the tasks.md section, not to checkboxes):
- compare the editor, practice and gallery exercise screens with their pictures at 1440 points and
  check them at 320 points;
- listen with VoiceOver or NVDA to the switcher announcements in PT and EN;
- measure the metronome on a real device while switching variations.

## Complexity Tracking

No constitution violation, so this table records the assumptions that were taken without a human
and the alternatives rejected for each.

| Decision / assumption | Why chosen | Rejected alternative and why |
|---|---|---|
| jsonb `tablatures` column replacing `tab_*` columns (R-01) | All-or-nothing Save in one UPDATE; matches the `chords`/`fretboard` precedent; order is the array order | A child table: more inserts and renumbering on every copy and Save, for no query benefit at the target scale |
| Export keeps `"tablature"` (first) and adds `"tablatures"`, `format_version` stays 1 (R-11) | An additive change, so existing readers do not break; FR-017 is met by the new field | Replacing the field and bumping to v2: a breaking change for no gain, since the app never re-imports exports |
| The practice memory stores the normalized label, not the index (R-08) | Labels are unique whenever a switcher exists, and the label survives a reorder followed by a reload | The index: shows a different variation after a reorder; server storage: forbidden by FR-011 |
| The tabs pattern (`role="tablist"`) as a new documented variant (02 §2.4), not the segmented control (R-05) | The spec requires arrow navigation and an "N of M" announcement, and the strip must scroll for 8 long labels | `.segmented`: toggle semantics (`aria-pressed`), no position, and it does not scroll at 320 points |
| Publications keep the legacy keys for one unlabeled tablature with no hint (R-09) | Unchanged plans keep byte-identical documents and digests (the precedent of `put_label_mode`) | Always writing `tablatures`: every existing publication would look "changed since published" |
| Template items accept `tablature` or `tablatures`, and both together is an error (R-10) | FR-018 requires the old shape to keep loading, and an ambiguous item must not be guessed | Silently preferring one key: hides authoring mistakes in team content |
