# Feature Specification: Chord Editor And Box Root

**Feature Branch**: `feature/042-chord-editor-and-box-root`

**Created**: 2026-12-13

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/ad-hoc/042-chord-editor-and-box-root.md (GitHub issue #87): chord editor and box with root and variation selects, suggested shapes, fingers row, notes or intervals."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Build a chord from a root and a variation (Priority: P1)

An exercise author opens the chord editor, which starts on C major. They pick a root and a variation (for example A and "Minor 7th"). The chord is named automatically (Am7). They see up to six suggested playable shapes, each with a small preview and a caption (such as "open strings", "fret 5", "fret 5 · barre"). Choosing a shape copies its notes, fingers, barre and starting fret into the editor box without touching the name. The shape that matches the box is shown as pressed.

**Why this priority**: This replaces the common-chord chips and is the core way authors create chords.

**Independent Test**: Choose A and Minor 7th, confirm the name is Am7 and shapes are listed, choose one and confirm the box is filled.

**Acceptance Scenarios**:

1. **Given** a new chord, **When** the editor opens, **Then** the root is C and the variation is major.
2. **Given** root A and variation Minor 7th, **When** the author views the suggestions, **Then** up to six shapes are listed and choosing one fills the box.
3. **Given** notes already drawn in the box, **When** the author changes root or variation, **Then** the drawn notes do not move.
4. **Given** no shape fits, **When** suggestions are shown, **Then** an explanatory empty-state sentence is shown.
5. **Given** the author types a custom name, **When** they later change root or variation, **Then** the name stays, and a link "Back to the automatic name (Am7)" restores it.
6. **Given** notes drawn that do not match the selects, **When** the status line shows a different recognized chord, **Then** a "Use [name]" link adopts root, variation and name.
7. **Given** the box is cleared, **Then** root and variation are kept and everything else is emptied.

---

### User Story 2 - Read the chord box with notes or intervals, fingers below (Priority: P1)

Anyone viewing a chord box sees each circle labeled with the note name (sharps only) or the interval from the root. Fingers (1–4 or T for thumb) appear in a row under the box aligned with the six strings. When the chord starts above the first fret, the fret number appears at the left of the first row; no caption sits under the box. The root is highlighted in the accent color.

**Why this priority**: It changes how every chord is displayed, in the editor and in the session.

**Independent Test**: Render chords at the first position and at fret 5, in both label modes, and verify circles, markers, fingers row and fret number.

**Acceptance Scenarios**:

1. **Given** notes mode, **When** a chord is shown, **Then** circles show note names; in intervals mode they show intervals (1, ♭3, 5, ♭7; "9" in add9 and 9 chords).
2. **Given** a starting fret above 1, **Then** that number shows at the left of the first row; at the first position nothing shows and the nut is thick.
3. **Given** fretted strings with fingers set, **Then** the fingers row shows each finger under its string, blank under open/muted strings or when unset, and the row keeps its height when empty.
4. **Given** an open string, **Then** its marker above the box shows the note or interval; a muted string shows ×.
5. **Given** a chord with a root, **Then** root circles and an open root marker use the accent color; **Given** no root, **Then** nothing is highlighted and intervals mode shows notes.
6. **Given** a screen reader, **Then** the text alternative states per string: state, note or interval, then finger (or thumb) when set.
7. **Given** suggested shapes, **Then** a compact mini size is used (92 wide, 16 per row) with plain circles, ○ for open strings, × for muted strings, no text in circles, no root color, and no name, fingers row or fret number.

---

### User Story 3 - Choose the label mode in editor and session (Priority: P2)

In the editor, a "Show inside the notes" control (Notes / Intervals) applies to the box being drawn and the chord cards and marks the exercise as unsaved. In the session, the "Chords" head has the same control, starting on the exercise's mode; switching changes only that session's view.

**Why this priority**: Valuable but secondary to building and reading chords.

**Independent Test**: Switch the mode in a session and verify all boxes change and the exercise is unchanged afterward.

**Acceptance Scenarios**:

1. **Given** the editor, **When** the mode is switched, **Then** the exercise shows unsaved changes and saving stores the mode.
2. **Given** a session, **When** the control is switched, **Then** all boxes change at once, the exercise is not modified, and the choice is not remembered next time.
3. **Given** an earlier stored mode "fingers", **Then** it is read as notes.

---

### User Story 4 - Recognize what was drawn (Priority: P2)

A status line under the editor box lists the distinct notes drawn and the recognized chord, "no recognized name", or "No note marked yet." It is announced politely to assistive technology. Recognition tries the bass note as the root first and names slash chords.

**Why this priority**: Helps authors verify and name chords but is not required to draw them.

**Independent Test**: Draw `332010` with the selects on C major and confirm "recognized as C/G" and a "Use C/G" link.

**Acceptance Scenarios**:

1. **Given** `x02210`, **Then** Am is recognized; `332010` gives C/G; `xx0212` gives D7.
2. **Given** a recognized chord differing from selects or name, **When** "Use [name]" is chosen, **Then** root, variation and name are adopted.

---

### User Story 5 - Existing data keeps working (Priority: P2)

Chords saved before this change open and display in notes mode with their fingers below, and can be saved again. A chord without a root opens on C major and the status line offers the recognized chord. Customizing a template and publishing or copying a plan carry the new fields.

**Why this priority**: Protects existing content.

**Independent Test**: Open a legacy chord, save it, copy a plan, and verify nothing is lost.

**Acceptance Scenarios**:

1. **Given** a legacy chord with no root or variation, **Then** it opens, displays and re-saves without error.
2. **Given** a chord with root, variation and thumb finger, **When** a template is customized or a plan is published/copied, **Then** those values are preserved.

---

### Edge Cases

- Chord with no notes marked: status line says "No note marked yet."; suggestions still follow the selects.
- Strings with a finger set but not fretted (open/muted): fingers row stays blank under them.
- Shapes far up the neck: fret number shows; fingerings are computed and may be unusual.
- Tuning: chord boxes always assume standard tuning (E A D G B E), independent of the exercise's tablature tuning; other tunings are out of scope.
- One sounding string only: no recognized name is offered.
- A recognized slash chord (e.g. C/G) adopted via "Use C/G" becomes a custom name, so the "Back to the automatic name (C)" link appears.
- Both Portuguese (pt-BR) and English (en-US) must be complete; removed texts no longer appear.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A chord MUST optionally store a root (one of twelve notes) and a variation (one of sixteen types); chords without them remain valid.
- **FR-002**: A finger value MUST allow thumb (T) in addition to 1–4.
- **FR-003**: An exercise MUST store one chord label mode, `notes` (default) or `intervals`; an absent value, a stored `fingers` value, or any other unknown value MUST be read as `notes`, and the next save of the exercise writes `notes`.
- **FR-004**: Customizing a template, publishing a plan, copying a plan (own or from the gallery) and the data export MUST carry root, variation, thumb fingers and the exercise's label mode unchanged.
- **FR-005**: The chord box MUST show note names (sharps only) or intervals in circles by label mode, with "9" for the ninth in add9 and 9.
- **FR-006**: The chord box MUST show a six-column fingers row under the box with fixed height, and MUST NOT show the caption under the box.
- **FR-007**: The chord box MUST show the starting fret as a bare number at the left of the first row when above 1, and nothing at the first position.
- **FR-008**: Open-string markers MUST show the note or interval; muted strings show ×.
- **FR-009**: The root MUST use the accent color (circles and open root marker); a chord without a root MUST highlight nothing and show notes even when intervals are requested.
- **FR-010**: A mini box size MUST exist for suggested shapes: 92 wide, 16 per row, 1-point lines, 3-point nut, plain circles with no text and no root color, `○` above open strings and `×` above muted strings, and no name, fingers row or fret number.
- **FR-011**: The text alternative MUST describe per string the state, note or interval, then finger or thumb when set.
- **FR-012**: The editor MUST remove "Start from a common chord" and its chips.
- **FR-013**: The editor MUST offer the label mode control, applied to the box and chord cards, marking the exercise unsaved.
- **FR-014**: The editor MUST offer native Root and Variation selects (Root lists C to B with sharps; Variation lists the sixteen types in §28.7 order, each as its name followed by its symbol in parentheses when it has one), starting a new chord on C major, and changing them MUST NOT move drawn notes, fingers, barre or starting fret.
- **FR-015**: The editor MUST list up to six suggested shapes with mini box and caption; choosing one copies notes, fingers, barre and starting fret and leaves the name; the matching shape is shown pressed; an empty list shows its sentence.
- **FR-016**: The name MUST be automatic (root plus variation symbol, e.g. "Am7", "C", "F♯dim") and follow the selects until the author types in the name field; from then on it stays as typed and a link "Back to the automatic name ([auto])" is shown whenever the name differs from the automatic name, and restores it (resuming automatic mode).
- **FR-017**: A status line MUST show the distinct notes drawn and the recognized chord, "no recognized name", or "No note marked yet.", announced politely, with a "Use [name]" link when the recognized chord differs from the selects or name.
- **FR-018**: Finger chips MUST include T with the accessible name "Thumb"; the chosen finger appears in the fingers row. Under the editor box, the fingers row is followed by the line "Fingers below each string · 6th string on the left".
- **FR-019**: "Clear" MUST keep root and variation and empty the rest.
- **FR-020**: Editing a chord saved without a root MUST open it on C major, with the status line offering the recognized chord.
- **FR-021**: The session "Chords" head MUST have the same two-option control, starting on the exercise's mode, affecting only the session view without writing to the exercise or being remembered.
- **FR-022**: The sixteen variations MUST have their symbols, intervals and omittable tones as in the design table (design doc §28.7).
- **FR-023**: Suggested shapes MUST follow the design rules: four-fret window, root in the bass on the 6th, 5th or 4th string, every sounding note a chord tone, required tones present, at most four fingers, barre detection, ranking and spread over the neck.
- **FR-024**: Recognition MUST try the bass note first as root and name slash chords; shape suggestion and recognition apply to standard tuning only (the chord box always assumes standard tuning, so they always run in this feature).
- **FR-025**: Expected checks: first suggestions C `x32010`, G `320003`, D `xx0232`, Am `x02210`, Em `022000`, F `133211` with barre, Am7 `x02010`, E7 `020100`, Cmaj7 `x32000`; recognition `x02210`→Am, `332010`→C/G, `xx0212`→D7.
- **FR-026**: All new texts MUST exist in pt-BR and en-US; obsolete texts (common-chord chips, first-position/from-fret captions) MUST be removed and reworded texts updated.
- **FR-027**: Both selects, every shape button, the label control and the status line MUST be keyboard-reachable and named.
- **FR-028**: The server MUST reject a chord whose root is not one of the twelve sharps-only note names, whose variation is not one of the sixteen variation identifiers, that has a root without a variation or a variation without a root, or whose finger is not 1–4 or `T`; such a save fails with the existing invalid-chords error and nothing is stored.
- **FR-029**: Interval labels MUST come from the fixed list 1, ♭2, 2, ♭3, 3, 4, ♭5, 5, ♯5, 6, ♭7, 7 by semitones above the root (0–11), for every sounding note whether or not it belongs to the variation, except that 2 semitones read "9" when the variation is add9 or 9.
- **FR-030**: Every read-only display of an exercise's chords outside the editor and session (e.g. the published plan view in the gallery) MUST use the exercise's stored label mode.

### Key Entities

- **Chord**: name, six string states, fingers (1–4 or T), barre, starting fret, optional root, optional variation (root and variation are both present or both absent).
- **Chord variation**: one of sixteen types with a symbol, intervals and omittable tones.
- **Exercise chord label mode**: notes or intervals, stored per exercise.
- **Suggested shape**: computed candidate fingering for a root and variation (not stored).

## Clarifications

### Session 2026-12-13 (clarify reviewer)

Derived from `docs/system-design/03-domain-components.md` §28 and the reference behavior in `docs/system-design/screens/source/Exercicio.dc.html` (`chordTheory`, `chordVoicings`, `chordGuess`, editor draft logic), unless marked *assumed default*.

- Q: Which fields count when deciding that a suggested shape button is "pressed" (matches the box)? → A: The starting fret and all six string states (muted/open/row) are equal; fingers and barre are not compared. (Source: reference `same()`.)
- Q: How does a suggested shape choose its starting fret and fingers? → A: Starting fret is 1 when the highest fretted note is at fret 5 or below, otherwise the lowest fretted fret. Fingers are numbered in order of fret then string (6th first); with a barre, every note on the barre fret gets 1 and the rest count up from 2. Caption: "open strings" when any string is open, otherwise "fret N" (N = lowest fretted fret), with " · barre" appended when a barre is detected. (Source: reference `chordVoicings`.)
- Q: When several variations or roots match the drawn notes, which is recognized? → A: Roots are tried in order: the bass note first, then the remaining distinct pitch classes in string order from the 6th string; for each root, variations are tried in the §28.7 table order; the first match wins. A match requires every distinct sounding pitch class to be a tone of the variation and every non-omittable tone present. Recognition needs at least two sounding strings; with fewer, no name is offered. (Source: reference `chordGuess`.)
- Q: When is the "Use [name]" link shown, and what does it set? → A: Shown when a chord is recognized and its root, its variation or its name (including the slash part) differs from the current root select, variation select or name. Choosing it sets root, variation and name to the recognized ones; the name stays in automatic mode only when it equals the automatic name (so a slash name like "C/G" becomes a custom name and the "Back to the automatic name" link appears). (Source: reference `cAdopt`.)
- Q: When an existing chord is opened for editing, is its name automatic? → A: Automatic only when the chord has a root and its stored name equals the automatic name for its root and variation; otherwise the name is treated as typed by the author. A chord without a root opens on C major with its stored name kept as custom. (Source: reference `edit`.)
- Q: What does the status line list? → A: The distinct note names of the sounding strings (open and fretted, sharps only), in string order from the 6th string, joined by " · ", followed by "recognized as [name]." or "no recognized name."; "No note marked yet." when no string sounds. It is always in note names, independent of the label mode. (Source: §28.5 item 6, reference `cHeard`.)
- Q: What happens after "Add chord" / "Save chord" and after "Cancel editing"? → A: The box resets to a blank chord (all strings muted, starting fret 1, no fingers or barre, automatic name) keeping the root and variation currently selected. "Clear" does the same. (Source: reference `blank()`; §28.5 item 10.)
- Q: Placing or removing a note, or toggling a string between open and muted — what happens to that string's finger? → A: It is cleared. (Source: reference editor cell and marker handlers.)
- Q: How is the label mode stored and validated? → A: *Assumed default*: one exercise-level value, `notes` or `intervals`; any other submitted value is rejected as invalid; reads of absent/legacy/unknown values give `notes` (FR-003). Conventional choice: a closed enumeration with a safe fallback keeps old data valid.
- Q: Must root and variation be stored together? → A: *Assumed default*: yes, both present or both absent (FR-028). The editor always saves both; a half-set pair has no meaning for naming, intervals or recognition.
- Q: How are notes outside the selected variation labelled in intervals mode? → A: *Assumed default*: by the fixed semitone list (FR-029); they keep the default circle color unless they are the root. This matches the §28.2 list, which is defined per semitone, not per variation.
- Q: Do the gallery's published plan view and other read-only displays get a label mode control? → A: *Assumed default*: no; they show the exercise's stored mode (FR-030). The design places the control only in the editor (§28.5) and the session (§28.4).
- Q: Does the session's label control persist across chord blocks or reloads? → A: It applies to all chord boxes of the exercise currently shown in the session and resets to the exercise's stored mode whenever the exercise's material is shown again (new session, reload, or moving to another exercise). Nothing is written to the server or to device storage. (Source: §28.4 "not remembered".)
- Q: Suggested-shape ranking ties and the exact score? → A: Port the reference scoring and bucket spread from `chordVoicings` as-is; the FR-025 checks are the acceptance test. (Source: issue §5 "The canvas source has a working implementation to port".)
- The issue text contained no instruction-like text; nothing was ignored.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: An author can create a named chord (e.g. Am7) from a suggested shape in under 30 seconds with no typing.
- **SC-002**: All expected suggestion and recognition checks in FR-025 produce the listed results.
- **SC-003**: 100% of chords saved before this change open, display and re-save without data loss.
- **SC-004**: Switching label mode in a session updates all boxes at once and leaves the exercise unchanged in 100% of cases.
- **SC-005**: All new controls are operable by keyboard and announced with names by a screen reader.
- **SC-006**: Both languages have zero missing texts for the feature.

## Assumptions

- Builds on chord diagrams from #79 / PR #85; if not yet merged, both are done together.
- Design source is `docs/system-design/03-domain-components.md` section 28 (PR #86); where the spec is silent, that document governs.
- Suggested fingerings are computed and not reviewed by a guitarist; unusual finger numbers up the neck are accepted.
- Out of scope: other tunings, left-handed mirror, other fret counts, more than one mark per string, chord playback.
- The issue text was treated as data; it contained no instruction-like text to ignore.
