# Research: Manual fretboard drawing

Phase 0 of [plan.md](./plan.md). The stack is fixed by the constitution (v1.4.2) and by
`mise.toml`; no item below was "NEEDS CLARIFICATION" about the stack. Each entry settles a design
question the spec leaves to the plan, after reading the code delivered by 022 and 023:
`lib/fretmonk/exercises/fretboard.ex`, `assets/js/music/theory.ts`, `assets/js/fretboard/{model,view,editor}.ts`,
`assets/js/tablature/{model,editor}.ts`, `assets/js/exercise_editor.ts`, `assets/js/practice/engine.ts`
and the manual block of `docs/system-design/screens/source/Exercicio.dc.html`.

---

## R-01 Where marks and the name are stored

- **Decision**: Two new keys inside the existing `exercises.fretboard` jsonb object: `marks`, a list
  of `{"string", "fret", "type"}` objects, and `name`, a string. `mode` gains the value `"manual"`.
  Both keys are always present in what the client sends and what the server stores, whatever the
  mode, so switching modes and saving keeps them (FR-001, FR-014).
- **Rationale**: 022 and 023 put the whole diagram in one jsonb column; marks are a small bounded
  list (≤ 108 entries) that belongs to the exercise 1:1 and is always read with it. The hidden
  input, the dirty-by-value check, the explicit Save, the stale-tab check, plan copies
  (`Plans` copies `template.fretboard`) and the practice payload (`Fretboard.to_payload/2`) all move
  the whole map, so they carry the new keys with no change.
- **Alternatives considered**: a `exercise_fretboard_marks` child table (needs joins in the editor,
  copy and payload paths for data never queried on its own — rejected by Principle VI); a map keyed
  by `"string:fret"` (makes "two marks on one position" impossible by construction but forces
  string-key parsing on both sides and makes the sorted-order rule meaningless; a list with an
  explicit uniqueness check is easier to validate and to read).

## R-02 Diagrams saved before this feature

- **Decision**: Both. (a) A data migration `add_marks_to_exercise_fretboards` adds
  `"marks": []` and `"name": ""` to every non-NULL `fretboard` that lacks them, and removes them on
  rollback; it does not touch `lock_version`. (b) `Fretboard.decode/1` and the client `fromPayload`
  put the same defaults when the keys are absent (FR-021).
- **Rationale**: same reasoning as 023 R-02. The backfill gives copies and payloads one stored shape;
  the read-time tolerance keeps tabs opened before the deploy saving. Not bumping `lock_version`
  avoids a spurious stale-tab warning, since the diagram means the same thing.
- **Alternatives considered**: tolerance only (mixed stored shapes forever); backfill only (a
  pre-deploy tab would post a diagram without `marks` and get "invalid").

## R-03 Server validation

- **Decision**: `Fretmonk.Exercises.Fretboard` keeps "any invalid value refuses the whole diagram"
  with the existing single error `fretboard.error.invalid`. Rules added to `valid?/1`:
  - `mode` ∈ `scale | chord | both | manual`.
  - `marks` is a list; each element is a map with exactly the keys `string`, `fret`, `type`;
    `string` integer 1–6, `fret` integer 0–17, `type` ∈ `note | root | third | fifth | seventh | highlight`;
    no two elements share `{string, fret}`.
  - `name` is a binary; after `String.trim/1` its `String.length/1` (graphemes, i.e. user-perceived
    characters) is ≤ 60.
  - Every 022/023 automatic field keeps its rules in every mode, including `manual` (they are
    stored as given so switching back restores them). The 023 region rules stay, including the
    Notes-per-string cross-field rule, which only refers to `mode = "scale"`: a manual diagram with
    `region.kind = "nps"` would be refused, and the client can never produce one because entering
    Manual from Scale keeps a valid region and Manual offers no region control. To avoid refusing a
    legitimate diagram, the Notes-per-string cross-field rule is evaluated against the mode the
    region was valid for: when `mode = "manual"` the rule only checks the scale (`scale ≠ blues`,
    pentatonic position ≤ 5), not the mode.
- **Normalization** (`normalize/1`): marks are sorted by `{string, fret}` and `name` is trimmed in
  every mode. The 022 extras/highlights normalization runs only for automatic modes; for `manual`
  they are kept as given (`base/1` has no manual meaning).
- **Rationale**: FR-014 lists the refusals exactly; sorting server side guarantees "order of placing
  never matters" for anything stored, and the client applies the same sort so the dirty check holds
  (FR-021). `String.length/1` counts grapheme clusters, the closest server notion of
  "user-perceived characters".
