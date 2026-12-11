# Research: Tablature

Phase 0 of [plan.md](./plan.md). Each entry gives the decision, why it was chosen and what else was
considered. The spec's clarifications already settle the product questions. These entries settle
the technical ones. Technical Context has no open `NEEDS CLARIFICATION`.

Codebase facts the decisions rest on (read on 2026-12-10):

- `Fretmonk.Exercises.Exercise` is one row in `exercises`. It has an optimistic `lock_version`.
  Its clips (004) are a child table replaced through `cast_assoc` inside the same `Repo.update`.
- `FretmonkWeb.ExerciseEditorLive` sends every exercise field and every clip row as inputs of
  `#exercise-form`. Save, Overwrite and Save-as-new reuse `last_params`. `phx-auto-recover="recover"`
  restores the draft. The `ExerciseEditor` hook (`assets/js/exercise_editor.ts`) works out
  "unsaved" by comparing the form with the `data-baseline` JSON.
- `Fretmonk.Plans.day_blocks/2` builds each practice block in one joined query, plus one query for
  clips. `assets/js/practice/material.ts` owns the "Material" section and hides it when the block
  has no clips.
- `Fretmonk.Plans.insert_copy/2` copies template exercises with `Repo.insert_all`.
  `Fretmonk.Gallery.locked_templates/2` selects the template fields that get copied.
- Client strings come from `assets/js/i18n/locales/{en,pt-BR}.json` through `t()`, which supports
  plurals. Server strings use Gettext (`priv/gettext`).
- No tablature, tuning or music-theory code exists yet.

---

## R-01 Storage: columns on `exercises` plus a `jsonb` notes array

**Decision.** Add four columns to `exercises`:

- `tuning` (`text`, default `'standard'`)
- `tab_signature` (`text`, default `'4/4'`)
- `tab_measures` (`integer`, default `2`)
- `tab_notes` (`jsonb`, default `'[]'`)

Notes are an Ecto `embeds_many :tab_notes, Fretmonk.Exercises.TabNote` with no primary key. Each
note is stored as `{"string": 1..6, "position": 1..256, "fret": 0..24 | null, "muted": bool,
"technique": "h"|"p"|"/"|"b"|"~"|null}`. Database `CHECK`s cover the enums, `tab_measures BETWEEN
1 AND 16`, `jsonb_typeof(tab_notes) = 'array'` and `jsonb_array_length(tab_notes) <= 1536`. The
per-note rules (range, uniqueness, technique only on a fretted note, position within the staff)
are enforced by the changeset in `Fretmonk.Exercises.Tablature` (data-model § 3).

**Rationale.**

- A tablature has no identity apart from its exercise and is always read and written whole.
  Columns on the same row mean:
  - the save is one `UPDATE`, all or nothing, with nothing extra to do (FR-016);
  - `lock_version` covers tablature-only edits for the stale-tab check (EC-2.9);
  - the plan copy copies four more fields in the existing `insert_all` (FR-014);
  - the practice query reads them in its existing join (FR-013).
- A full tablature holds at most 16 × 16 × 6 = 1,536 notes, about 90 KB of `jsonb`, which is
  within normal row/TOAST limits.
- Defaults on the columns make every existing exercise and template "Standard, 2 × 4/4, no notes"
  with no data migration.

**Alternatives considered.**

- A `tablature_notes` child table, one row per note, like `video_clips`. It allows per-column
  `CHECK`s, but every save would replace up to 1,536 rows, and the copy and the practice query
  would need another query. 004 chose a table for clips because clips are few and named.
  Notes are many and anonymous. Rejected.
- A separate `tablatures` table, one-to-one. It adds a join and a second optimistic-lock surface
  for no gain. Rejected.
- `tuning` on a tablature record. The spec puts the tuning on the exercise because the fretboard
  (003/002–004) reads it too. Rejected.

## R-02 Staff position, not measure+position, is the stored coordinate

**Decision.** Store `position` as the staff position `1..measures × per_measure`, as the spec's
clarification defines. `measure = div(position - 1, per) + 1` and `in_measure = rem(position - 1,
per) + 1` are derived on both sides. `per` is 16 for 4/4 and 12 for 3/4 and 6/8.

**Rationale.** A change of signature then rewrites no notes: the reflow is just a different
derivation. "Past the last measure" is `position > measures × per`. This is exactly the
behaviour the spec's clarification describes.

