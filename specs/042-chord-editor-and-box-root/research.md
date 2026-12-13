# Research: Chord Editor and Box Root (042)

Phase 0 of [plan.md](plan.md). Every decision builds on feature 041 (chord diagrams, merged in
PR #85), whose decisions R-01 … R-19 in `specs/041-add-chord-diagrams-and-move/research.md` still
hold unless one is replaced below. Design source: `docs/system-design/03-domain-components.md` §28
(merged in PR #86), reference behavior in `docs/system-design/screens/source/Exercicio.dc.html`
(`chordTheory`, `chordPcs`, `chordVoicings`, `chordGuess`, `chordView`, editor draft block).

No "NEEDS CLARIFICATION" remained in the Technical Context; the items below record the technical
choices the spec leaves open.

---

## R-01 Where the root and variation are stored

- **Decision**: two optional keys added to each element of the existing `exercises.chords` jsonb
  list: `"root"` and `"variation"`. Both present or both absent (FR-028). No migration of existing
  rows: a chord without the keys stays valid.
- **Rationale**: 041 R-01 stores chords as self-describing maps in one jsonb column; root and
  variation are per-chord facts, saved whole with the list, and copied by every path that already
  copies `chords`. No path needs a change to carry them except validation and normalization.
- **Alternatives considered**: a separate column per exercise (wrong grain: it is per chord);
  rewriting stored chords to add `null` keys (needless write; absent already means "no root").

## R-02 Stored encoding of root, variation and the thumb

- **Decision**:
  - `root` is one of `"C" "C#" "D" "D#" "E" "F" "F#" "G" "G#" "A" "A#" "B"` (ASCII `#`, sharps
    only). The display turns `#` into `♯`.
  - `variation` is one of the sixteen reference ids, in §28.7 order:
    `maj m 7 maj7 m7 sus2 sus4 6 m6 add9 9 dim m7b5 dim7 aug 5`.
  - `finger` is the integer 1–4 or the string `"T"`.
- **Rationale**: ASCII avoids Unicode-normalization traps in JSON comparisons (snapshot
  "unpublished changes" check, `sameChords` in the client) and in hand-written team content
  inputs. The variation ids are exactly the reference implementation's ids, so the ported
  algorithms need no translation table. A finger stays a number when it is a number, so every
  chord saved by 041 is unchanged.
- **Alternatives considered**: `"C♯"` in storage (two code-point forms of the same text, harder to
  type in team content JSON); pitch-class integers 0–11 (unreadable in exports and snapshots);
  fretboard ids from `formulas.json` (`dom7`, `half_dim`, …) — the set differs (no power chord,
  has `min_maj7`), so the mapping would be partial anyway; the catalog mapping lives in one table
  instead (R-11).

## R-03 Where the exercise's label mode is stored

- **Decision**: a new column `exercises.chord_label_mode text NOT NULL DEFAULT 'notes'` with the
  check `exercises_chord_label_mode_valid` (`IN ('notes','intervals')`). Migration generated with
  `mix ecto.gen.migration add_chord_label_mode_to_exercises`. The schema field uses a small custom
  Ecto type `Fretmonk.Exercises.ChordLabelMode`:
  - `cast/1` accepts only `"notes"`/`"intervals"` (atoms or strings); anything else is a changeset
    error `chords.error.label_mode` (spec clarification: "any other submitted value is rejected").
  - `load/1` maps `"intervals"` to `:intervals` and **every other value** (including `nil` and the
    earlier `"fingers"`) to `:notes` (FR-003).
  - `dump/1` writes `"notes"` or `"intervals"`.
- **Rationale**: one value per exercise (spec Key Entities) is a column, not a jsonb wrapper around
  the list (which would change the shape of `chords` in every copy and export path). The check
  keeps the column closed; the lenient loader and the reader helpers (`ChordLabelMode.read/1`) are
  where "fingers reads as notes" happens for documents that never touched the column: publication
  snapshots, team content inputs and cached session payloads.
- **Alternatives considered**: `Ecto.Enum` (raises on an unknown stored value, so a legacy value
  would crash a read); a `:string` field with ad-hoc normalization at each call site (scatters the
  rule over ~10 paths); storing the mode inside each chord (spec says one per exercise).

## R-04 "The next save writes notes" (FR-003)

- **Decision**: the editor always submits `exercise[chord_label_mode]` from its hidden input, whose
  initial value is the loaded (normalized) mode. Any save therefore writes `notes` or `intervals`.
  The DB check means no row can hold another value; jsonb documents (snapshots, team inputs) are
  normalized on read and rewritten in normalized form whenever they are produced again.
- **Rationale**: satisfies FR-003 without a data migration.

## R-05 Chord theory lives in the music-theory module

- **Decision**: a new file `assets/js/music/chords.ts` holds the variation table (§28.7), the
  pitch-class helpers, the interval labels (FR-029), `suggestShapes(root, variation)` (port of
  `chordVoicings`) and `recognize(strings, startingFret)` (port of `chordGuess`). It is re-exported
  from `assets/js/music/theory.ts`, so `music/theory` stays the single entry point the stack table
  names ("Music theory: a single TypeScript module … chords …, shared by editor and session").
  `assets/js/chords/presets.ts` is deleted (FR-012).
- **Rationale**: 041 R-04 kept chord boxes out of the theory module because they carried no
  theory. They now do (notes, intervals, recognition, suggestions), and the session renders notes
  and intervals too, so the code must be shared. Keeping the chord-specific table in its own file
  under `music/` avoids growing `theory.ts`, whose chord ids (`formulas.json`) serve the fretboard
  and differ from the sixteen chord-box variations.
- **Alternatives considered**: putting it in `assets/js/chords/` (would be a second theory module,
  contrary to the stack row); extending `formulas.json` (needs omittable tones and symbols the
  fretboard does not use, and a power chord the fretboard catalog must not offer).

## R-06 Porting the suggestion algorithm

- **Decision**: port `chordVoicings` line by line, including its constants:
  - windows `w = 0…9` (window covers frets `w+1 … w+4`; open strings only when `w ≤ 1`);
  - bass string index `m ∈ {0,1,2}` (6th, 5th, 4th) whose note must be the root;
  - last sounding string `e` from `max(m + minStrings − 1, 3)` to 5, where
    `minStrings = min(4, tones + 1)`;
  - every string between `m` and `e` sounds a chord tone; strings above `e` are muted;
  - required (non-omittable) tones present; at least one fretted note; span `hi − lo ≤ 3`;
    no open string when `hi > 4`;
  - barre when ≥ 2 notes share `lo`, every string from the barre's first string to `e` is at
    `≥ lo`, the last sounding string is at `lo`, and there are ≥ 4 fretted notes; fingers =
    `1 + notes above lo` with a barre, else number of fretted notes; reject `> 4`;
  - score `(opens ? 0 : lo)·1.2 + fingers·0.7 + (hi−lo)·0.5 − sounding·1.1 − opens·0.4 + (5−e)·0.8
    + (any tone missing ? 1.5 : 0)`; stable ascending sort;
  - pick one per bucket `(opens ? "o" : lo) + ":" + m` first, then fill to six by score;
  - starting fret `1` when `hi ≤ 5`, else `lo`; rows `fret − start + 1`; fingers numbered by
    (fret, string-from-6th) with barre notes at `lo` all `1` and the rest from 2;
  - caption: `open` when any string is open, else `fret lo`; `barre` variant when a barre exists.
  The result is memoized per `(root, variation)` in a module-level `Map` (at most 192 entries).
- **Stored shape mapping**: reference `s[i] = −1/0/row` → `{state: muted|open|fretted, row}`;
  reference `fg[i]` → `finger`; reference `barre.from` (string index, 0 = 6th) →
  stored `from = 6 − index` (041 R-02 stores the real string number).
- **Rationale**: the clarification fixes "port the reference scoring and bucket spread as-is"; the
  FR-025 checks are its acceptance test. The JavaScript `Array.prototype.sort` is stable since
  ES2019, so ties resolve in generation order exactly as in the reference.
- **Verification**: a Vitest table test asserts the first suggestion for each FR-025 chord
  (C `x32010`, G `320003`, D `xx0232`, Am `x02210`, Em `022000`, F `133211` with a barre from the
  6th string at fret 1, Am7 `x02010`, E7 `020100`, Cmaj7 `x32000`) and that every result obeys the
  rules (≤ 6, root in bass, all tones in chord, required tones present, ≤ 4 fingers).
- **Alternatives considered**: a hand-written chord dictionary (rejected by §28.7: "computed, not
  taken from a hand-made dictionary"); computing on the server (adds a round trip per select
  change; the stack forbids waiting on the server while editing).

## R-07 Porting recognition

- **Decision**: port `chordGuess`: sounding pitch classes in string order from the 6th; fewer than
  two sounding strings → no name; roots tried bass first, then the other distinct pitch classes in
  string order; variations in §28.7 order; match = every distinct pitch class is a tone and every
  required tone is present; slash name `"<root><symbol>/<bass>"` when root ≠ bass. Returns
  `{root, variation, name} | null`.
- **Note on "two sounding strings"**: the reference counts sounding *strings*, not distinct pitch
  classes, so two strings on the same note then fail every variation except none, and no name is
  offered — consistent with the edge case "one sounding string only".
- **Verification**: Vitest asserts `x02210 → Am`, `332010 → C/G`, `xx0212 → D7`, a single string
  → `null`, and a cluster with no match → `null`.

## R-08 Chord box rendering changes

- **Decision**: extend `assets/js/chords/view.ts` (one SVG renderer stays, 041 R-06):
  - New `mini` size (92 wide, rows 16, notes 10, 1-point lines, 3-point nut, 8-point markers, `○`
    for open, `×` for muted, no text, no root color, no name, no fingers row, no fret number).
  - Circles carry a `<text>` label (note or interval) instead of the finger; root circles add
    `chord-box__note--root` (accent fill); an open root marker adds `chord-box__marker--root`.
  - Fingers row: an HTML row of six equal columns below the SVG (`chord-box__fingers`), fixed
    height per size (18; 24 in the editor), `aria-hidden`.
  - Starting fret number: an SVG `<text class="chord-box__fret-number">` left of the first row,
    only when `starting_fret > 1`; the box reserves a left gutter so the number never overflows.
  - Caption under the box (`captionText`, `chord-box__caption`) is removed; the editor keeps only
    the orientation line "Fingers below each string · 6th string on the left" under its box.
  - `renderChordBox(chord, size, mode)` and `renderChordRow(chords, size, mode)` take the label
    mode; `effectiveMode` returns `notes` when the chord has no root (FR-009).
- **Tokens**: the mini geometry and the fingers-row heights are added to `tokens.json` (dimension
  group of the chord box) and regenerated into `tokens.css` before use, as Principle VIII requires;
  the accent fill uses `--fm-color-accent-default`, lines `--fm-color-border-neutral-emphasis`,
  text `--fm-color-text-secondary`, circle text `--fm-color-bg-page`.
- **Rationale**: the existing renderer is already the single drawing path for the editor, session,
  template view and published plan; extending it changes every display at once, which FR-030 and
  US2 require.

## R-09 Text alternative

- **Decision**: `assets/js/chords/alt.ts` builds per string: muted → `chord.alt.string.muted`;
  open → `chord.alt.string.open {label}`; fretted → `.fretted {fret, label}`, `.finger {fret,
  label, finger}` or `.thumb {fret, label}`; then `chord.alt.barre`. `label` is the note or
  interval of the effective mode (FR-011). The mini box inside a shape button is `aria-hidden`; the
  button's name is the caption plus the chord name (R-12).

## R-10 Editor state model

- **Decision**: `assets/js/chords/model.ts` gains draft fields `root`, `variation`, `nameAuto` and
  state field `labelMode`; the `Chord` type gains optional `root`, `variation` and
  `finger?: 1|2|3|4|"T"`. New/changed transitions:
  - `initial(chords, labelMode)` → draft root `C`, variation `maj`, name `"C"`, `nameAuto: true`.
  - `setRoot` / `setVariation` → change only root/variation, and the name when `nameAuto`
    (FR-014, FR-016). Never touch strings, fingers, barre, starting fret.
  - `setName` → `nameAuto = false`.
  - `restoreAutoName` → name = auto, `nameAuto = true`.
  - `applyShape(shape)` → copies strings, fingers, barre, starting fret; keeps name (FR-015);
    clears `selected`.
  - `adoptRecognized(guess)` → root, variation, name; `nameAuto = (name === auto)` (clarification).
  - `setFinger(f)` accepts `"T"`.
  - `pressCell` / `pressMarker` clear that string's finger (clarification).
  - `reset` / `submit` → blank draft keeping root and variation, automatic name (clarification).
  - `edit(i)` → `nameAuto` only when the chord has a root and its name equals the auto name; a
    chord with no root opens on `C`/`maj` with its name kept as custom (FR-020).
  - `setLabelMode(mode)` → updates `labelMode`, marks the exercise unsaved (FR-013).
  - `toStored` writes `root` and `variation` always (the editor always has both, FR-028).
  - `sameShape(a, b)` → equal starting fret and six string states (fingers and barre ignored)
    decides the pressed suggestion (clarification).
- **Unsaved state**: label mode changes go through the hidden input `#exercise_chord_label_mode`
  (compared against the baseline by `exercise_editor.ts`), so switching back to the stored value
  clears "unsaved" just like other fields. Draft-only edits (root, variation, name) keep using the
  `draftTouched` flag (041 R-05).

## R-11 Variation names and symbols in the catalogs

- **Decision**: one table in `music/chords.ts` maps each variation id to its symbol and its name
  key. Names reuse the existing app keys (design `chord.*` ↔ app `fretboard.chord.*`, as mapped in
  041 contracts/ui.md § 7): `maj→major`, `m→minor`, `7→dom7`, `maj7→maj7`, `m7→min7`, `sus2`,
  `sus4`, `6→maj6`, `m6→min6`, `add9`, `9→dom9`, `dim→diminished`, `m7b5→half_dim`, `dim7`,
  `aug→augmented`, and the new `5→fretboard.chord.power` (design `chord.power`). The option text is
  `editor.chords.quality.option {name} ({symbol})`, or `{name}` alone for `maj` (no symbol).
  `fretboard.chord.power` is declared in the catalog coverage allow-list so the fretboard catalog
  test does not expect it in `CHORDS`.
- **Rationale**: FR-014 / issue §6 "variation names reuse the existing `chord.*` keys".

## R-12 Accessible names and roles of new controls

- **Decision**:
  - Root and Variation: native `<select>` with `<label for>` (`#chord-root`, `#chord-variation`).
  - Suggested shapes: `role="group"` labelled by the "Suggested shapes for Am7" heading; each
    shape a native `<button aria-pressed>` whose name is "Am7, fret 5 · barre" (chord name +
    caption text), with the mini box `aria-hidden`.
  - Label mode (editor and session): the existing pressed-button segmented control (02 segmented
    control, 041 used it for barre) in a `role="group"` named by `editor.chords.labels.title`.
  - Status line: `<p role="status" aria-live="polite" id="chord-heard">`, with the "Use [name]"
    `<button>` outside the live region so re-rendering the link does not re-announce.
  - "Back to the automatic name" is a `<button>` styled as a link (it acts, does not navigate).
  - Finger chip `T` has `aria-label="Thumb"` (`editor.chords.finger.thumb`); 1–4 use
    `editor.chords.finger.number`.
- **Rationale**: FR-027, SC-005, Principle V.

## R-13 Session control

- **Decision**: `assets/js/practice/material.ts` renders the chords subhead as a row: title on the
  left, the segmented control (`#practice-chords-labels`, options `#practice-chords-labels-notes`,
  `#practice-chords-labels-intervals`, 36-point options) on the right. The current mode lives in the
  `Material` instance, keyed by the block's exercise: it is set from `block.chord_label_mode`
  whenever a block's material is shown (`show(block)`), and a click re-renders only the chords row.
  Nothing is written to IndexedDB, localStorage or the server (FR-021). The head row is shown even
  when the chords block is the only material part (the control must be reachable).
- **36-point options**: drawn at 36 points as 03 §28.4 specifies, with each option's hit area
  extended to 44 points (transparent pseudo-element or padding) so Principle V's target size
  holds; `chords-layout.spec.ts` measures it. Recorded in Complexity Tracking.
- **Payload**: `Plans.day_blocks` selects `chord_label_mode`; `PracticeBlock.chordLabelMode`
  defaults to `"notes"` when the key is absent (blocks cached before this feature).

## R-14 Read-only displays (FR-030)

- **Decision**: `material_view.ts` reads `data-chord-label-mode` beside `data-chords`;
  `ExerciseComponents.material_view` and `GalleryComponents` pass the exercise's mode
  (`/exercises/:id` template view, `/gallery/plans/:key`, `/gallery/publications/:id`). The editor
  list cards follow the section's (unsaved) mode.

## R-15 Copy, publish and export paths

- **Decision**: chords already travel through every path (041 R-11); root, variation and `"T"`
  ride along once `Chords.normalize/1` keeps them. `chord_label_mode` is added next to `chords` on
  each path:
  - `Plans.day_blocks` (session payload), `Plans` gallery/team copy `insert_copy` (`:663`);
  - `Gallery` locked templates and detail (`:522`, `:658`);
  - `Templates.display_attrs` / customization prefill, `Templates.Input` + `MaterialInput`
    (team content, optional field, defaults to `notes`), `Templates.Material` comparison;
  - `Publications.Snapshot`: `"chord_label_mode"` emitted **only when `intervals`** (same pattern
    as 041 R-12 for `chords`), read back with `ChordLabelMode.read/1`, so existing publications do
    not turn "changed";
  - `DataExport`: `"chord_label_mode"` per exercise (additive; format version stays 1);
  - `ExerciseEditorLive`: params, baseline, recover, `template_values`.
- **Rationale**: FR-004, SC-003.

## R-16 Server validation (FR-028)

- **Decision**: `Fretmonk.Exercises.Chords.valid_chord?/1` accepts the optional keys `root` and
  `variation` (both or neither; values from the closed lists; `nil` for both is the same as absent)
  and a finger in `1..4` or `"T"`. Any violation keeps the existing `{:error, :invalid}` →
  `chords.error.invalid`; nothing is stored. `normalize/1` keeps `root`/`variation` only when
  present and drops them when both are `nil`.

## R-17 Strings

- **Decision**: client catalog (`assets/js/i18n/locales/{en-US,pt-BR}.json`), using the app's
  snake_case convention from 041:
  - **Add**: `editor.chords.labels.title`, `.labels.note`, `.labels.interval`, `.root`,
    `.quality`, `.quality.option`, `.shapes`, `.shapes.empty`, `.shape.open`, `.shape.fret`,
    `.shape.barre`, `.name.auto`, `.heard`, `.heard.none`, `.heard.unknown`, `.heard.use`,
    `.finger.number`, `.finger.thumb`, `chord.alt.string.thumb`, `fretboard.chord.power`, plus
    `practice.material.chords.labels` (group name in the session; same text as
    `editor.chords.labels.title`).
  - **Remove**: `editor.chords.presets`, `editor.chords.caption.first`,
    `editor.chords.caption.from`.
  - **Reword**: `editor.chords.error.empty`, `editor.chords.caption.orientation`,
    `chord.alt.string.open|fretted|finger` (now take `{label}`).
  - Server (Gettext): reword `editor.chords.intro`; add `chords.error.label_mode` in `errors.po`.
  Texts come verbatim from `docs/system-design/strings.{en-US,pt-BR}.json` lines 402–458 and 572.
- **Rationale**: FR-026, SC-006; `mix precommit` runs `gettext.extract --check-up-to-date` and the
  catalog tests compare the two locales.

## R-18 Tests

- **Decision**:
  - ExUnit: `chords_test.exs` (root/variation/thumb accepted, half pairs and unknown values
    rejected), `exercises_test.exs` (label mode default, cast, reject, legacy load), copy/export/
    snapshot tests extended (template customize, plan publish/copy, gallery copy, export, snapshot
    "unchanged" for an exercise in `notes`), `exercise_editor_live_test.exs` (hidden input saved).
  - Vitest: new `assets/test/music_chords.test.ts` (variations table, FR-025 suggestions and
    recognition, interval labels incl. "9"); `chords_model`, `chords_view`, `chords_alt`,
    `chords_editor` updated (selects, shapes, auto name, status line, T finger, clear, legacy
    chord); `practice_material.test.ts` (session control, reset per exercise, no write).
  - Playwright: `chords-editor.spec.ts` rewritten for the issue's acceptance list (A + Minor 7th
    → Am7, shape at fret 5, intervals, auto-name link, `332010 → Use C/G`, legacy chord re-save);
    `chords-practice.spec.ts` (switch, all boxes change, reload resets, exercise unchanged);
    `chords-a11y.spec.ts` (names, keyboard reach, polite status); `chords-layout.spec.ts`
    (320 no overflow, 44-point targets); `e2e/support/chords.ts` replaces `addPreset` with
    `addShape(page, root, variation, index)`; `conformance.ts` audits the new states.

## R-19 Out of scope

Other tunings (boxes always assume E A D G B E, independent of the exercise's tab tuning),
left-handed mirror, other fret counts, more than one mark per string, playback — as the spec
states. The fretboard editor's chord catalog is unchanged.