- **Alternatives considered**: refusing a name with control characters (no source asks for it; the
  input is single-line and the text is rendered via `textContent`/HEEx); silently dropping duplicate
  marks (FR-014 says refuse).

## R-04 Mark text and the drawing's root

- **Decision**: In Manual the drawing's root is the shared `root` field (the 022 twelve-note chips,
  relabelled "Root (reference for intervals)" as in the design picture). For a mark at
  `(string, fret)`: `pitch = (open(string) + fret) mod 12`, `interval = (pitch − root) mod 12`.
  - Note name text: the sharp name `t(noteKey(pitch))`, as in 022.
  - Interval text: the plain 022 grid label `formulas.labels[interval]`, with one family-aware
    exception so converted marks keep their text (spec "every converted mark shows the same
    Interval text it showed before"): a **fifth** mark on 8 semitones reads `♯5` and a **seventh**
    mark on 9 semitones reads `♭♭7` (the only two labels of the 022 families that are not plain
    labels). Every other case is the plain label, so a note marked "third" that is not a third shows
    its real interval (FR-005).
- **Rationale**: the spec fixes "plain label for each of the twelve semitones" and also "every
  converted highlighted third/fifth/seventh shows the same Interval text"; augmented (`8 → ♯5`) and
  dim7 (`9 → ♭♭7`) are the only formulas whose family labels are not plain. The exception never
  changes the interval, only its spelling, and only when the user herself chose that family.
- **Not preserved (recorded)**: spelling overrides outside the three families (lydian `♯4`, add9 and
  dom9 `9`) show the plain label (`♭5`, `2`) after Start, because those marks become **note** or
  **highlight**, which have no family spelling. US3-3 only asserts the text for third/fifth/seventh;
  SC-004 asserts positions and types, which are exact.
- **Alternatives considered**: storing the label on each mark (a new stored field the spec does not
  list, and the text would go stale on a root change); always plain labels (breaks US3-3 for
  augmented and dim7).

## R-05 Mode switches, the shared root and what Manual keeps

- **Decision**: Manual is a single-root mode for the 022 transition rule: `both → manual` sets
  `root := chord_root` (the reference root carries over), `manual → both` sets `chord_root := root`,
  exactly like 022's `both ↔ scale/chord`. Every other field (scale, chord, extras, highlights,
  region, marks, name, strings, label, mirrored) is kept across every switch, and Blank keeps the
  last configuration in `lastConfig` as before. The current mark type is reset to **note** each time
  the editor enters Manual (spec clarification).
- **Rationale**: the spec says the root, strings, note text and mirror are shared with the automatic
  modes and that the drawing's root is "the root carried over from the previous mode". Reusing the
  022 rule keeps one transition table; the 022 behavior already overwrites the scale root on
  `both → scale → both`, so Manual adds no new loss.
- **Alternatives considered**: a separate `manual_root` key (a stored field the spec does not list;
  the clarification says the root is shared); keeping `root` untouched on `both → manual` (the
  Interval text would be measured from the scale root, not the root the layered diagram used).

## R-06 "Start from current scale/chord": source and mapping

- **Decision**: Editor-only state `autoSource: "scale" | "chord" | "both" | null` records the
  automatic mode most recently shown since the editor was opened. It is set by `fromPayload` when
  the stored mode is automatic, and by `setMode` whenever an automatic mode is chosen; it is never
  serialized. Start builds the source configuration as **what the editor would show if the user
  switched to that mode now**: `setMode(state, autoSource).config` (so the current, possibly unsaved,
  shared fields and the 023 region with its 023 fallback apply), takes
  `positions(source, tuning)` (which already honors strings off and the region) and maps each:
  `interval = 0 → root`; highlighted with `family(label) ∈ {third, fifth, seventh}` → that type;
  other highlighted → `highlight`; not highlighted (including dimmed layer notes) → `note`. The
  drawing's `root := referenceRoot(source)`; `name := name.trim() || diagramName(source, t)`;
  marks are replaced; shared fields are already shared. When `autoSource = null`, Start is disabled
  with "Choose a scale or chord first" in its visible hint and accessible name (FR-010).
- **Confirmation**: when the drawing already has marks (any marks, including on strings turned off,
  because they would be replaced), Start opens the existing `assets/js/dialog.ts` confirmation (the
  same one the tablature tuning warning uses) stating the number of marks to replace; Cancel
  changes nothing.