**Alternatives.** Storing `(measure, position)` would force a rewrite on every signature change
and makes the reflow example (4/4 m1 p14 → 3/4 m2 p2) a computation the server would also have to
repeat. Rejected.

## R-03 The editor is a client component inside the exercise form

**Decision.** Add a new hook, `TablatureEditor` (`assets/js/tablature/editor.ts`), mounted on
`#tablature-editor` with `phx-update="ignore"` inside `#exercise-form`. It draws the staff, the
controls' state, the status line and the confirmation logic in the browser. It writes the
current value into two hidden inputs inside that container: `exercise[tuning]` and
`exercise[tablature]`, a compact JSON string described in contracts/editor-form.md. Edits never
send a LiveView event. The existing Save submits the hidden inputs with the rest of the form.

**Rationale.**

- The constitution stack says tablature editors are "client components with immediate response".
  SC-004 asks for 100 ms, and the spec says no per-keystroke server round trip may delay input.
- Putting the value in the form reuses the whole 003/004 save path unchanged: Save,
  stale → Overwrite (`last_params`), Save-as-new, failure → retry, and the leave guard.
- `phx-update="ignore"` stops LiveView patches from resetting the hook's DOM or the hidden
  inputs' values.

**Alternatives.**

- A server-rendered staff driven by `phx-click`/`phx-keydown`. That is a round trip per keystroke,
  breaks SC-004 on slow links and does not meet the stack row. Rejected.
- Pushing the tablature with a separate `pushEvent` at save time. That is a second write path,
  and making it all-or-nothing with the exercise fields would need its own transaction protocol.
  Rejected.
- Background autosave of the tablature, which the stack row's "background saving" wording
  suggests. The spec (FR-016, clarification "How is saving handled?") settles explicit Save,
  all or nothing with the exercise. See Complexity Tracking.

## R-04 Keeping the server out of the keystroke path

**Decision.**

- The hook changes the hidden inputs' `value` programmatically and does **not** dispatch `input`
  or `change` events. That way LiveView's `phx-change="validate"` is not triggered by tablature
  edits.
- The hook dispatches a DOM `CustomEvent("fm:tablature-change", {bubbles: true})`. The
  `ExerciseEditor` hook listens for it and runs its `updated()` (dirty check and summary).
- `handle_event("validate", …)` drops the `"tablature"` and `"tuning"` keys before building its
  changeset, so other fields' validation never parses the tablature.

**Rationale.** Typing in the staff never causes server work. When the user types in another
field, the hidden inputs still go along with the payload. The compact encoding keeps that payload
small: under 20 KB even for a full 1,536-note staff, and typically under 1 KB. Phoenix's default
WebSocket frame limit is far above that.

**Alternatives.** A separate `<form>` with `form=` attributes, as 004's clip form does. Its inputs
would then not be submitted by Save. Rejected.

## R-05 Hidden notes, discard on Save, and the server's strict validation

**Decision.**

- The client model keeps every note, hidden ones included.
- The hidden input always holds only the **visible** notes, those with `position ≤ measures × per`.
  So Save discards hidden notes by never sending them.
- The server refuses any note past the last measure. It also refuses any other invalid value, and
  refuses the whole save on one invalid value (FR-016, SC-002).
- After a successful save the server pushes `tablature:stored` with the stored tablature. The
  hook replaces its model with it, which drops hidden notes, and resets its baseline.
- After a failed save the hook model is untouched, so the hidden notes are still there (EC-2.10).

**Rationale.** It meets "discarded on Save, never stored" and "Saving fails: everything typed
stays, hidden notes included". The server never has to guess which notes the user meant to drop.

**Alternatives.** Send all notes and let the server drop the ones out of range. That contradicts
FR-016 ("refuse the whole save on any invalid value") and hides client bugs. Rejected.

## R-06 Server validation module

**Decision.** Add a pure module `Fretmonk.Exercises.Tablature`, which:

- decodes the form string (JSON) or a map into `%{signature, measures, notes}`;
- validates every rule in FR-016;
- returns either changes for `tab_signature`, `tab_measures` and `tab_notes`, or a single error
  `{:tablature, "tablature.error.invalid"}`.

