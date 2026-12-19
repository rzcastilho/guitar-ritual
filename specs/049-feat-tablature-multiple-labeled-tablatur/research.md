# Research: Multiple Labeled Tablatures per Exercise

**Feature**: 049-feat-tablature-multiple-labeled-tablatur (backlog id 104, issue #112)
**Date**: 2026-12-18
**Inputs**: [spec.md](./spec.md), `specs/021-tablature/` (plan, data-model, contracts), the current code
(`lib/fretmonk/exercises/tablature.ex`, `exercise.ex`, `plans.ex`, `gallery.ex`,
`publications/snapshot.ex`, `templates/material_input.ex`, `templates/material.ex`, `data_export.ex`,
`assets/js/tablature/*`, `assets/js/practice/{engine,material,session,tempo_log,tempo}.ts`,
`assets/js/material_view.ts`, `assets/js/exercise_editor.ts`).

The Technical Context of `plan.md` had no open clarification: the stack is fixed by the
constitution and the spec's clarifications settle every behavior. The questions below are the
design decisions the plan had to make. Each one records the decision, the rationale and the
alternatives that were rejected.

---

## R-01 Storage: one `tablatures` jsonb column replaces the three `tab_*` columns

**Decision**: Add `exercises.tablatures jsonb NOT NULL`, an ordered array of 1 to 8 objects
`{label, signature, measures, tempo_hint, notes}`. In the schema it is
`embeds_many :tablatures, Fretmonk.Exercises.TabVariation, on_replace: :delete`, and `TabVariation`
embeds the existing `TabNote` as `notes`. The same migration backfills every row from
`tab_signature`, `tab_measures` and `tab_notes`, then drops those three columns and their check
constraints. `tuning` stays a column of `exercises`, shared by all tablatures.

**Rationale**:
- Tablatures are saved only through the exercise's explicit Save, all or nothing (FR-008). One
  column changes in the same `UPDATE` as the other fields and the `lock_version` check, with no
  child-row diffing.
- `chords` (041/042) and `fretboard` (022) already live as jsonb on `exercises`, so the context,
  the gallery snapshot and the export follow a pattern that already exists.
- Order is the array order, so reordering needs no position column or renumbering.
- At most 8 × 1536 notes per exercise, read whole every time. There is no query by note, so
  normalizing buys nothing at the target scale (Principle VI).

**Alternatives considered**:
- *Child table `exercise_tablatures (exercise_id, position, label, …)`*. Rejected: every Save
  would replace rows and renumber positions, every copy path (plan copy, template copy, gallery
  copy) would need a second insert, and the label uniqueness rule would need a functional index
  that duplicates the server validation. That is more machinery for no query benefit.
- *Keep the `tab_*` columns for the first tablature and add `extra_tablatures jsonb`*. Rejected:
  two sources for one list. Reorder and remove of the first tablature would move data between
  columns, and every reader would merge them.

## R-02 Migration and "no visible change" (FR-015, SC-001)

**Decision**: One reversible migration, generated with
`mix ecto.gen.migration replace_tab_columns_with_tablatures`:
1. `ADD COLUMN tablatures jsonb`.
2. Backfill: `UPDATE exercises SET tablatures = jsonb_build_array(jsonb_build_object('label', NULL,
   'signature', tab_signature, 'measures', tab_measures, 'tempo_hint', NULL, 'notes', tab_notes))`.
   The stored note objects are copied byte for byte.
3. `SET NOT NULL` and a default of one blank tablature (`label` null, `4/4`, 2 measures,
   `tempo_hint` null, `notes []`).
4. Check constraint `exercises_tablatures_shape`: `jsonb_typeof(tablatures) = 'array' AND
   jsonb_array_length(tablatures) BETWEEN 1 AND 8 AND NOT jsonb_path_exists(tablatures,
   '$[*] ? (@.notes.size() > 1536)')`.
5. Drop `exercises_tab_signature_valid`, `exercises_tab_measures_range`,
   `exercises_tab_notes_shape` and the three columns.

`down` restores the three columns from `tablatures->0`, and with them the old constraints.

**Rationale**: every existing exercise gets exactly one unlabeled tablature with no tempo hint and
the same signature, measures and notes. The views add a switcher and labels only when there are two
or more tablatures (R-07), so nothing renders differently. A data-migration test runs the backfill
on fixtures (written tablature, blank tablature, each tuning) and compares the values.

**Alternatives considered**: backfilling in Elixir in batches. Rejected: one `UPDATE` at this scale
(at most 1,000 users) runs in well under a second, and SQL keeps the copy exact.

## R-03 Server validation: one pure rules module, list-aware

**Decision**: Extend `Fretmonk.Exercises.Tablature` (the pure rules module of 021) with:
- `decode_list(raw)`: parses the editor's JSON array (or the equivalent list of maps), decodes
  each element with the existing per-tablature `decode/1` and validates the list rules.
- `default_label(labels, locale)`: the lowest free "Variation N".
- `has_notes?/1` on a list (any tablature with a note).
- `to_payload/1`, which now returns `{tuning, tablatures: [...]}`.

The checks are:
- count 1–8;
- label trimmed to 1–40 code points, or nil only when the count is 1;
- labels unique by `String.downcase(String.trim(label))`;
- `tempo_hint` an integer in 40..240 or nil (`1.5`, `"90"`, `39` and `241` are refused, never
  rounded or clamped);
- every 021 rule per tablature.

The first failure returns `{:error, {code, name}}`, where `name` is the label or "Tablature N"
(position, 1-based) when the label is empty. `put_changes/2` turns that into one changeset error on
`:tablatures`: `{"tablature.error.<code>", name: name}`. The whole value is refused and nothing is
stored (FR-002, SC-006).

**Rationale**: the 021 module already owns "refuse the whole value" (FR-016). Keeping list
validation next to it gives one place for the server rules. Ecto `cast_embed` would scatter errors
per element and accept partial lists, which goes against whole-value refusal.

**Alternatives considered**: changeset-per-embed validation (`cast_embed` with
`TabVariation.changeset/2`). Rejected for the reason above, and because cross-element uniqueness
still needs a list-level pass.

## R-04 Editor wire format and client state

**Decision**: The hidden input `#exercise_tablature` (`exercise[tablature]`) becomes
`#exercise_tablatures` (`exercise[tablatures]`) and carries a compact JSON array. Each element is
`{"label": string|null, "signature", "measures", "tempo_hint": int|null, "notes": [WireNote]}`, with
`WireNote` unchanged from 021. `#exercise_tuning` is unchanged.

The client gains a pure module `assets/js/tablature/variations.ts`. Its state is
`{items: [{label, tempoHint, tab: TabState}], selected}`, and it provides:
- `addBlank`, `addCopy`, `rename`, `setTempoHint`, `move`, `remove`, `select`;
- `defaultLabel`, `validate` (the client mirror of R-03);
- `serialize` and `sameVariations`.

`editor.ts` keeps one staff and swaps the `TabState` it edits when the selection changes. The other
items stay in the variations state, so switching never loses edits (FR-004). Dirty tracking
(`exercise_editor.ts`) compares the serialized list and the tuning against the baseline.
`tablature:stored` carries the full list, so the stale-tab "Overwrite" path replaces all
tablatures.

**Rationale**: the editor stays a client component that never waits on the server (constitution
stack row). The pure module can be unit-tested in Vitest with the acceptance scenarios.

**Alternatives considered**: one staff instance per tablature, kept hidden. Rejected: up to 8 ×
1536 cells in the DOM, and a cost on every keypress for no benefit.

## R-05 Switcher and tab strip: WAI-ARIA tabs (new component variant)

**Decision**: One client builder `assets/js/tablature/switcher.ts` renders a `role="tablist"` of
`role="tab"` buttons, with these properties:
- roving `tabindex`, so Arrow Left/Right/Home/End move focus;
- manual activation, so Enter or Space selects;
- `aria-selected`, plus `aria-controls` pointing at the staff host.

It is used by:
- the editor strip (`#tablature-tabs`), which adds the "Add tablature" button and, for the
  selected tab, a label field, a tempo hint field, Move earlier, Move later, Duplicate and Remove;
- the practice switcher (`#practice-tablature-switcher`);
- the read-only switcher (`#template-tablature-switcher`).

A polite live region (04 §4.4) announces "Legato, 2 of 3" ("Legato, 2 de 3") when the selection
changes. The tab bar scrolls horizontally inside its well (04 §1.3) and never makes the page
scroll. Tabs are at least 44 points tall. The selected tab uses `color.bg.selected` with a
`color.accent.default` border (02 §2). The tab bar is documented as a new variant in
`02-components.md` (§2.4 "Tab strip") before merge (Principle VIII rule 4).

**Rationale**: the spec requires that arrow keys move between tabs and that the selected item and
its "N of M" position are announced. The tabs pattern exposes both natively, while the segmented
control (02 §2.3, `aria-pressed`) describes toggles. No `role="tablist"` exists today
(no reuse to lose).

**Alternatives considered**: reusing `.segmented`. Rejected: no positional semantics, and its
fixed-width options do not scroll for 8 long labels at 320 points.

**Pointer reorder**: HTML drag and drop on editor tabs, with the Move earlier / Move later buttons
as the keyboard alternative (FR-006, US2-AS4). Drag is an enhancement: the move buttons are the
tested path, and Playwright also drives a drag in one scenario.

## R-06 "Add tablature" choice dialog

**Decision**: "Add tablature" (`#tablature-add`) opens the existing dialog component (02 §12),
which the 021 editor already uses for its confirmations (`confirm(name, …)`), as
`#tablature-add-dialog` with the actions "Blank" (`#tablature-add-blank`), "Copy of current"
(`#tablature-add-copy`) and Cancel. Escape closes it, focus moves into it, and focus returns to
`#tablature-add`. At 8 tablatures `#tablature-add` is `disabled` and `#tablature-variation-limit`
reads the limit text. Removing a tablature that has notes, visible or hidden, opens
`#tablature-remove-dialog` (Continue / Cancel). Removing a blank tablature does not.

**Rationale**: reuses the documented dialog and the 021 confirm helper, so no new component.

## R-07 Read paths: single tablature renders exactly as today

**Decision**: Every renderer receives `{tuning, tablatures: [...]}`. When the list has length 1,
the renderer produces the same DOM as 021: no switcher, no label, and the same ids
`#practice-tablature` and `#template-tablature`. "Has tablature" is "any tablature has a note".
The SQL becomes `jsonb_path_exists(e.tablatures, '$[*].notes[0]')`, behind one helper in
`Fretmonk.Exercises` used by the library list, `exercises.ex` and `gallery.ex`. Payloads are
`nil` when no tablature has a note, as today (US3-AS2). A non-nil payload keeps blank variations in
the list (FR-014).

**Rationale**: SC-001 needs zero visible change. Keeping the single-tablature DOM byte-compatible
lets the existing 021 Vitest and Playwright specs pass unchanged, which is the regression proof.

## R-08 Practice: per-block selection, memory and tempo hint

**Decision**:
- **Payload**: each practice block carries `tablatures: [...] | null` and `tuning`. The client
  `toPracticeBlock` also accepts the legacy `tablature` object, read as one unlabeled tablature,
  so a session payload cached on the device before the deploy still renders (Principle I).
- **Selection memory**: a small module `assets/js/practice/variation_memory.ts`. It keeps one
  `sessionStorage` key per block, `fretmonk:variation:<planId>:<day>:<blockId>`, whose value is the
  normalized label. Labels are unique when there is more than one tablature, so the label survives
  a reorder better than an index. A label that no longer exists falls back to the first tablature.
  The keys are cleared when the session summary is reached, and the browser drops them with the
  tab. All access is wrapped in try/catch, like `claimOnce`, so a storage failure means "open on
  the first tablature" and never breaks practice. Nothing is sent to the server.
- **Tempo**: `Opening.origin` gains `"variation"`. `engine.syncMetronomeFocus` and a new
  `engine.selectVariation(blockId, index)` compute the tempo the same way:
  - if `hasMetronome(block)` and the selected tablature has a `tempo_hint`, then
    `bpm = tempo_hint` and `origin = "variation"`;
  - otherwise use the existing `openingTempo(block, log)`, unchanged.

  The tempo is applied through `metronome.setBpm`, the same path as the tempo buttons. The
  look-ahead scheduler then uses the new interval from the next scheduled beat, and a running
  metronome keeps running. The origin text key is `practice.metronome.origin_variation`
  ("Variation tempo" / "Tempo da variação"). A switch never calls the tempo log writer. Manual
  `setTempo` keeps working until the next switch or focus change.

**Rationale**: the selection stays on the device (Principle II). It reuses the existing
`sessionStorage` idiom of `claimOnce` and the existing BPM path, so the timing guarantees of 008
are untouched. Principle III is shown by an engine Vitest that switches the tempo while running on
a fake audio clock, and by a case added to `practice-metronome-timing.spec.ts` (project `timing`,
group `quiet`).

**Alternatives considered**: storing the index. Rejected: a reorder in another tab, followed by a
reload, would show a different variation under the same index. Storing on the server. Rejected by
the spec (FR-011).

## R-09 Publications: legacy shape kept for single unlabeled tablatures

**Decision**: `Snapshot.exercise/2` emits the legacy keys `tab_signature`, `tab_measures` and
`tab_notes` when the exercise has exactly one tablature with a nil label and a nil tempo hint.
Otherwise it emits `"tablatures"`: a list of `{"label", "signature", "measures", "tempo_hint",
"notes"}`, without the legacy keys. A private reader `tablatures(exercise_doc)` normalizes both
shapes, and `template/1` and `detail_exercise/1` use it (`tablature?` means any note). `@version`
stays 1.

**Rationale**: this follows the precedent of `put_label_mode` ("emitted only for `intervals`, so
documents of existing publications stay byte-identical"). Unchanged plans keep the same digest, so
no author sees a false "changed since published". Published documents are frozen, so later edits
never alter a publication (US4-AS2).

## R-10 Copies and template material

**Decision**:
- **Copies**: plan copy (`plans.ex` copying a template), gallery copy (`gallery.ex` reading
  snapshots or ready templates) and template customization copy the `tablatures` list whole. The
  embeds are values, so the copy is independent (FR-016).
- **Template input**: `Templates.MaterialInput` accepts `tablatures` (a list) or the legacy
  `tablature` (a map, read as one unlabeled tablature). If both keys are present, the item is
  refused with `tablature_conflict`. More than 8 tablatures, an invalid or duplicate label, or an
  invalid tempo hint refuses the whole template, with a problem that names the tablature (FR-018).
- **Template comparison**: `Templates.Material` compares the list of
  `{label, signature, measures, tempo_hint, sorted_notes}` tuples in order.
- **Seed**: the seed file `priv/content/templates.json` stays in the single shape, which is proof
  that the legacy shape still loads.

## R-11 Data export

**Decision**: Each exported exercise gains `"tablatures"`: an ordered array of
`{"position", "label", "tempo_hint", "time_signature", "measures", "notes"}`. It keeps
`"tablature"` as the first tablature, in its current shape, so readers of `format_version` 1 keep
working. Adding the field does not change the version. The 035 export contract is updated in the
same pull request.

**Alternatives considered**: replacing `"tablature"` and bumping `format_version` to 2. Rejected:
it breaks existing readers for no gain. The app never re-imports an export.

## R-12 Error and UI text

**Decision**: New client keys (`assets/js/i18n/locales/{en-US,pt-BR}.json`):
- `tablature.variations.*`: tab placeholder, default label "Variation {n}" / "Variação {n}", add,
  blank, copy of current, move earlier/later, duplicate, remove, label field, tempo hint field,
  limit, the announcement "{label}, {position} of {total}", the remove confirmation and the
  tuning warning across tablatures;
- `practice.metronome.origin_variation`.

New server keys in the `errors` domain:
- `tablature.error.limit`;
- `tablature.error.label_required`, `label_too_long`, `label_duplicate`;
- `tablature.error.tempo_hint_range`;
- `tablature.error.invalid_named`.

Each takes `%{name}`. The server also has editor labels in `default`. Ids without a caller go to
`FretmonkWeb.TablatureCatalog.pending_ids/0`, as in 021. Plurals: the limit text uses
`ngettext`/ICU plural forms.

## R-13 Test strategy (targeted runs only)

**Decision**:
- **ExUnit**:
  - `tablature_test.exs` gets list rules, including every invalid case of SC-006 and the 40/240
    boundaries;
  - a migration backfill test;
  - `exercises_test.exs` gets Save all-or-nothing and the stale-tab check;
  - `snapshot` gets the legacy byte-identity and the multi-tablature round trip;
  - templates input gets both shapes, the conflict and the limits;
  - data export;
  - `exercise_editor_live_test.exs` gets `tablatures` param handling.
- **Vitest**: `variations.test.ts` (pure state), `tablature_editor.test.ts` (strip, dialog,
  dirty), `variation_memory.test.ts`, `practice_material.test.ts` (switcher, offline),
  `practice_metronome.test.ts` (hint, fallback, no metronome, running switch),
  `material_view.test.ts`.
- **Playwright**: a new `e2e/tests/tablature-variations.spec.ts` (claimed by the default `chromium`
  project, group `bulk`; no `e2e/groups.json` change), with authoring, practice switch with tempo,
  offline switch, keyboard and screen-reader names, and 320/1440 overflow. A switch-while-running
  case is added to `practice-metronome-timing.spec.ts`. During development these run with
  `npm --prefix e2e run test:only -- <pattern>`. The full suite runs once, last, through
  `scripts/check.sh`.