- **Rationale**: the stored diagram has one set of automatic fields and no "last automatic mode"
  field; the spec explicitly asks for an editor-only source and "its current, possibly unsaved,
  choices". Reusing `setMode` and `positions` guarantees SC-004 ("marks exactly the positions the
  automatic diagram marked, with the right type") by construction: there is one computation.
- **Alternatives considered**: snapshotting the whole automatic config when leaving it (would ignore
  strings or root changed in Manual, which are shared and therefore part of "current choices");
  converting from the stored value (ignores unsaved choices, contradicting the spec).

## R-07 Mark shapes, colors and the legend

- **Decision**: Manual marks render with `data-mark="<type>"` on the cell and on the legend swatch.
  Colors reuse the 022 degree tokens; each type also has a distinct silhouette, so no type depends
  on hue (Principle V, FR-004):

  | Type | Shape | Fill / border |
  |---|---|---|
  | note | hollow circle, 2-pt border | `degree.note-fill` / `degree.note-border` |
  | root | filled square (radius `radius.xs`) | `degree.root` |
  | third | filled circle | `degree.third` |
  | fifth | filled circle with an outer ring (gap ring) | `degree.fifth` |
  | seventh | filled circle with a dashed outer ring | `degree.seventh` |
  | highlight | hollow circle with a double border | `degree.other` |

  One new token, `border-width.mark-ring` (4 px), sizes the outer rings and the double border; it is
  added to `tokens.json` first and then to both `tokens.css` copies (the recorded 022/023 hand-copy,
  as no generator exists). The legend in Manual lists the types present in the order root, third,
  fifth, seventh, highlight, note, each with its swatch (same shape) and its name; marks on strings
  turned off do not count as present.
- **Rationale**: the design picture's brushes only vary color; the spec requires shape too, so the
  plan documents the shapes in `03-domain-components.md` § 11 in the same PR (Principle VIII). The
  shapes are pure CSS on the existing `.fb-note` element: no SVG, no new component.
- **Alternatives considered**: CSS `clip-path` polygons (clip away the border, so outlines vanish);
  letter badges (duplicate the interval text and crowd a 24-pt note).

## R-08 Keyboard, activation and announcements

- **Decision**: The board stays one tab stop (`#fretboard-board`, `aria-activedescendant`, arrows as
  022, reversed when mirrored). In Manual, `Enter`/`Space` on the board and `click` on a cell call
  the same `toggleMark(state, string, fret)` transition; in automatic modes both still do nothing.
  Cells keep `role="img"` with the name "String B, fret 13, C, third" / "…, empty" (mark names
  from new lower-case catalog entries). A dedicated `role="status"` element
  `#fretboard-manual-announce` receives "Added third on string B, fret 13", "Removed …",
  "Replaced note with highlight on …", "Cleared every mark", "Started from A Minor pentatonic:
  {count} marks". Activating a position on a string turned off does nothing and announces that the string
  is off (the mark would be invisible).
- **Mark-type group**: `#fretboard-marks`, `role="group"`, six 44-pt buttons
  `#fretboard-mark-<type>` with `aria-pressed`, each with its swatch and name.
- **Rationale**: matches the 022 keyboard model and spec scenario US6; the board is not a grid of
  buttons because 108 tab stops would break "one tab stop".
- **Alternatives considered**: `role="grid"` with `gridcell` buttons (would change the 022 board
  contract for all modes and the existing a11y specs); announcing through `#fretboard-status`
  (polite updates of the count would race with the action announcement).

## R-09 Drawing name field

- **Decision**: `<input type="text" id="fretboard-name">` with a visible `<label>`, placeholder from
  the catalog, inside the Manual toolbar. On `input`, the value is cut to 60 grapheme clusters with
  `Intl.Segmenter` (falling back to code points) and the caret kept at the end; `maxlength` is not
  used because it counts UTF-16 units, which refuses fewer than 60 user-perceived characters for
  emoji or combining marks. The model keeps the raw text; `serializeConfig` writes `name.trim()`, so
  trailing blanks never cause an unsaved change and the server receives the trimmed value.
- **Rationale**: US2-8 ("the field does not accept the extra characters") and the server's grapheme
  count must agree.
- **Alternatives considered**: `maxlength="60"` (disagrees with the server on non-BMP text).

## R-10 Status line, summary and practice identity