`Exercise.changeset/2` calls it when `"tablature"` is in the attrs. If it is absent, the stored
values are left untouched, as 004 does for clips. `tuning` is cast as `Ecto.Enum` with values
`[:standard, :drop_d, :half_step_down]`. Malformed JSON, unknown keys, wrong types, duplicate
`(string, position)`, a muted note with a fret or technique, a technique on an empty note, a
fret outside 0–24, a measure count outside 1–16 and an unknown signature are all refused with the
same generic message. These values can only come from a tampered client, so the user sees "The
tablature could not be saved. Reload the page and try again."

**Rationale.** All validation sits in one place, testable with table-driven ExUnit (SC-002).
Database `CHECK`s back up the scalar rules (R-01).

**Alternatives.** Rely on Ecto embedded changesets alone. They cannot express the cross-note rules
(uniqueness, position against `measures × per` of the parent). The parent module runs them after
the embedded casts. This is used together with the module, not instead of it.

## R-07 Client model: one pure TypeScript module, separate from the DOM

**Decision.** `assets/js/tablature/model.ts` holds an immutable `TabState`:

- `signature`, `measures`, `tuning`;
- `notes: Map<"s:p", Note>`;
- `selection: {string, position} | null`;
- `sequence: {string, position, first: 1|2} | null`, for the two-digit rule.

It exports pure transitions:

- `select`, `move(dir)`, `digit(d)`, `erase`, `toggleTechnique(t)`, `toggleMuted`;
- `addMeasure`, `removeMeasure`, `clear`;
- `previewSignature(sig)`, which returns the number of notes that would be hidden, and
  `setSignature`;
- `setTuning`;
- `visibleNotes`, `hiddenCount`, `describe(selection)`, `serialize()`.

`staff.ts` renders a `TabState` into DOM, either for the editor or read-only, and patches single
cells after a cell edit. `editor.ts` is the hook glue: events, dialogs and hidden inputs.

**Rationale.**

- The constitution requires automated client tests for client engines, including the spec's
  acceptance scenarios. A pure model makes every scenario a Vitest case: "1","2" → 12; "2","5"
  → 5; "1","2","3" → 3; the reflow example; the hidden count; the edge stops; the selection clamp
  after a measure is removed.
- Patching only the edited cell keeps edits well under 100 ms (SC-004). A full re-render happens
  only on a structural change (signature, measures).

**Alternatives.**

- A UI framework (Preact, Lit) adds an npm dependency the project has not needed so far.
  Rejected.
- One monolithic hook is untestable without the DOM. Rejected.

## R-08 Tunings live in the shared music-theory module

**Decision.** Create `assets/js/music/theory.ts` as the single music-theory module the stack
requires. It starts with `TUNINGS` and `stringNames(tuning)`, which returns the six names from
string 1 to string 6, for example Standard `e B G D A E`. The fretboard features (003/002–004)
will extend the same module with scales, chords and CAGED. The server holds only the tuning ids
(`Ecto.Enum`) and their display names (Gettext: "Standard", "Drop D", "Half-step down"), because
it renders the tuning control labels and the practice description falls back to them.

**Rationale.** The stack row says "Music theory: a single TypeScript module … tunings, shared by
editor and session". Both the editor and the practice renderer import it.

**Alternatives.** Hard-code names in the staff renderer. That would duplicate them when the
fretboard arrives. Rejected.

## R-09 Practice: tablature in the existing load reply and Material section

**Decision.**

- `Plans.day_blocks/2` selects `e.tuning`, `e.tab_signature`, `e.tab_measures` and `e.tab_notes`
  in its existing query.
- Each block gets `tablature: nil | %{tuning, signature, measures, notes: [[s, p, f|"x", t|null]]}`.
  It is `nil` when there are no notes, so FR-013 and SC-005 ("0% of blocks without tablature")
  are decided on the server.
- `session.ts` maps it to `PracticeBlock.tablature`.
- `material.ts` shows the section when the block has clips **or** tablature:
  - the clip picker and player are hidden when there are no clips;
  - `#practice-tablature` is hidden when there is no tablature.
- `staff.ts` renders the read-only staff at session density, as
  `role="img"` with an `aria-label` description. The children are `aria-hidden`.

**Rationale.**

- The load reply is already held in memory for the rest of the session, so the tablature stays
  visible offline once loaded (FR-013, SC-005). No new request or storage is needed.
- Rendering is pure DOM with no network.
- The Material section is already the "material" area of the session prototype.

