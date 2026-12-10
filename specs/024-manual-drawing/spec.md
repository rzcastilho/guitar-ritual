# Feature Specification: Manual fretboard drawing

**Feature Branch**: `feature/024-manual-drawing`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/003-exercise-material/004-manual-drawing.md (id 004, manual-drawing)."

## Clarifications

### Session 2026-12-10

Each entry is **Derived** (settled by a cited source: FR-7.21 to FR-7.23, FR-7.20, FR-12.2, FR-12.3, DM-6, EC-2.7, EC-2.8, constitution, specs 022 and 023) or **Default** (no source settles it; conventional choice).

- Q: What does this slice add to 022 and 023? → A: **Derived** (FR-7.1, FR-7.21, FR-7.22, DM-6). A fourth way to build the diagram, **Manual**, next to Scale, Chord or arpeggio and Scale + chord. The user places marks on frets one by one instead of choosing a scale or chord. Strings on/off, note text, mirroring, the legend, the practice tool, the explicit Save and plan copies work as in 022. Regions (023) belong to the automatic modes and are not offered in Manual. Audio playback and image export are out of scope.
- Q: How is Manual chosen? → A: **Derived** (022 "What to show" control). The control gains a fourth option, **Manual**. Switching between modes keeps every choice made in each mode until Save (as 022 does for Blank), so going from Manual back to Scale shows the earlier scale configuration and going back to Manual shows the marks again.
- Q: Which marks exist, and how does a mark behave? → A: **Derived** (FR-7.21). Six mark types: **note**, **root**, **third**, **fifth**, **seventh** and **highlight**. The user picks one type as the current mark and activates a fret position (string and fret, frets 0 to 17); the position then carries that mark. Activating a position that already carries the same mark removes it. **Default**: a position carries at most one mark, so activating it with a different mark replaces the mark. Several positions can carry the same type (for example two roots), and the order of placing does not matter.
- Q: What text does a mark show? → A: **Derived** (constitution V, 022 review: every marked note always carries text; only Interval and Note name exist). The note-text control still offers **Interval** (default) and **Note name**. Note name is the sharp name of the sounding note at that position in the exercise tuning. **Default** for Interval: it is measured from the drawing's **root**, a root note chosen with the same twelve-note control as in the automatic modes (default C, or the root carried over from the previous mode). The interval is a fact of the position's pitch, not of the mark type: a note marked "third" that is not a third of the chosen root shows its real interval, so the user can still mark anything she wants. Spelling follows the 022 grid labels, with the plain label for each of the twelve semitones.
- Q: How are the mark types told apart? → A: **Derived** (constitution V "no information on color alone", 022 colors). Each type keeps the color family of 022 (root, third, fifth, seventh, highlight, neutral note) and, besides the text inside the mark, every type has a distinct shape or ring so it can be told from the others without color. The legend lists each type present with its name, its shape and its color, so it never relies on color alone. A legend entry appears only when at least one mark of that type exists.
- Q: What do the drawing's name and the status line do? → A: **Derived** (FR-7.20, FR-7.22, scenario "the 'Fretboard & scales' tool shows the manual drawing identified by its name"). The user names the drawing in a text field (for example "Lick 1 — Am"). The name is plain text (constitution IV) and is trimmed. **Default**: at most 60 characters, counted as user-perceived characters after trimming (longer text is not accepted in the field and is refused by the server); the server stores the trimmed name. The status line reads "In the session it shows as: {name} · {count} notes" (pluralized as in 022), or "no notes marked" when the count is 0. If the name is empty, the identity is "Manual drawing" in both the status line and the practice tool. Region frets are not stated in Manual.
- Q: What is counted? → A: **Derived** (022 count rule, FR-7.17). The number of marks on strings that are on. A string turned off shows no marks (its row appears faded) but its marks are kept, so turning the string on again brings them back. The count includes every mark type.
- Q: What does "start from the previous automatic configuration" do? → A: **Derived** (FR-7.22, scenario "A minor pentatonic + highlight on fret 7") **+ Default** (the mapping). A control, **Start from current scale/chord**, converts what the previous automatic mode currently marks into manual marks, replacing the drawing's marks (the editor stays in Manual). It is enabled when there is such a source (see the next entry) and disabled, with the reason in its accessible name, when there is none. Every position currently marked (honoring the strings toggle and the region of 023) becomes a mark: the root becomes **root**; a highlighted third, fifth or seventh becomes **third**, **fifth** or **seventh**; any other highlighted interval becomes **highlight**; every position that is only shown (including dimmed layer notes) becomes **note**. The drawing's root, strings on/off, note text and mirroring carry over. The drawing's name is kept if the user already typed one; otherwise it is filled with the 022 generated name (for example "A Minor pentatonic"), which the user can edit. After this, the marks are independent of the scale: changing the scale in the automatic modes does not change them.
- Q: Where is Start shown, and which automatic configuration is "previous"? → A: **Default** (the stored diagram keeps one set of automatic fields but not which automatic mode was last used, so the source must come from the editor, with no new stored field). Start is a control in the Manual toolbar. Its source is the automatic mode (Scale, Chord or arpeggio, or Scale + chord) most recently shown in the editor since the editor was opened, with its current, possibly unsaved, choices. If no automatic mode was shown since the editor was opened (a new exercise that went from Blank straight to Manual, or a saved manual drawing just reopened), Start is disabled and its accessible name and visible hint say "Choose a scale or chord first"; the user can switch to an automatic mode and back to enable it. Start converts exactly the positions that mode's diagram marked at that moment.
- Q: How are "third", "fifth" and "seventh" recognized when converting? → A: **Derived** (022 highlight families in the shared formulas: third = ♭3, 3; fifth = ♭5, 5, ♯5; seventh = ♭♭7, ♭7, 7). A highlighted position takes the mark of the family of the interval label it showed in the automatic diagram (for example the ♭5 of a diminished chord becomes **fifth**, the ♭5 of the blues scale becomes **fifth** too); a highlighted label outside the three families (such as 2, 4, 6, ♭6) becomes **highlight**; interval 1 becomes **root**. The drawing's root becomes the root the source diagram measured its intervals from (in Scale + chord, the same reference root the 022 labels use), so every converted mark shows the same Interval text it showed before.
- Q: Which mark type is current when Manual opens? → A: **Default.** **note** is selected each time the editor enters Manual; the current mark is an editing choice only and is not saved.
- Q: What if the user already placed marks and presses Start from current scale/chord? → A: **Default.** She is asked to confirm replacing the marks (the message says how many marks will be replaced); cancelling changes nothing. Without marks, no confirmation is asked.
- Q: What does Clear do? → A: **Derived** (FR-7.22, scenario). **Clear** removes every mark. The fretboard is empty and the status line says "no notes marked". The name, root, strings on/off, note text and mirroring are kept. **Default**: no confirmation, because nothing is saved until the explicit Save and the unsaved-changes guard applies; the change is announced. Clear is disabled when there are no marks.
- Q: What happens when the exercise tuning changes? → A: **Derived** (EC-2.8, scenario). Marks stay on the same frets; the string names change and the note names and Interval text are recomputed from the new tuning (Interval is measured from the drawing's root, so it can change). The existing tuning warning, which appears when the tablature has notes or the fretboard is not Blank, applies and also states that the fretboard's notes changed when the drawing is manual and has at least one mark. A manual drawing with no marks triggers no fretboard warning. **Default**: "at least one mark" means at least one mark on a string that is on (the status-line count), since marks on strings turned off show no notes; the fretboard counts as active for the warning when its mode is Scale, Chord or arpeggio, Scale + chord, or Manual with a count above 0. The warning text reuses the existing fretboard and tablature-plus-fretboard wordings.
- Q: How is the manual drawing used from the keyboard and assistive technology? → A: **Derived** (022 keyboard model, NFR-5.4, scenario "every fret is keyboard-operable, announcing string, fret and mark"). The fretboard stays a single tab stop with arrow keys moving a visible focus (reversed when mirrored, as in 022). In Manual, **Enter** or **Space** on the focused position applies the current mark, exactly as a click. Each position is named with its string, fret, note and mark, such as "String B, fret 13, C, third", or "String B, fret 13, empty"; after an action, the result is announced ("added third on string B, fret 13", "removed third ...", "replaced note with highlight ..."). The mark-type choice is a group of buttons with accessible names and pressed state. In the automatic modes, activating a position still does nothing.
- Q: How are fret and mark positions drawn at narrow widths? → A: **Derived** (022, constitution V). The fretboard scrolls inside its own box between 320 and 1920 points; the mark-type buttons, name field, Clear and Start buttons wrap or scroll inside their own box with 44-point targets (fretboard positions are exempt, as the keyboard alternative exists).
- Q: What is stored, and what does the server accept? → A: **Derived** (DM-6, FR-7.23, 022 server rules) **+ Default** (limits). The mode "manual", the marks (string 1 to 6, fret 0 to 17, type among the six), the drawing's name and the shared fields (root, strings, note text, mirror) are saved with the exercise by the existing explicit Save, all or nothing; this is an unsaved change until then. Reopening restores Manual with every mark, the name and the other choices. The server refuses an unknown mark type, a string or fret out of range, two marks on the same position, a name over 60 characters, and a marks list that is not a list. Automatic fields (scale, chord, extras, highlights, region) stay stored as given when the mode is manual, so switching back restores them; marks and name stay stored when the mode is not manual. The existing 022 refusal of "manual fields" is lifted for this feature, and the 023 refusal of region values remains. **Default** (FR-7.23, FR-021): diagrams saved before this feature have no marks or name; they are read as an empty marks list and an empty name and open unchanged, so the server accepts a diagram without these two fields. Marks are stored sorted by string, then fret, so the order of placing never matters and placing then removing the same mark leaves no unsaved change.
- Q: Is a manual drawing with no marks a fretboard? → A: **Default** (extends 022 "has a fretboard when its saved mode is not Blank"). Yes. A saved manual drawing with no marks is still a fretboard; the exercise list text still says "fretboard", and practice shows the no-diagram notice (FR-12.3) because nothing is marked.
- Q: What does practice show? → A: **Derived** (FR-12.2, FR-12.3, 022). The "Fretboard & scales" tool shows the drawing identified by its name, with the 022 rule: lowest to highest fret holding a mark on a string that is on, widened to at least five frets within 0 to 17, stating "Frets {from}–{to}" and the note count. With a count of 0 (no marks, or marks only on strings turned off), the no-diagram notice applies (**Default**: consistent with EC-2.7 "all strings off"). The drawing is computed on the device from the stored configuration and works offline once the session has loaded.
- Q: Do plan copies carry the drawing? → A: **Derived** (022). Yes, with all its marks and name, independent of the original; the exercise list text is unchanged ("fretboard"). Team template exercises carry no diagram, so copying is verified with a source exercise that has one.
- Q: Does the drawing have undo? → A: **Default.** No undo history in this slice; each mark is toggled by activating it again, and unsaved edits can be abandoned through the existing unsaved-changes confirmation.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Draw marks by hand (Priority: P1)

An advanced guitarist has a lick no scale describes. In the fretboard editor she chooses Manual, picks a mark type and clicks frets to place marks; clicking the same mark again removes it.

**Why this priority**: The core value: any shape can be put on the neck.

**Independent Test**: Choose Manual, pick "root", click fret 5 on string 6, pick "third", click fret 4 on string 5, and verify both marks show with text and legend; click the root again and verify it disappears.

**Acceptance Scenarios**:

1. **Given** the editor in Manual with an empty drawing, **When** the user picks "highlight" and clicks fret 7 on the third string, **Then** a highlight mark with text appears there, the legend lists "highlight" and the count is 1.
2. **Given** a position with a "third" mark, **When** the user clicks it with "third" selected, **Then** the mark is removed and the count drops by one.
3. **Given** a position with a "third" mark, **When** the user clicks it with "seventh" selected, **Then** the mark becomes "seventh" (never two marks on one position).
4. **Given** the six mark types, **When** the user selects each in turn, **Then** each is offered as a named button with its pressed state, and each mark type is distinguishable by shape and text without color.
5. **Given** Note name text, **When** a mark is placed, **Then** the mark shows the sharp name of the sounding note in the exercise tuning; with Interval text it shows the interval from the drawing's root.
6. **Given** a string turned off, **When** the user looks at the drawing, **Then** that string shows no marks and is faded, the count excludes it, and its marks return when the string is turned on.
7. **Given** mirroring on, **When** the user clicks and uses the arrow keys, **Then** positions and arrows follow the mirrored neck.

---

### User Story 2 - Name the drawing and see it in practice (Priority: P1)

She names the drawing "Lick 1 — Am"; the "Fretboard & scales" tool in the session shows it by that name.

**Why this priority**: Naming makes the drawing recognizable in practice, and without persistence the drawing is lost.

**Independent Test**: Draw two marks, name the drawing, Save, reopen, and open the session with the tool on.

**Acceptance Scenarios**:

1. **Given** a named drawing with marks, **When** the status line renders, **Then** it reads "In the session it shows as: Lick 1 — Am · 2 notes".
2. **Given** an empty name, **When** the status line renders, **Then** the drawing is identified as "Manual drawing".
3. **Given** a saved manual drawing, **When** the exercise is reopened, **Then** the editor is in Manual with every mark, the name, root, strings, note text and mirroring restored.
4. **Given** the session with the tool on, **When** it shows the drawing, **Then** it is identified by its name, cropped from the lowest to the highest marked fret, at least five frets within 0 to 17, with "Frets {from}–{to}" and the count stated.
5. **Given** unsaved marks, **When** the user leaves the editor, **Then** the existing unsaved-changes confirmation applies.
6. **Given** a manual drawing with no marks, **When** the session opens the tool, **Then** the no-diagram notice appears.
7. **Given** a plan copy of an exercise with a manual drawing, **When** opened, **Then** marks and name are present and independent of the original.
8. **Given** a name of more than 60 characters, **When** the user types it, **Then** the field does not accept the extra characters.

---

### User Story 3 - Start from the automatic configuration (Priority: P2)

She starts from "A minor pentatonic" and adds her own mark to turn the scale into a lick.

**Why this priority**: Saves redrawing most of the shape; secondary to drawing freely.

**Independent Test**: Set A minor pentatonic, switch to Manual, press Start from current scale/chord, add a highlight on fret 7 of string 3, and verify every scale note plus the new mark.

**Acceptance Scenarios**:

1. **Given** A minor pentatonic with the A root highlighted, then Manual chosen, **When** she presses Start, **Then** every scale position becomes a mark (A as root, others as note), the drawing's root is A and the name is filled with "A Minor pentatonic".
2. **Given** that drawing, **When** she adds a highlight on fret 7 of the third string, **Then** the drawing keeps every scale mark and the new highlight, and the count is the scale count plus one if the position was empty (or the same if it replaced a mark).
3. **Given** highlighted thirds, fifths and sevenths in the source, **When** converted, **Then** they become third, fifth and seventh marks (by the 022 families: ♭3, 3; ♭5, 5, ♯5; ♭♭7, ♭7, 7), other highlighted intervals become highlight, and every converted mark shows the same Interval text as in the source.
4. **Given** strings turned off or a region (023) selected in the source, **When** converted, **Then** only the positions marked at that moment become marks and the strings setting carries over.
5. **Given** marks already placed, **When** she presses Start, **Then** a confirmation states how many marks will be replaced; cancelling changes nothing.
6. **Given** no automatic mode shown since the editor opened (a new exercise taken from Blank straight to Manual, or a saved manual drawing just reopened), **When** she looks at the Start control, **Then** it is disabled and its name says "Choose a scale or chord first"; after she shows Scale and returns to Manual, it is enabled.
7. **Given** a converted drawing, **When** she changes the scale in the automatic modes, **Then** the manual marks do not change.
8. **Given** she showed Chord or arpeggio after Scale, **When** she returns to Manual and presses Start, **Then** the chord diagram (the most recent automatic mode) is converted.

---

### User Story 4 - Clear the fretboard (Priority: P2)

She clears the fretboard to start a new lick.

**Why this priority**: A small convenience that completes the editing set.

**Independent Test**: Draw marks, press Clear, verify the empty fretboard and "no notes marked".

**Acceptance Scenarios**:

1. **Given** a drawing with marks, **When** she presses Clear, **Then** the fretboard is empty, the status line says "no notes marked" and the legend is empty; the name, root, strings, note text and mirroring are kept.
2. **Given** an empty drawing, **When** she looks at Clear, **Then** it is disabled.
3. **Given** Clear, **When** it is used, **Then** it is announced to assistive technology and counts as an unsaved change.

---

### User Story 5 - Tuning change keeps marks on their frets (Priority: P2)

She changes the exercise tuning to Half-step down.

**Why this priority**: Required by EC-2.8; avoids silently moving a drawn shape.

**Independent Test**: Draw marks in Standard, switch to Half-step down, verify marks stay on the same frets, note names changed and a warning appears.

**Acceptance Scenarios**:

1. **Given** a manual drawing with marks, **When** the tuning changes to Half-step down and the user confirms, **Then** every mark stays on its string and fret, the note names and interval text are recomputed, and the warning stated that the fretboard's notes changed.
2. **Given** the warning, **When** the user cancels, **Then** the tuning and the drawing are unchanged.
3. **Given** a manual drawing with no marks and no tablature notes, **When** the tuning changes, **Then** no warning appears.

---

### User Story 6 - Every fret is accessible (Priority: P2)

All of the manual drawing works by keyboard and assistive technology.

**Why this priority**: Constitution V and 022; an editor that only works with a pointer is not acceptable.

**Independent Test**: Choose a mark type, move to a fret and place and remove marks using only the keyboard.

**Acceptance Scenarios**:

1. **Given** the editor in Manual, **When** the user uses only the keyboard, **Then** the mode choice, mark types, root, name, strings, note text, mirror, Start and Clear are reachable with visible focus and accessible names, and the fretboard is one tab stop.
2. **Given** focus on a position, **When** she presses Enter or Space, **Then** the current mark is applied, exactly as a click.
3. **Given** focus on a position, **When** it is read, **Then** the name states string, fret, note and mark, or that it is empty.
4. **Given** any placement, removal, replacement, Clear or Start, **When** it happens, **Then** the result is announced.
5. **Given** a 320-point screen, **When** the editor renders, **Then** the fretboard and controls fit or scroll inside their own box with no horizontal page overflow.
6. **Given** the legend, **When** read without color, **Then** each type is told apart by name and shape.

### Edge Cases

- A mark on fret 0 (open string) or fret 17 (the last): allowed.
- Same mark on the same position: removed; different mark: replaced; never two marks on one position.
- All strings off: the count is 0 and the status line says "no notes marked"; marks on the strings are kept.
- No marks: "no notes marked"; in practice, the no-diagram notice.
- Tuning change: marks stay on their frets; note names and Interval text are recomputed.
- Switch Manual → Scale → Manual before Save: marks, name and automatic choices are all kept.
- Start from current scale/chord with an empty result (no marked notes): the drawing becomes empty and "no notes marked" is shown.
- Start on a configuration with a region (023): only the positions inside the region become marks.
- Start with no automatic mode shown since the editor opened: disabled, "Choose a scale or chord first".
- Marks only on strings turned off: count 0, "no notes marked", no fretboard tuning warning, and the no-diagram notice in practice.
- Existing exercises (Blank, Scale, Chord, Layers with or without a region): unchanged.
- Name containing markup or a web address: shown as plain text, never interpreted.
- Name only of blanks: treated as empty (identified as "Manual drawing").
- Two tabs editing the same exercise: the existing stale-tab check applies.
- Save failure: the editor keeps every mark and the name and allows retrying.
- Mirror on: marks, focus and arrow keys follow the mirrored neck.
- Narrow screens: the fretboard and controls scroll inside their own box.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The "What to show" control MUST offer **Manual** in addition to Blank, Scale, Chord or arpeggio and Scale + chord, and the choices made in each mode MUST be kept when switching modes until Save.
- **FR-002**: In Manual, the user MUST be able to choose exactly one current mark among note, root, third, fifth, seventh and highlight (**note** selected on entering Manual; the choice is not saved), and activating a fret position (string 1 to 6, fret 0 to 17) by pointer or keyboard MUST apply the current mark there.
- **FR-003**: A position MUST carry at most one mark. Activating a position that carries the current mark MUST remove it; activating one that carries another mark MUST replace it.
- **FR-004**: Every mark MUST show text (Interval, default, or Note name, as chosen) and every mark type MUST be distinguishable without color, by shape as well as text; the legend MUST list each type present with its name, shape and color.
- **FR-005**: Note name text MUST be the sharp name of the sounding note in the exercise tuning. Interval text MUST be measured from the drawing's root, a root chosen among the twelve notes (default C, or the root carried over from the previous mode), and MUST show the position's real interval regardless of its mark type.
- **FR-006**: The user MUST be able to name the drawing, up to 60 user-perceived characters after trimming, stored trimmed and shown as plain text; an empty or blank name MUST be identified as "Manual drawing".
- **FR-007**: The status line MUST read "In the session it shows as: {name} · {count} notes" (or "no notes marked" when the count is 0), the count being every mark on strings that are on.
- **FR-008**: Strings on/off, note text and mirroring MUST apply in Manual; a string turned off MUST show no marks and be faded, and its marks MUST be kept and return when it is turned on.
- **FR-009**: **Start from current scale/chord**, a control in the Manual toolbar, MUST replace the marks with the positions currently marked by the automatic mode (Scale, Chord or arpeggio, or Scale + chord) most recently shown since the editor opened, honoring strings and region: interval 1 → root; highlighted label in the 022 third (♭3, 3), fifth (♭5, 5, ♯5) or seventh (♭♭7, ♭7, 7) family → third, fifth, seventh; other highlighted labels → highlight; positions shown but not highlighted, including dimmed layer notes → note. It MUST set the drawing's root to the root the source measured its intervals from, carry over strings, note text and mirroring, fill the name with the generated name if empty, and leave the marks independent of the scale afterwards.
- **FR-010**: Start MUST ask for confirmation, stating the number of marks, when marks already exist, and MUST be disabled, with "Choose a scale or chord first" in its accessible name and visible hint, when no automatic mode was shown since the editor opened.
- **FR-011**: **Clear** MUST remove every mark while keeping the name, root, strings, note text and mirroring, MUST be disabled when there are no marks, and MUST be announced.
- **FR-012**: When the exercise tuning changes, marks MUST stay on the same string and fret, note names and Interval text MUST be recomputed, and the existing tuning warning MUST also state that the fretboard's notes changed when the drawing is manual with at least one mark on a string that is on; a manual drawing with a count of 0 MUST NOT trigger the fretboard part of the warning.
- **FR-013**: The mode, marks, name and shared fields MUST be saved by the existing explicit, all-or-nothing Save, count as an unsaved change (including Start and Clear), and be restored on reopening, together with the stored choices of the other modes.
- **FR-014**: The server MUST refuse an unknown mark type, a string outside 1 to 6, a fret outside 0 to 17, two marks on one position, a name over 60 characters and a marks value that is not a list, and MUST keep automatic fields as given when the mode is manual and marks and name as given when it is not. It MUST accept a diagram without marks and name (read as an empty list and an empty name), and MUST store marks sorted by string, then fret.
- **FR-015**: A saved manual drawing, even with no marks, MUST count as an exercise with a fretboard.
- **FR-016**: In practice, the "Fretboard & scales" tool MUST show the drawing identified by its name, cropped from the lowest to the highest fret marked on a string that is on, widened to at least five frets within 0 to 17, stating the frets shown and the note count; with a count of 0 (no marks, or marks only on strings turned off) the no-diagram notice MUST apply. It MUST be computed on the device and work offline once the session has loaded.
- **FR-017**: Plan copies MUST carry marks and name, independent of the original.
- **FR-018**: In Manual, Enter and Space on a focused fretboard position MUST apply the current mark; each position MUST be named with its string, fret, note and mark (or empty); every placement, removal, replacement, Clear and Start MUST be announced; the fretboard MUST remain one tab stop with arrow keys reversed when mirrored.
- **FR-019**: Every Manual control MUST be keyboard-operable with visible focus and an accessible name, toggles MUST report their state, and from 320 to 1920 points wide the fretboard and controls MUST scroll inside their own box with no horizontal page overflow.
- **FR-020**: Marks MUST update on the diagram without waiting for the server, and the feature MUST NOT offer audio playback or image export of the drawing.
- **FR-021**: Exercises and diagrams saved before this feature MUST open unchanged (no marks, empty name), and placing then removing the same mark MUST leave no unsaved change.

### Key Entities

- **Fretboard diagram** (from 022 and 023): gains the mode **manual**, a list of marks and a drawing name. The root, strings used, note text and mirror are shared with the automatic modes. Region values do not apply in Manual.
- **Mark**: A position (string 1 to 6, fret 0 to 17) with a type (note, root, third, fifth, seventh, highlight). At most one per position. Its text is derived from the position's note in the exercise tuning.
- **Drawing name**: Plain text of up to 60 characters that identifies the manual drawing in the status line and in practice.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user can draw a five-mark lick, name it and save it in under 2 minutes on first use.
- **SC-002**: Every placement, removal, replacement, Clear and Start appears on the diagram within 0.2 seconds, without waiting for the server.
- **SC-003**: Reopening an exercise restores 100% of the saved marks, the name and the shared choices.
- **SC-004**: Starting from any of the 11 scales or any chord in any root marks exactly the positions the automatic diagram marked, with the right type for 100% of them, and the added mark in the scenario keeps all of them.
- **SC-005**: After a tuning change, 100% of the marks remain on their original string and fret, and the warning appears every time a manual drawing has marks.
- **SC-006**: In practice, the drawing is identified by its name, the cropped fretboard never shows fewer than five frets and always states the frets shown.
- **SC-007**: Every Manual control and every fret position is reachable and operable by keyboard alone, and each of the six mark types is distinguishable without color, from 320 to 1920 points wide.

## Assumptions

- Specs 022 (scales, chords and degrees) and 023 (regions) are in place; this slice adds Manual mode.
- A user draws at most 6 × 18 marks, one per position; no limit beyond that is needed.
- The drawing's root exists only so Interval text has a reference; it does not constrain which marks can be placed.
- The existing product language, design system and catalog conventions apply to all text, with Portuguese and English strings for every new label.
- Audio playback of the drawing and export as an image are not in the product specification and are out of scope.
- Team template exercises carry no diagram; copying is verified with a source exercise that has one.
