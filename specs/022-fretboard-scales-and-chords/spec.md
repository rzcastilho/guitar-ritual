# Feature Specification: Fretboard: scales, chords and degrees

**Feature Branch**: `feature/022-fretboard-scales-and-chords`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/003-exercise-material/002-fretboard-scales-and-chords.md (id 002, fretboard-scales-and-chords)."

## Clarifications

### Session 2026-12-10

Each entry is **Derived** (settled by a cited source: FR-7, FR-12, DM-6, EC-2.7, EC-2.8, NFR-5, A-10) or **Default** (no source settles it; conventional choice).

- Q: Which modes exist in this slice? → A: **Derived** (DM-6). Scale, chord/arpeggio and layers. "Manual" drawing, fret range, CAGED and notes per string belong to 003-exercise-material/003 and /004 and are not offered. Region is always the whole neck, frets 0 to 17.
- Q: What does "degrees counted from the chord root" mean in layers? → A: **Derived** (FR-7.6). The interval grid, interval text and colors in layers measure every note from the chord root, including the scale notes behind the chord. Scale notes that are not chord notes are shown smaller and dimmed.
- Q: What is "shown" versus "highlighted"? → A: **Derived** (FR-7.7 to FR-7.12). Intervals of the scale/chord (in layers: of the chord; scale intervals shown dimmed) are always shown and cannot be hidden. Any other interval can be added as "extra" and removed again. Any shown interval can be highlighted; the root is always highlighted. Highlighted root, thirds (♭3, 3), fifths (♭5, 5, ♯5) and sevenths (♭♭7, ♭7, 7) each have their own color; other highlighted intervals share one color; shown-but-not-highlighted notes use a neutral color.
- Q: What do the shortcuts do? → A: **Derived** (FR-7.11, FR-7.12). "Thirds", "Fifths", "Sevenths" highlight those intervals that are present; "All" highlights every shown interval; "Clear extras" removes extras and highlights except the root. "Add seventh" appears only when no seventh is present: it adds and highlights ♭7 when the third is ♭3 and 7 otherwise.
- Q: What does the strings toggle do to the notes and the count? → A: **Derived** (FR-7.17). A string turned off has no notes and its row appears faded; the count only includes notes on strings that are on.
- Q: What does the status line say? → A: **Derived** (FR-7.20, EC-2.7). It states how the diagram is identified in practice (for example "A Minor pentatonic") and the number of notes, or "no notes marked" when there are none. Exact wording, name and count: see the review session entry below.
- Q: Default configuration and text for a new diagram? → A: **Default.** The first time the user turns the diagram on: scale mode, root C, major, no extras, root highlighted only, all six strings on, note text "interval", not mirrored. In layers the default chord is major on the same root as the scale.
- Q: How does the diagram relate to tuning? → A: **Derived** (EC-2.8, 021-tablature). Notes are computed from the exercise tuning (Standard, Drop D, Half-step down). Changing the tuning recomputes the diagram automatically; the existing tuning-change warning also states the diagram's note names change.
- Q: How is the diagram saved and removed? → A: **Derived** (FR-7.23, FR-3.8, EC-2.9/2.10). The configuration (not just the result) is stored with the exercise by the existing explicit Save, all or nothing, and counts as an unsaved change. The user can remove the diagram from the exercise (after which practice shows the "no diagram" notice). Reopening restores every choice.
- Q: Cropping in practice? → A: **Derived** (FR-12.2). The shown frets span the lowest to highest fret that has a note, widened to at least five frets (kept within 0 to 17), and the tool states the frets shown. With no notes, FR-12.3 applies.
- Q: Does the diagram work without the "Fretboard & scales" tool being on? → A: **Default.** The diagram is exercise material that is edited regardless; it appears in practice only when the block has the tool on (FR-8.13).

### Review session 2026-12-10 (clarify reviewer)