**Alternatives.**

- A separate `load_tablature` event per block. It adds a round trip and fails offline. Rejected.
- Caching in IndexedDB. Not needed: the load reply is already the source for the whole session,
  and the spec's requirement is "after the session loaded". Rejected.

## R-10 Library material line and editor summary

**Decision.**

- `list_exercises/2` and `list_library/2` add `has_tablature: jsonb_array_length(e.tab_notes) > 0`
  as a `select_merge` virtual field.
- `material_text/2` in `exercise_components.ex` builds "2 videos · tablature" or "Tablature" from
  Gettext keys.
- The editor summary panel gains a "Tablature: Written / Blank" row. `renderSummary` updates it on
  the client by reading the hidden input, so it reflects unsaved edits, as the prototype does.

**Rationale.** The clarification says the library lists tablature only when notes exist, and the
design prototype has the summary row. A `jsonb_array_length` over a column already in the row
adds no join (the 003 list budget is unchanged).

**Alternatives.** A stored `has_tablature` boolean column. It is redundant with the notes and could
drift from them. Rejected.

## R-11 Plan copy carries the four fields

**Decision.**

- `Gallery.locked_templates/2` also selects `tuning`, `tab_signature`, `tab_measures` and
  `tab_notes`.
- `Plans.insert_copy/2` puts them into each copied exercise row.
- `tab_notes` is passed through `insert_all` as the embedded list, so the copy is a separate value
  in a separate row, independent of the original (FR-014, SC-008).
- Team templates hold the defaults (blank), so a real copy today gives Standard and a blank
  2 × 4/4 staff (US6-3).
- The rule is verified at domain level with a template row given tablature directly in the test
  (US6-1, US6-2).
- `Templates` input and `template_changeset/2` stay unchanged: the spec excludes extending the
  team template load.

**Alternatives.** Copy in a second statement (`UPDATE … FROM`). One `insert_all` is simpler and
already transactional. Rejected.

## R-12 Confirmation dialogs and announcements

**Decision.**

- Three server-rendered `.confirm_dialog`s, for the signature, tuning and Clear warnings. Each has
  "Continue" and "Cancel" buttons. They are opened by the hook through `openDialog`
  (`assets/js/dialog.ts`), and the hook fills in the count text from the client catalog with
  plurals (`tablature.warning.hidden_notes` one/other).
- The signature and tuning segmented controls are buttons with `aria-pressed` (02-components:
  "when it only picks a value, each item is a button that reports whether it is pressed").
  Technique and Muted chips are toggle buttons with `aria-pressed`.
- The staff is a grid of buttons with a roving `tabindex`: only the selected cell, or the first
  cell, is in the tab order. This avoids 1,536 tab stops. Each button's `aria-label` is
  "String e, measure 1, position 6, fret 17, hammer-on".
- The status line `#tablature-status` (`role="status"`, polite) gets the same description on
  every move, and the "select a position first" hint when needed.
- Focus never leaves the staff on a keyboard edit. Pad buttons act on the current selection and
  keep their own focus.

**Rationale.** These follow Principle V, FR-015, design 13.3–13.5 and the existing dialog
component. The roving tabindex is the standard keyboard pattern for a two-dimensional
composite.

**Alternatives.**

- `role="grid"` with `aria-activedescendant`. Screen reader support for the cells' names is less
  consistent than for focused buttons. Rejected.
- Native `window.confirm`. It is not styled, not translatable through the catalog and not
  testable consistently. Rejected.

## R-13 Layout: two measures per line, internal scroll

**Decision.**

- Each staff line is a flex row in which every position takes `calc(100% / 32)` of the row (design
  13.1). A 3/4 or 6/8 line therefore fills 24/32 of the row, as in the prototype.
- The well (`.tab-well`) has `overflow-x: auto`. The inner staff has `min-width: 860px` (editor)
  or `600px` (session).
- New tokens are added to `tokens.json`, then regenerated into `tokens.css`:
  - `size.tab-cell` (32), `size.tab-cell-session` (26);
  - `size.tab-min-editor` (860), `size.tab-min-session` (600);
  - `space.tab-line-editor` (28), `space.tab-line-session` (22).
- Colours, font sizes and radius reuse the existing `--fm-color-instrument-*`,
  `--fm-font-size-diagram*` and `--fm-radius-xs` tokens (Principle VIII).
