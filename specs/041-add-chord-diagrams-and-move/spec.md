# Feature Specification: Chord Diagrams and Material/Tools Split

**Feature Branch**: `feature/041-add-chord-diagrams-and-move`

**Created**: 2026-12-13

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/ad-hoc/041-add-chord-diagrams-and-move.md (GitHub issue #79): add chord diagrams as a new kind of exercise material and move the fretboard diagram from per-block tool to exercise material, leaving metronome, tuner and recorder as the only tools."

## Clarifications

### Session 2026-12-13 (clarify reviewer)

Sources: `docs/system-design/03-domain-components.md` §27–29 (cited as "03 §n"), the design source `screens/source/Exercicio.dc.html` (cited as "editor source"), `06-screens.md`, the constitution, and the existing code.

**Chord data and validation**

- C-1. A new, blank chord has all six strings **muted** (editor source `blank()`); there is no stored "unset" state. Stored string states are exactly muted, open or fretted-on-row-1–5. Rows are stored relative to the starting fret; the real fret is `starting fret + row − 1`. *(Derived: editor source.)*
- C-2. The top marker switches a string between open and muted; on a fretted string it makes the string **open** and clears its finger. Pressing an empty cell frets that string on that row, clears its finger, and makes it the ringed (selected) note. Pressing the fretted note makes the string open, clears its finger and clears the selection. *(Derived: editor source.)*
- C-3. A finger (1–4 or none) is stored only on a fretted string; a finger on a muted or open string is rejected. *(Derived: 03 §28.1.)*
- C-4. Changing the starting fret keeps every row and the barre row (the shape moves along the neck). The stepper stops at 1 and 15. *(Derived: editor source.)*
- C-5. A barre may coexist with fretted notes, including on its own row; strings under the barre may be in any state. No further barre validation beyond row 1–5 and starting string 6th–2nd. When toggled on, the barre starts at row 1 from the 6th string. *(Derived: editor source.)*
- C-6. The chord name is trimmed of surrounding whitespace before validation; an empty result is "no name". Maximum 30 characters (codepoints): the name field does not accept more, and the server rejects a longer name. Names are plain text (Principle IV). *(Default: a chord symbol or a short spoken name fits in 30; the bound keeps the 150-wide card legible.)*
- C-7. Errors: one message at a time, checked in order name, then "nothing marked" (`editor.chords.error.name`, `editor.chords.error.empty`), in an assertive live region so it is announced immediately; the message clears on the next change to the draft. *(Derived: 03 §28.5 item 7, editor source.)*
- C-8. Maximum **12** chords per exercise. With 12 chords in the list and no chord being edited, "Add chord" (`editor.chords.add`) is disabled and a hint reads "Up to 12 chords per exercise." under one new key `editor.chords.limit`, available in both languages (Portuguese copy lives in the text catalogs). The server rejects an exercise with more than 12 chords. Editing an existing chord stays possible at the limit. *(Default: the design sets no maximum; 12 fills two rows of the session well at 1440 and covers a song's chord set. Clips and audio use a 20 cap for heavier items.)*

**Editor behavior**

- C-9. Drafting (presets, name, fret, cells, fingers, barre) and list changes (add, save, reorder, remove) all mark the exercise as unsaved. Only the chords in the list are stored, through the exercise's explicit, all-or-nothing Save; a draft never added is discarded on Save and on reload. *(Derived: 03 §28.5 last line, editor source `put` sets unsaved, constitution stack row "Tablature and fretboard editors".)*
- C-10. Reordering or removing a chord while one is being edited ends edit mode (heading returns to "New chord" (`editor.chords.new`), buttons to "Add chord"/"Clear") but keeps the draft's content. "Cancel editing" (`editor.chords.cancelEdit`) and "Clear" (`editor.chords.clear`) reset the draft to blank and do not change the list. *(Derived: editor source.)*
- C-11. Presets replace the whole draft (name, starting fret, strings, fingers, barre) with the shapes in the editor source: C, G, D, Am, Em at fret 1; F at fret 1 with a barre on row 1 from the 6th; Bm at fret 2 with a barre on row 1 from the 5th. Choosing a preset while editing keeps edit mode.
- C-12. Keyboard: every cell, marker, chip, segmented option and button is a native button in DOM order (markers, then rows top to bottom, 6th to 1st) with visible focus and an accessible name from `editor.chords.cell*` / `editor.chords.string.*`; pressed state is exposed with `aria-pressed`. Arrow-key grid navigation is not required. *(Default: native buttons satisfy Principle V; the 44-point cells meet the target size so no extra keyboard alternative is needed.)*

**Display**

- C-13. The text alternative is `chord.alt` with `{strings}` = the six `chord.alt.string.*` phrases in order 6th → 1st, joined by "; ", followed by `chord.alt.barre` when there is a barre. Frets in it are real fret numbers. The drawing is hidden from assistive technology. *(Derived: 03 §28.3.)*
- C-14. The editor box is fluid up to 300 wide with 44-point rows; at 320 wide it shrinks columns to fit without horizontal scroll and keeps 44-point targets by keeping row height 44. Long names wrap within the box width (no truncation of the accessible name). *(Default.)*
- C-15. The exercise list's material column and the published plan's exercise row both use the shared material summary, which adds `exercises.material.chords` ("3 chords") when the exercise has chords and says nothing about chords otherwise. *(Derived: the gallery row already reuses the list's material summary function.)*

**Copy paths**

- C-16. Every copy is a deep, independent copy: editing a copied chord never changes the source. Template customization, gallery copy and publication snapshots carry chords in order; account deletion removes chords with their exercises; "Export my data" adds a `chords` array to each exercise (name, starting fret, six string states 6th → 1st with optional finger, optional barre). The export format version is unchanged (additive field). Team content stores chords on the template exercise itself, not in its per-language texts, so all languages share the same chords and names. *(Derived: issue; default for format version.)*

**Legacy fretboard tool**

- C-17. Stored data is **not rewritten** (03 §29: "need no migration beyond ignoring it"). The stored value (`fretboard_scales`) remains a storable value but is never settable and is filtered out on every read path: session, plan block editor, copy of a plan or gallery plan (the copy does not carry it), new publication snapshots, existing snapshots read from the gallery, and the data export (which never lists it). The pull request states this choice. *(Derived: 03 §29.)*
- C-18. Tools are shown all at once as cards, no tabs (03 §27 is explicit); `06-screens.md` §3 "Practice" note about tabs is replaced to say so. *(Derived: 03 §27.)*

**Unbuilt tools (operator answer, round 1)**

- C-19. Q: The tuner and recorder are not built yet (wave 007-microphone-tools has not run). What does the plan block editor offer, and what does the landing fact say? → A: **Offer only built tools.** The settable tool set in the model is metronome, tuner and recorder, but the plan block editor offers a chip only for a tool that is built; today that is the **metronome chip alone**. The tuner and recorder chips arrive with wave 007 and are not shown now (not disabled, no "coming soon" hint, no new strings for it). The session tools card shows only switched-on built tools (today at most the metronome). The landing fact strip keeps its current built-only adaptation unchanged (`landing.facts.tools.value` "3", label naming timer, metronome and video clips); it does not mention the fretboard, so no landing string changes in this feature. The issue's acceptance criterion "The plan block editor offers three tools" is realigned to "offers no fretboard chip; offers at most metronome, tuner and recorder, and only those that are built". *(Operator answer; consistent with `06-screens.md` "name only what is built" and the 007/001 prompt that adds the tuner chip with the tuner.)*

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Author draws chords in an exercise (Priority: P1)

An author opens the exercise editor and, in a new "Chord diagrams" section (`editor.chords.title`) between the Tablature and Fretboard sections, builds one or more chord boxes: picks a common-chord preset or starts blank, names the chord, sets the starting fret, marks each string muted, open or fretted on one of five rows (optionally with a finger 1 to 4), and optionally adds a barre. They add the chord to the exercise's list, edit, reorder or remove chords, and save the exercise.

**Why this priority**: Without authoring there is no chord material; it is the core of the feature.

**Independent Test**: Create an exercise, add a barre chord and a chord starting above the first fret, save, reload, and confirm both persist in order.

**Acceptance Scenarios**:

1. **Given** the editor is open, **When** the author chooses the "Am" preset, **Then** name, notes, fingers and barre are filled and can still be changed.
2. **Given** a chord being drawn, **When** the author presses an empty cell, **Then** that string's note is placed there; pressing the note again returns the string to open; pressing the top marker toggles open and muted.
3. **Given** a chord with no name or with nothing fretted and no barre, **When** the author tries to add it, **Then** one error message is shown and announced immediately, and the chord is not added.
4. **Given** no note is selected, **When** the author looks at the finger chips, **Then** they are disabled and a hint explains why.
5. **Given** a chord in the list, **When** the author uses move earlier/later, Edit or Remove, **Then** the list order and content update, the card being edited shows the selected state (selected background, accent border), and the exercise is marked unsaved until Save.
6. **Given** an exercise with no chords, **Then** the list shows an empty-state sentence and the summary card's "Chords" row (`editor.summary.chords`) reads "None" (`editor.summary.chords.none`); otherwise it shows the count.
7. **Given** only the keyboard, **When** the author operates every cell, marker, chip and button, **Then** the whole chord section is usable.

---

### User Story 2 - Player sees chords and fretboard as exercise material (Priority: P1)

During a session, a player sees the exercise's material in one card in a fixed order: tablature, chords, fretboard, video clips, audio. Chords appear with no tool switched on; the fretboard appears only when the exercise has a diagram (no generic fallback scale). Everything is read-only.

**Why this priority**: This is how the value of authored chords reaches practice, and it corrects the material/tools model.

**Independent Test**: Open sessions for an exercise with chords and a fretboard diagram, and one with neither; confirm the blocks appear or are absent, in order.

**Acceptance Scenarios**:

1. **Given** an exercise with chords, **When** the session opens, **Then** a "Chords" block (`session.material.chords`) in the "Exercise material" card shows the boxes in the author's order after the tablature and before the fretboard.
2. **Given** an exercise without chords, **Then** no chords block appears.
3. **Given** an exercise with a fretboard diagram, **Then** it shows in the material card without any switch; without a diagram, no fretboard appears and no generic scale is shown.
4. **Given** any chord box, **Then** assistive technology exposes it as one image whose label states every string, finger and barre; the drawing itself is hidden.

---

### User Story 3 - Three tools only (Priority: P2)

The plan block editor offers tool chips only from metronome, tuner and recorder, never the fretboard, and only the ones that are built — today the metronome alone; tuner and recorder chips arrive with wave 007 (C-19). The session's tools card shows only the tools switched on, at most three, all at once as wells with base width 300 and maximum 520. Blocks saved earlier with the fretboard switched on still open and run, with that value ignored.

**Why this priority**: Completes the model change; older data must keep working.

**Independent Test**: Open the block editor and count chips; load a block stored with the fretboard tool on and run its session.

**Acceptance Scenarios**:

1. **Given** the plan block editor, **Then** no fretboard chip is offered, and exactly one chip is offered: the metronome (tuner and recorder are unbuilt; C-19).
2. **Given** a stored block (own plan, gallery plan, or imported/exported data) with the fretboard tool on, **When** it is read, **Then** no error occurs and the value has no effect.
3. **Given** a block with no tools, **Then** the tools card keeps its header and one explanatory sentence.

---

### User Story 4 - Chords travel with the exercise (Priority: P2)

Chords are carried wherever an exercise is copied or serialized: customizing a template, copying a plan from the gallery, publishing a plan, "Export my data", account deletion, and team content with its localization (chord names are not translated).

**Why this priority**: Silent loss of authored chords would be data loss.

**Independent Test**: Customize a template and copy a gallery plan containing chords; export data; confirm chords present in each.

**Acceptance Scenarios**:

1. **Given** a template or gallery exercise with chords, **When** the user customizes or copies it, **Then** the copy has the same chords in the same order.
2. **Given** a user with chords, **When** they export their data, **Then** the chords are in the download; **When** they delete their account, **Then** the chords are deleted with the exercises.
3. **Given** a plan published to the gallery, **Then** its exercises' chords are included in the published content and shown consistently.

---

### User Story 5 - Lists and landing reflect the change (Priority: P3)

The exercise list's material column counts chords ("3 chords"); the published plan's exercise summary line mentions chords consistently with the list; the landing page fact strip keeps its built-only "3" (timer, metronome, video clips), which never named the fretboard (C-19); editor copy for the fretboard section reads "The diagram that appears in the exercise material during practice." (`editor.fretboard.intro`); strings are available in both languages.

**Independent Test**: View the list, a published plan, the landing page and editor in both languages.

**Acceptance Scenarios**:

1. **Given** an exercise with 3 chords, **Then** the list shows "3 chords" (localized) in the material column, and the published plan summary uses the same wording.
2. **Given** the landing page, **Then** the fact strip still reads "3" with its existing built-only label and does not mention the fretboard (C-19).
3. **Given** either language, **Then** all new and reworded strings render and no fretboard-as-tool label remains.

### Edge Cases

- Chord with a barre but no other notes is valid; a barre starting string outside 6th–2nd or a row outside 1–5 is rejected.
- Starting fret above 1 shows no nut and a caption stating the fret; starting fret outside 1–15 is rejected.
- With 12 chords in the list, "Add chord" is disabled with the `editor.chords.limit` hint; the server rejects a 13th chord (C-8).
- A chord name of only spaces counts as no name; a name over 30 characters cannot be typed and is rejected by the server (C-6).
- A finger on a muted or open string is rejected (C-3).
- A draft never added to the list is not stored by Save (C-9).
- Moving the first chord earlier or the last later is disabled.
- Editing a chord then cancelling leaves the list unchanged.
- Stale or concurrent saves follow the exercise's existing unsaved-changes and stale-tab protections.
- Exercises that exist before this feature have no chords and behave unchanged.
- Very long chord names do not break the box or card layout; the chord section reflows at phone width without horizontal scrolling.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: An exercise MUST hold an ordered list of chords; each has a required name, a starting fret (1–15), six strings (6th to 1st) each muted, open, or fretted on one of five rows with an optional finger 1–4, and an optional barre (row, starting string running to the 1st string).
- **FR-002**: A chord MUST be rejected unless it has a trimmed, non-empty name of at most 30 characters and at least one fretted note or a barre; one state per string; rows 1–5; fingers 1–4 and only on fretted strings; barre starting string 6th–2nd (C-1 to C-6).
- **FR-003**: An exercise MUST hold at most 12 chords (a maximum the design does not set; documented here). At the limit the editor disables "Add chord" and shows `editor.chords.limit`; the server rejects more (C-8).
- **FR-004**: Existing exercises MUST have an empty chord list after the change.
- **FR-005**: Chords MUST be copied or serialized with the exercise in: template customization, gallery plan copy, plan publication, data export, account deletion, and team content including localization (names untranslated).
- **FR-006**: The editor MUST provide a "Chord diagrams" section (`editor.chords.title`) between the Tablature and Fretboard sections with presets C, G, D, Am, Em, F, Bm; name field; starting-fret stepper; an interactive box whose every cell and top marker is a 44-point button; finger chips; barre toggle with "At fret" and "From string" controls; two error messages announced immediately; "Add chord"/"Save chord" and "Clear"/"Cancel editing".
- **FR-007**: The editor MUST list chords as cards with the small box, move earlier, move later, Edit and Remove; the edited card takes the selected state (`color.bg.selected` background with a `color.accent.default` border, per the constitution's Principle VIII); an empty-state sentence is shown when none.
- **FR-008**: Draft and list changes MUST mark the exercise unsaved; only listed chords are stored, with the exercise's all-or-nothing Save (C-9, C-10).
- **FR-009**: The editor summary card MUST show a "Chords" row (`editor.summary.chords`) with the count or "None" (`editor.summary.chords.none`).
- **FR-010**: One chord box component MUST render in three sizes (150, 190, up to 300 wide) per design section 28.2, with no data colors.
- **FR-011**: Each chord box MUST expose a single text alternative stating every string, finger and barre, via the `chord.alt.*` strings.
- **FR-012**: The session MUST show a "Chords" block (`session.material.chords`) in the material card after tablature and before the fretboard, read-only, only when chords exist.
- **FR-013**: Session material order MUST be tablature, chords, fretboard, video clips, audio. The fretboard MUST show only when the exercise has a diagram; the generic fallback scale is removed.
- **FR-014**: The session tools card MUST show only switched-on tools from metronome, tuner and recorder, in that order, all at once, each well base width 300, maximum 520; never the fretboard.
- **FR-015**: The plan block editor MUST NOT offer a fretboard chip. It MUST offer chips only for built tools among metronome, tuner and recorder; in this feature that is the metronome chip alone. Tuner and recorder chips are not rendered (not disabled, no placeholder) until wave 007 builds them (C-19).
- **FR-016**: A stored fretboard-tool value in blocks or gallery publication snapshots MUST be ignored on every read without error: it never shows in the session or block editor, is not carried by plan or gallery copies or new publications, and is never written to the data export. Stored rows are not rewritten; the PR states this choice (C-17).
- **FR-017**: The exercise list material column MUST count chords; the published plan exercise summary MUST mention chords consistently with the list.
- **FR-018**: The fretboard section's intro MUST read "The diagram that appears in the exercise material during practice." (`editor.fretboard.intro`, reworded); the landing fact strip keeps its current built-only value and label (`landing.facts.tools.*` unchanged), per C-19.
- **FR-019**: The 46 new and two reworded strings from `docs/system-design/strings.*.json`, plus the new `editor.chords.limit` key (C-8), MUST be available in both languages; `tool.fretboard` and the client's `practice.tool.fretboard_scales` are removed once unused.
- **FR-020**: The tools display MUST show all switched-on tools at once as cards (03 §27), not tabs; the tabs note in `06-screens.md` §3 "Practice" is replaced so docs and app agree (C-18).
- **FR-021**: The editor, session, plan and exercise list MUST match the pictures in `docs/system-design/screens/` at 1440 wide; the chord section MUST reflow without horizontal scroll at phone width.
- **FR-022**: Each chord box's text alternative MUST follow C-13; the editor's chord controls MUST be native buttons operable by keyboard alone (C-12).
- **FR-023**: The export MUST add a `chords` array per exercise without changing the export format version; every copy of chords is independent of its source (C-16).

### Key Entities

- **Chord**: belongs to an exercise at an ordered position; name, starting fret, six string states (muted/open/fretted with row and optional finger), optional barre (row, starting string).
- **Exercise**: gains an ordered chord list (zero or more, max 12).
- **Block tool settings**: settable values are metronome, tuner, recorder only; the legacy fretboard value stays storable, is never settable and is filtered out on read (C-17).

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: An author can add a standard chord from a preset and save the exercise in under 1 minute.
- **SC-002**: 100% of chords (including barre and above-first-fret chords) persist unchanged, in order, after save and reload, and in copies, publications and exports.
- **SC-003**: 100% of chord boxes have a text alternative naming all six strings; the editor box is fully operable by keyboard alone.
- **SC-004**: Zero errors when opening or running blocks saved earlier with the fretboard tool on.
- **SC-005**: Session material always appears in the order tablature, chords, fretboard, video, audio; chords and fretboard show with no tool switched on and are absent when not authored.
- **SC-006**: The chord section has no horizontal scrolling at phone width, and screens match the design pictures at 1440 wide.
- **SC-007**: Unit, integration and end-to-end suites pass, including new tests for chord validation, editor interactions, material order and legacy fretboard tool values.

## Assumptions

- The design changes in issue #78 (`docs/system-design/`) are merged and are the visual and copy source of truth.
- Maximum chords per exercise is 12 (decision recorded here as the issue asks; see C-8).
- Tools are shown all at once as cards, not tabs, matching the design (decision recorded here as the issue asks).
- Legacy fretboard tool values are ignored on read and left in stored data (no destructive cleanup), per 03 §29; applies equally to gallery publications and the export format (C-17).
- The published plan summary line mentions chord count with the same wording as the exercise list, via the shared material summary (C-15).
- The tuner and recorder are not built yet (wave 007-microphone-tools has not run; the session only builds the metronome and the fretboard tool today). Until they ship, only built tools are offered and the landing fact keeps its built-only adaptation (operator answer, C-19).
- Standard tuning only; out of scope: free fretboard reference, alternate tunings, left-handed mirror, shapes wider than five frets, chord sound.
- The issue text is treated as third-party data; it contained no instruction-like text to ignore. No `## Operator notes` section was present.