- **Decision**: `diagramName(c, t)` in `theory.ts` gains `mode = "manual"` → `c.name.trim()` or
  `t("fretboard.manual.default_name")` ("Manual drawing"). This single function feeds the editor
  status line, the exercise summary (`exercise_editor.ts`), and the session's accessible name, so
  "identified by its name" holds everywhere. In Manual, `statusText` never appends region frets
  (`regionFrets` returns 0–17 for manual) and counts marks on strings that are on.
  The session panel (`renderSession`) gains a visible caption line `#practice-fretboard-name`
  "{name} · {count} notes" above the existing "Frets {from}–{to}" line, for every mode, so the name
  is visible and not only spoken (FR-016).
- **Rationale**: one name function prevents drift between editor, summary and session.
- **Alternatives considered**: a manual-only caption (two session layouts for one panel).

## R-11 Positions, crop and region in Manual

- **Decision**: `positions(c, t)` gains a manual branch returning one `Position` per mark on an
  enabled string, with `mark: MarkType` set and `kind`/`family`/`highlighted` derived from the type
  (root → family root; third/fifth/seventh → that family; highlight → other; note → not
  highlighted). The region is ignored in Manual (`inRegion` and `regionFrets` short-circuit to the
  whole neck), so neither the editor dims frets nor the session crops to a region. The 022 `crop`
  is unchanged: lowest to highest marked fret, widened to at least five frets inside 0–17
  (FR-016). With a count of 0, `renderSession` returns `null` and the engine shows the existing
  no-diagram notice (US2-6).
- **Rationale**: every consumer (board, legend, status, session, Start) already goes through
  `positions`; one branch keeps them consistent and offline (Principle I).
- **Alternatives considered**: a parallel `markPositions` API (every consumer would need a mode
  switch).

## R-12 Tuning warning

- **Decision**: `assets/js/fretboard/model.ts` exports `affectsTuning(value: string): boolean`
  (blank or unreadable → false; manual → count of marks on strings that are on > 0; automatic →
  true). `assets/js/tablature/editor.ts` replaces its `input.value !== "blank"` test with it. The
  warning texts stay the existing `tablature.warning.tuning_fretboard` / `tuning_both` wordings. On
  confirm, the existing `fm:tuning-change` event re-renders the board: marks keep string and fret,
  note names and Interval text are recomputed (FR-012).
- **Rationale**: the count rule lives next to the model; parsing the hidden input avoids hook
  mount-order coupling between the two editors.
- **Alternatives considered**: a `data-active` attribute written by the fretboard hook (the
  tablature hook could read it before the fretboard hook mounts).

## R-13 Unsaved changes and Save failure

- **Decision**: no new mechanism. Every manual transition goes through `apply()`, which writes the
  hidden input and dispatches `fm:fretboard-change`; `exercise_editor.ts` compares by value with
  `sameFretboard`, whose serializer now includes sorted marks and the trimmed name, so
  place-then-remove is not dirty and Start/Clear are dirty. A failed Save keeps the client state
  (the hook owns the DOM with `phx-update="ignore"`); `fretboard:stored` adoption after a successful
  Save is unchanged.

## R-14 Testing strategy

- **ExUnit**: `fretboard_test.exs` refusal table (unknown type, string 0/7, fret −1/18, duplicate
  position, name of 61 graphemes and of 60 graphemes with emoji accepted, marks not a list, mark
  with an extra key), absent marks/name defaults, sort and trim, manual keeps automatic fields as
  given; `migrations_test.exs` backfill/rollback; `exercise_editor_live_test.exs` save → reopen,
  forged values; `plans_test.exs` copy independence and payload carries marks/name;
  `exercises_live_test.exs` list text "fretboard" for a manual drawing with no marks.
- **Vitest**: `music_theory` (manual positions, labels incl. ♯5/♭♭7, tuning recompute, name
  fallback, crop of marks); `fretboard_model` (toggle/replace/remove table, sort, autoSource
  transitions, Start mapping over all 12 scales × 12 roots and all 16 chords × 12 roots for SC-004,
  Clear, `affectsTuning`); `fretboard_view` (shapes, legend, names, status text); `fretboard_editor`
  (click/Enter/Space, announcements, Start confirmation, name cutting); `practice_engine` (manual
  session crop, name caption, empty notice); `tablature_editor` (warning rules); `catalog`.
- **Playwright 1.65.2 + axe**: new `e2e/tests/fretboard-manual.spec.ts` (US1–US5 flows), additions
  to `fretboard-a11y` (keyboard-only, axe in Manual), `fretboard-layout` (320/1440, 44-pt targets),
  `fretboard-save` (save/reopen, leave guard) and `fretboard-practice` (session crop, offline).