- Selection is a 2-point inner ring in `accent.default` with `bg.selected`. Principle VIII's
  global selected state is `bg.selected` with an accent border, and design 13.3 specifies the
  ring. Both are used, so selection is shown by more than colour (the ring is a shape).

**Rationale.** These are FR-010 and SC-007. Two measures per line at every width means the
narrow-screen behaviour is horizontal scroll inside the well, never page overflow.

## R-14 Selection clamp, edges and the two-digit sequence (client rules)

The spec's clarifications fix these. Here they are recorded as the model's exact rules, the
reference for the Vitest table in contracts/tablature-model.md:

- **Left and Right.** They move `position ± 1` within `1..measures × per` and stop at the ends.
  Left at position 1 stays at 1. Right at the last position stays there.
- **Up and Down.** They move `string ∓ 1` within `1..6` and stop at the ends.
- **Digits.** With no sequence, a digit sets `fret = d` and starts the sequence `first = d`. With
  a sequence whose `first ∈ {1, 2}`, the same cell and `10·first + d ≤ 24`, the digit sets
  `fret = 10·first + d` and ends the sequence. In any other case it acts as a first digit.
- **Ending the sequence.** Any other action ends it: move, select, erase, technique, mute,
  signature, tuning or a measure action.
- **Losing the selected position.** When a signature change or a measure removal makes the
  selected position disappear, the selection moves to `(same string, last position)`.
- **Typing a digit.** On a muted note it clears the mute. On a note with a technique it keeps the
  technique.

## R-15 Testing strategy and tooling

**Decision.**

- **ExUnit (DataCase).**
  - `Tablature` decode/validate table covering every SC-002 class;
  - context save, stale and ownership tests with tablature-only changes;
  - migration defaults on existing rows;
  - copy carries the fields and stays independent;
  - `day_blocks` gives `tablature` `nil` versus a map;
  - list `has_tablature`.
- **LiveViewTest.**
  - The section and ids render.
  - Save with a valid hidden value persists it and pushes `tablature:stored`.
  - A forged invalid value refuses the whole save, stores nothing and shows `#tablature-error`.
  - Reload pushes `tablature:stored`.
  - `validate` ignores the tablature keys.
  - Another user's exercise gives not found.
- **Vitest (happy-dom).**
  - `model.test.ts` covers every rule in R-14 and the spec scenarios.
  - `staff.test.ts` covers the cell labels, beat labels, two measures per line, the read-only
    `role="img"` description and the session density class.
  - `editor.test.ts` covers keyboard handling, the pad, dialogs open with counts and Cancel
    leaves the state alone, the hidden input serialisation and the `fm:tablature-change` dispatch.
  - `theory.test.ts` covers the string names.
  - The existing `exercise_editor.test.ts` and `practice_material.test.ts` are extended.
- **Playwright 1.65.2 against the `e2e` build.**
  - `tablature-editor.spec.ts`: US1, type "12", save, reopen.
  - `tablature-techniques.spec.ts`: US2.
  - `tablature-warnings.spec.ts`: US3.
  - `tablature-practice.spec.ts`: US4, including offline with `context.setOffline(true)`.
  - `tablature-a11y.spec.ts`: US5, with axe at 320 and 1440, keyboard only, no page overflow at
    320, a 16-measure staff reachable by scrolling, and an 8-note keyboard entry timed for SC-001.
  - The SC-004 latency check measures the time from keydown to cell text change with
    `performance.now()` in the page.

No new Hex or npm packages are needed.

**Rationale.** Each FR and SC maps to an automated check (plan traceability). The visual
comparison with `exercise-editor.png` and `session.png` at 1440 and 320 is manual pre-merge work
(Principle VIII). It goes in `tasks.md` under "Pre-merge manual verification".

## R-16 Design-system documentation

**Decision.** Record the built tablature in the same PR, as Principle VIII requires:

- update `docs/system-design/03-domain-components.md` § 13 with the states actually built: the
  ids, the roving focus, the three warnings, the limit message and the empty-selection hint;
- update `06-screens.md`: the exercise editor gains the tablature section and the session
  Material section can show the tablature;
- update `strings.en-US.json` and `strings.pt-BR.json` where the design's string list is kept;
- add the new tokens to `tokens.json` (R-13).

The prototype's audio and fretboard sections are not built, which is already a recorded scope cut.