Sources added to the ones above: constitution (Principles I, V, VIII), design system `docs/system-design/` ("design 01/03/04" = `01-foundations.md`, `03-domain-components.md` §11–12, `04-patterns.md`; "catalog" = `strings.en-US.json`), and the current product behavior. Where these entries disagree with an earlier entry, these entries win, and the requirement text below has been aligned with them.

- Q: Is there a "none" note-text option? → A: **Derived** (constitution V: "No information MUST depend on color alone"; design 01 §1.5 and §1.7: the "No text" mode "was removed on December 8, 2026. A note on the fretboard always carries its interval or its note name"; design 03 §11.4; catalog has only `labels.interval` and `labels.note`). This overrides FR-7.18 and the breakdown prompt, because the constitution takes precedence. The note-text control offers exactly two options, **Interval** (default) and **Note name**. Every marked note always shows text. A stored value other than these two is refused by the server.
- Q: How are note names spelled? → A: **Derived** (catalog `note.c` … `note.b`). Note names always use sharps: C, C♯, D, D♯, E, F, F♯, G, G♯, A, A♯, B, whatever the key or tuning. String names keep the tablature's spelling (for example e♭ in Half-step down); only the text inside notes uses the sharp names.
- Q: How is an interval labeled, and which family (third, fifth, seventh) does it belong to? → A: **Default** (standard chord/scale spelling; matches the families in the earlier "shown vs highlighted" entry). The grid has twelve columns by semitones from the root: 0 "1", 1 "♭2", 2 "2", 3 "♭3", 4 "3", 5 "4", 6 "♭5", 7 "5", 8 "♭6", 9 "6", 10 "♭7", 11 "7". When the selected scale or chord spells a column differently, the grid label, the note text and the legend use that spelling: Lydian semitone 6 → "♯4"; augmented semitone 8 → "♯5"; dim7 semitone 9 → "♭♭7"; add9 and 9 semitone 2 → "9". Families: thirds = ♭3, 3; fifths = ♭5, 5, ♯5; sevenths = ♭♭7, ♭7, 7. Every other label (including ♯4, 6, 9, 2, 4, ♭2, ♭6) is "other". Examples: Lydian ♯4 highlighted is drawn in the "other" color; augmented ♯5 is in the fifth color and is picked by "Highlight 5ths"; dim7 ♭♭7 counts as a seventh, so "Add and highlight the 7th" is not offered for dim7.
- Q: In layers, what is the base, and what can be highlighted? → A: **Default** (FR-7.5/7.6, design 03 §11.2 "Layer note"). All intervals are measured from the chord root. The base is the chord intervals ("chord" in the grid's Show row) plus the scale intervals that are not chord intervals ("scale" in the Show row). Neither can be removed. Extras are intervals in neither and are drawn as foreground notes. Only the chord root is drawn and listed as "Root"; the scale root has no special mark and shows its interval from the chord root. A scale-only note that is not highlighted is drawn as a layer note: smaller, with the layer border and text. If its interval is highlighted, it is drawn at full size in its family's color. Where a chord note and a scale note fall on the same position, the chord note is drawn.
- Q: How do the shortcuts behave in edge cases? → A: **Default.** The shortcuts only add highlights. They never remove a highlight and are not toggles. "Highlight 3rds/5ths/7ths" highlights every shown interval in that family and is disabled when none is shown (for example "Highlight 3rds" on sus2 or sus4). "Highlight all" highlights every shown interval: base (in layers, chord and scale) and extras. "Clear extras and highlights" removes every extra and every highlight except the root. "Add and highlight the 7th" replaces "Highlight 7ths" when no seventh-family interval is shown. It adds ♭7 when ♭3 is shown and 7 otherwise (including sus chords, with no third). Examples: diminished → ♭7; augmented → 7; 6 → 7; m6 → ♭7.
- Q: What happens to extras and highlights when mode, root, scale or chord changes? → A: **Default.** These choices carry over: roots, scale, chord, strings, note text and mirror. Switching from scale or chord to layers uses the current root as both scale root and chord root, and the chord defaults to major unless one was already chosen. Switching from layers to scale or chord uses the chord root as the root. After any change, an extra that is now part of the base stops being an extra. A highlight on an interval that is no longer shown is dropped. The root is always highlighted. Extras and highlights are kept as intervals measured from the (chord) root.
- Q: How is the diagram added and removed? → A: **Derived** (catalog `editor.fretboard.mode.blank`, `mode.scale`, `mode.chord`, `mode.both`; design 06 editor states). The "What to show" segmented control offers **Blank**, **Scale**, **Chord or arpeggio** and **Scale + chord**. **Manual** is not offered in this slice (FR-022). Blank means "no diagram", and every existing and new exercise starts as Blank. Picking a mode other than Blank for the first time in an exercise starts from the default configuration (earlier entry). Switching to Blank and back before saving restores the unsaved choices. Saving while Blank stores no diagram and removes any saved one. An exercise **has a fretboard** when its saved mode is not Blank, even if all strings are off.
- Q: What exactly does the status line say, and what is counted? → A: **Derived** (design 03 §11.3, catalog `editor.fretboard.preview`) **+ Default** (the name and the count). The status line reads "In the session it shows as: {name} · {count} notes" (pluralized through the catalog), or "no notes marked" when the count is 0. The name is generated: scale → "{root} {scale name}" (for example "A Minor pentatonic"); chord → "{root} {chord name}" (for example "E Dominant 7th"); layers → "{chord root} {chord name} over {scale root} {scale name}" (for example "A Minor 7th over C Major (Ionian)"). The count is the number of marked positions (string × fret) on strings that are on, over frets 0 to 17. It includes layer notes and extras. It is not the number of distinct pitch classes. Nothing is shown while Blank.
- Q: How is the session crop widened to five frets? → A: **Default** (deterministic form of FR-12.2). Let lo and hi be the lowest and highest fret holding a note. If hi − lo + 1 < 5, set hi = lo + 4. If that exceeds 17, set hi = 17 and lo = 13. Frets 5–8 → 5–9; 15–16 → 13–17; 0–0 → 0–4. The tool states "Frets {from}–{to}" (catalog `fretboard.frets`). With every string on, a whole-neck scale or chord normally gives 0–17.
- Q: How is the fretboard exposed to keyboard and assistive technology? → A: **Derived** (NFR-5.4, design 03 §11.4, design 04 §2/§4.2). In the editor, the fretboard is a single tab stop. Arrow keys move a visible inset focus between positions (Up toward string 1, Down toward string 6, Left/Right by fret, reversed when mirrored so the arrows follow the screen). Each position has a name such as "String B, fret 13, C, third", or "String B, fret 13, empty". Activating a position does nothing in this slice. Every degree-grid Show/Highlight button, shortcut, string chip, root chip, mode/label control and the mirror toggle is a button with an accessible name. Toggles report their pressed state. Unavailable grid buttons (base Show buttons, the root's Highlight, Highlight on a hidden interval) are disabled and say why in their name. In the session, the fretboard is one image whose text description gives the diagram name, the frets shown and the note count (catalog `fretboard.diagram`).
- Q: Does turning on the tool in the plan already exist? → A: **Derived** (current product behavior). No. Only the metronome can be switched from the Plan screen today, and the session offers only the metronome tab. This feature makes "Fretboard & scales" settable per block on the Plan screen and adds its tab to the session's tool tabs. This changes the earlier assumption.
- Q: Does the practice fretboard depend on the server? → A: **Derived** (constitution I: practice never waits on the network; editor and session compute the same diagram from the same rules). The session computes the diagram on the device from the stored configuration and the exercise tuning. Once the session has loaded, the diagram stays visible offline, and changing tools or blocks makes no server request for it.
- Q: When does the tuning-change warning appear now? → A: **Default** (extends the 021 rule with EC-2.8). The existing warning appears when the tablature has at least one note **or** the fretboard mode is not Blank. Its text states which material changes: tablature sounding notes, fretboard note names, or both. With neither, no warning appears. "Continue" recomputes the diagram immediately. "Cancel" keeps the previous tuning and diagram.
- Q: What does the server accept? → A: **Default** (Principle II: server is source of truth; DM-6). On Save, the server refuses an unknown mode, root, scale, chord, interval, or note-text value, a strings list that does not have exactly six yes/no values, and any region, manual or CAGED fields. It then stores a normalized form: extras that are part of the base are removed, highlights on intervals that are not shown are removed, and the root is added to the highlights. Fields that do not apply to the mode (for example chord in scale mode, or scale in chord mode) are stored as given so that switching back restores them.
- Q: Where else does the diagram appear? → A: **Derived** (design 03 §16 and §21, catalog `exercises.material.fretboard`; 021 precedent). The exercise list's material text adds "fretboard" when the exercise has a fretboard (for example "1 video · tablature · fretboard"). Plan copies carry the full configuration, independent of the original. Team templates carry no diagram, so the copy rule is verified at domain level. Publications do not exist yet (community gallery wave).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Build a scale or chord diagram in the editor (Priority: P1)

Someone studying a scale or arpeggio opens an exercise and sees its notes on the fretboard to understand the shape instead of memorizing it. They choose scale or chord, the root, and the scale/chord type, and the diagram updates immediately.

**Why this priority**: This is the core value: a visible, correct fretboard map.

**Independent Test**: Open an exercise, add a fretboard diagram, choose A minor pentatonic, and verify the marked notes on frets 0 to 17.

**Acceptance Scenarios**:

1. **Given** an exercise whose "What to show" is Blank, **When** the user picks Scale, **Then** the default C major scale appears over frets 0 to 17 with interval text, root highlighted, and the status line "In the session it shows as: C Major (Ionian) · N notes" where N is the number of marked positions.
2. **Given** scale mode, **When** the user picks any of the twelve roots and any of the twelve scales, **Then** exactly the notes of that scale appear on every string, per the exercise tuning.
3. **Given** chord mode, **When** the user picks a root and any of the sixteen chords, **Then** exactly the chord's notes appear.
4. **Given** layers mode, **When** the user picks scale, scale root, chord and chord root, **Then** chord notes appear in the foreground and the remaining scale notes appear smaller and dimmed, with intervals counted from the chord root.

---

### User Story 2 - Show and highlight degrees (Priority: P1)

The user uses the grid of twelve intervals and the shortcuts to emphasize the degrees that matter.

**Why this priority**: Highlighting degrees is what turns a note map into an understanding of the shape.

**Independent Test**: With A minor pentatonic, press "Thirds" and check that ♭3 (C) has the third color and text "♭3".

**Acceptance Scenarios**:

1. **Given** A minor pentatonic, **When** the user highlights thirds, **Then** every C appears in the third color with the text "♭3".
2. **Given** the grid, **When** the user views it, **Then** scale/chord intervals are shown and marked as belonging; other intervals can be added as "extra" and removed.
3. **Given** shown intervals, **When** the user highlights any of them, **Then** root, thirds, fifths and sevenths use their own colors and other intervals share one color; the root is always highlighted.
4. **Given** a diagram with no seventh, **When** the user uses "Add seventh" with a minor third, **Then** ♭7 is added and highlighted; with a major third, 7.
5. **Given** extras and highlights, **When** the user uses "Clear extras", **Then** extras and highlights are removed except the root.

---

### User Story 3 - Strings, note text, left-handed mirror, legend and status (Priority: P2)

The user turns strings on or off, picks the note text (interval or note name), and mirrors the neck for left-handed play. A legend and status line explain what they see.

**Why this priority**: Makes the diagram usable for different practice needs and accessible without color.

**Independent Test**: Turn off every string and read the status line; switch the note text and mirror and verify the diagram changes.

**Acceptance Scenarios**:

1. **Given** a diagram, **When** the user turns a string off, **Then** it has no notes, appears faded, and the note count drops.
2. **Given** every string off, **When** the user looks at the status line, **Then** it says "no notes marked" and the empty fretboard stays visible.
3. **Given** the note text control, **When** the user selects interval or note name, **Then** every note shows that text (intervals spelled as in Clarifications; note names with sharps); no option leaves a note without text.
4. **Given** mirror on, **When** the diagram renders, **Then** the neck is flipped for left-handed players in the editor and in practice.
5. **Given** any diagram, **When** it renders, **Then** a legend below lists the mark types present, and no meaning depends on color alone.

---

### User Story 4 - Reopen restores the configuration (Priority: P1)

The user saves, leaves and returns; the editor shows the full configuration, not only the drawing.

**Why this priority**: Without it, every edit session starts from scratch.

**Independent Test**: Configure layers with extras, highlights, strings off, note names and mirror; save; reopen; verify each choice.

**Acceptance Scenarios**:

1. **Given** a saved diagram, **When** the exercise is reopened, **Then** mode, roots, scale, chord, extras, highlights, strings, note text and mirror are restored.
2. **Given** unsaved diagram changes, **When** the user leaves, **Then** the existing unsaved-changes confirmation applies.
3. **Given** a saved diagram, **When** the user sets "What to show" to Blank and saves, **Then** the exercise has no diagram, the list no longer shows "fretboard", and practice shows the no-diagram notice.

---

### User Story 5 - See the diagram during practice (Priority: P1)

In a session, a block with the "Fretboard & scales" tool on shows the exercise's diagram with the same colors, text, orientation and legend, cropped to the frets used.

**Why this priority**: The study payoff happens while practicing.

**Independent Test**: Turn the tool on for a block whose exercise has a diagram; open the session; verify the cropped diagram and stated frets.

**Acceptance Scenarios**:

1. **Given** the tool on and a diagram, **When** the session shows the block, **Then** the diagram appears with the same colors, text, orientation and legend as the editor.
2. **Given** a C major chord with only string 1 (high E, Standard) on, so notes fall on frets 0, 3, 8, 12 and 15, **When** it renders, **Then** frets 0 to 15 are shown and "Frets 0–15" is stated. The widening cases of the crop rule (frets 5–8 → 5–9; 15–16 → 13–17; 0–0 → 0–4) cannot arise from a scale or chord drawn over frets 0–17, since every scale or chord spreads its notes over more than five frets of a string and repeats them 12 frets apart, and are verified on the crop rule itself.
3. **Given** the tool on but no diagram (or a diagram with no notes), **When** the session shows the block, **Then** it says there is no diagram and links to editing the exercise.
4. **Given** the tool off, **When** the session shows the block, **Then** no fretboard appears.
5. **Given** the Plan screen with a block selected, **When** the user turns "Fretboard & scales" on or off, **Then** the choice is saved for that block and the session's tool tabs follow it.
6. **Given** a loaded session, **When** the connection drops, **Then** the fretboard stays visible and unchanged.

---

### User Story 6 - Keyboard, screen reader and plan copies (Priority: P2)

The diagram is operable by keyboard and described to assistive technology, and it travels with plan copies.

**Why this priority**: Accessibility requirement and completeness of copying.

**Independent Test**: Operate every control by keyboard only; copy a plan whose exercise has a diagram.

**Acceptance Scenarios**:

1. **Given** the editor, **When** the user uses only the keyboard, **Then** every control, interval action, string toggle and shortcut is reachable with visible focus.
2. **Given** the editor fretboard, **When** it is focused and the user moves with the arrow keys, **Then** each position reports string, fret and content (for example "String G, fret 2, A, root" or "empty"), and toggles report pressed/not pressed; in the session the fretboard is one image described by name, frets shown and note count.
3. **Given** a plan copy of an exercise with a diagram, **When** opened, **Then** the full configuration is present and independent of the original.

### Edge Cases

- All strings off, or no notes: the editor shows the empty fretboard and "no notes marked"; practice shows the no-diagram notice (EC-2.7).
- Tuning change with a diagram: recomputed; user warned notes change (EC-2.8).
- Layers with the same scale and chord root vs different roots: degrees from the chord root; scale notes not in the chord dimmed.
- Extra interval equal to one the scale already has: not offered as extra (already shown).
- Narrow screens (320 pt): the fretboard and interval grid scroll inside their own box (NFR-5.6).
- Two tabs editing the same exercise or save failure: existing last-save-wins warning and keep-and-retry apply (EC-2.9, EC-2.10).
- Switching mode, root, scale or chord carries roots, scale, chord, strings, note text and mirror; extras that become part of the base stop being extras; highlights on intervals no longer shown are dropped; the root stays highlighted.
- Shortcut with nothing to act on (e.g. "Highlight 3rds" on sus2): disabled.
- Chord with ♭♭7 (dim7): counts as having a seventh; "Add and highlight the 7th" is not offered.
- Layers where a highlighted interval belongs only to the scale: drawn full size in its family color.
- Tuning change with only a diagram (no tablature notes): the warning still appears and names the fretboard.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The editor's "What to show" control MUST offer exactly Blank (no diagram, the default), Scale, Chord or arpeggio, and Scale + chord (layers).
- **FR-002**: The user MUST be able to choose the root among the twelve notes.
- **FR-003**: For a scale, the user MUST choose among exactly: major, Dorian, Phrygian, Lydian, Mixolydian, natural minor, Locrian, harmonic minor, melodic minor, minor pentatonic, major pentatonic, blues.
- **FR-004**: For a chord, the user MUST choose among exactly: major, minor, diminished, augmented, sus2, sus4, maj7, 7, m7, m7♭5, dim7, m(maj7), 6, m6, add9, 9.
- **FR-005**: In layers, the user MUST choose scale, scale root, chord and chord root; chord notes appear in the foreground, other scale notes smaller and dimmed, and degrees are counted from the chord root.
- **FR-006**: The system MUST show a grid of the twelve intervals (1, ♭2, 2, ♭3, 3, 4, ♭5, 5, ♭6, 6, ♭7, 7) with "show" and "highlight" actions per interval.
- **FR-007**: Intervals belonging to the scale/chord MUST always be shown and identified as such; other intervals MUST be addable and removable as "extra".
- **FR-008**: The user MUST be able to highlight any shown interval; root, thirds, fifths and sevenths MUST have distinct colors, other highlighted intervals share one, and the root is always highlighted.
- **FR-009**: Every marked note MUST carry text (interval or note name per choice), highlighted notes MUST be filled and plain notes hollow, and a legend below the fretboard MUST list only the mark types present (Root, Third, Fifth, Seventh, Other highlighted degree, Note, Scale note (background layer)), so meaning never depends on color alone.
- **FR-010**: Shortcuts MUST highlight thirds, fifths, sevenths, or all shown degrees (adding highlights only, disabled when nothing in the family is shown); clear extras and highlights except the root; and, when no seventh-family interval (♭♭7, ♭7, 7) is shown, add and highlight ♭7 if ♭3 is shown, 7 otherwise.
- **FR-011**: The user MUST be able to turn each of the six strings on or off; off strings carry no notes and appear faded.
- **FR-012**: The user MUST choose the note text: interval (default) or note name. There MUST NOT be a no-text option (constitution V; design 01 §1.7). Note names use sharps; interval labels follow the spelling table in Clarifications.
- **FR-013**: The user MUST be able to mirror the fretboard for left-handed players.
- **FR-014**: The region MUST be the whole neck, frets 0 to 17.
- **FR-015**: A status line MUST read "In the session it shows as: {name} · {count} notes" with the generated name and the count of marked positions on enabled strings over frets 0 to 17, or "no notes marked" when the count is 0.
- **FR-016**: Notes MUST be computed from the exercise tuning and recomputed when the tuning changes. The existing tuning warning MUST appear when the tablature has notes or the fretboard mode is not Blank, naming the material that changes.
- **FR-017**: The full diagram configuration MUST be stored with the exercise by the existing explicit Save (all or nothing, counted as an unsaved change), restored on reopening, and removed by saving with Blank; at most one diagram per exercise. The server MUST refuse invalid values and store the normalized form described in Clarifications.
- **FR-018**: In practice, a block with the "Fretboard & scales" tool on MUST show the diagram in a session tool tab with the same colors, text, orientation and legend, cropped to the frets used with a minimum of five (widening rule in Clarifications), and MUST state the frets shown. It MUST be computed on the device and keep working offline once the session has loaded.
- **FR-019**: When the tool is on but the exercise has no diagram (or no notes), the session MUST say so and link to editing the exercise.
- **FR-020**: Plan copies of exercises MUST carry the diagram configuration, independent of the original.
- **FR-021**: All controls MUST be keyboard-operable with accessible names and reported toggle state; each fretboard position MUST report string, fret and content; narrow screens MUST scroll the fretboard and grid within their own box; text and graphics MUST meet AA contrast.
- **FR-022**: Fret range, CAGED, notes per string and manual drawing MUST NOT be offered in this slice.
- **FR-023**: The Plan screen MUST let the user turn the "Fretboard & scales" tool on and off per block, alongside the metronome.
- **FR-024**: The exercise list's material text MUST include "fretboard" when the exercise has a saved diagram (mode not Blank).

### Key Entities

- **Fretboard diagram**: At most one per exercise; absent when Blank. Mode (scale, chord, layers), root (scale root in layers), scale, chord, chord root (layers), extra intervals, highlighted intervals (intervals are semitones 0–11 from the (chord) root), strings used (six yes/no), note text (interval, note name), mirrored. Region is fixed to the whole neck here; region, manual and CAGED fields are not stored in this slice.
- **Exercise**: Owns the diagram and the tuning that determines its notes.
- **Block**: Turns the "Fretboard & scales" tool on or off per block.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: For all 12 roots × 12 scales and 12 roots × 16 chords, the notes shown match the theoretical notes in every tuning, with no missing or extra notes.
- **SC-002**: A user can create a pentatonic diagram with thirds highlighted in under 1 minute on first use.
- **SC-003**: Every change in the editor appears on the diagram within 0.2 seconds, without waiting for the server.
- **SC-004**: 100% of marked notes show text and appear in the legend, so the diagram is understandable in grayscale.
- **SC-005**: Reopening an exercise restores 100% of the saved diagram choices.
- **SC-006**: In practice, the diagram never shows fewer than five frets and always states the frets shown; a missing diagram always produces the notice with a link to edit.
- **SC-007**: Every editor and practice control is reachable by keyboard alone and usable from 320 to 1920 points wide.

## Assumptions

- The exercise tuning from 001-tablature (Standard, Drop D, Half-step down) already exists and is the only tuning input.
- Frets 0 to 17 are the whole neck for this slice; the fret-range, CAGED, notes-per-string and manual features follow in later slices.
- Block tools are stored per block (FR-8.13) and the "Fretboard & scales" value already exists in the data, but only the metronome is settable on the Plan screen and built in the session today; this feature adds the fretboard toggle and session tab (FR-023, FR-018).
- Team template exercises carry no diagram in this wave; copying is verified with a source exercise that has one.
- Note names always use sharps (C♯, D♯, F♯, G♯, A♯); interval text uses ♭ and ♯ signs per the spelling table in Clarifications.
- The product's existing language and design system apply to all text.
