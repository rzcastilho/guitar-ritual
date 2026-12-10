# Feature Specification: Fretboard regions

**Feature Branch**: `feature/023-fretboard-regions`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/003-exercise-material/003-fretboard-regions.md (id 003, fretboard-regions)."

## Clarifications

### Session 2026-12-10

Each entry is **Derived** (settled by a cited source: FR-7.13 to FR-7.16, FR-12.2, DM-6, EC-2.7, Q-9, constitution, spec 022) or **Default** (no source settles it; conventional choice).

- Q: What does this slice add to 022? → A: **Derived** (FR-7.13 to FR-7.16, DM-6). The region of the diagram, which 022 fixed to the whole neck (frets 0 to 17). The user now chooses among four regions: **Whole neck**, **Fret range**, **CAGED** and **Notes per string**. Everything else in 022 (modes, grid, strings, note text, mirror, legend, practice tool, copies) is unchanged. "Manual" drawing stays out (still FR-022 of 022).
- Q: Which region do existing and new diagrams have? → A: **Default.** Whole neck. Diagrams saved before this slice open as Whole neck with no change in what they show.
- Q: What does a region do to the notes? → A: **Derived** (FR-7.13, EC-2.7). Only positions inside the region are marked. Notes outside it do not appear, are not counted and are not in the legend. The strings toggle still applies on top of the region. If nothing is marked, the status line says "no notes marked" (EC-2.7) and practice shows the no-diagram notice (FR-12.3).
- Q: How does the editor show the region? → A: **Default.** The editor keeps showing the whole neck (frets 0 to 17), so the user keeps their bearings; frets outside the region are visibly de-emphasized and carry no notes, and the region's frets are stated. The session crops to the region (next entry).
- Q: How does the session crop? → A: **Derived** (FR-12.2) **+ Default** (the rule is the 022 widening rule, applied to the region). The session shows the lowest to highest fret that holds a marked note, widened to at least five frets within 0 to 17 (frets 5–8 → 5–9; 15–16 → 13–17; 0–0 → 0–4), and states "Frets {from}–{to}". With a region, the cropped span is therefore never wider than the region plus the widening.
- Q: How does Fret range work? → A: **Derived** (FR-7.14). The user sets the first and last fret, each between 0 and 17. **Default**: the first fret cannot be greater than the last (a single fret, first = last, is allowed); a change that would break this moves the other bound with it, so the pair is always valid. Starting values when Fret range is picked: 0 and 17 (the current whole neck), so the first change narrows it. The status line states "Frets {first}–{last}".
- Q: What does a scale with few notes in the range show? → A: **Derived** (scenario). Only the notes of the scale that fall in the range appear. If none do, the status line says "no notes marked".
- Q: How does CAGED define the region? → A: **Derived** (FR-7.15, Q-9 open) **+ Default** (the approximate region). CAGED here is a **fret region**, not the exact fingering of each shape (scope boundary; Q-9 stays open). The user picks the shape among C, A, G, E and D. Each shape is the open-position chord form of that name moved up the neck until its root lands on the chosen root. With the open form's root at fret 0 on the shape's own root note, the shift is the number of semitones from the shape's name to the root, 0 to 11 (for example shape E, root G: 7 − 4 = 3), plus the tuning offset (see the clarify-review entry on tuning: +1 in Half-step down). The region covers five frets from the shift: **shift to shift + 4**. Examples: G major, shape E → frets 3–7 (the region around the root at fret 3); A minor, shape A → frets 0–4; D major, shape C → frets 2–6; B, shape A → 2–6. The status line states "Frets {from}–{to}". Only the lowest occurrence is shown, not the repeat 12 frets higher.
- Q: Which root does CAGED use, and in which modes is it offered? → A: **Default.** The root in scale and chord modes; the chord root in layers (degrees are counted from it, 022). CAGED is offered in every mode. It is the same region for scales, chords and layers; it only depends on the root and the shape. Changing the root recomputes the region and its stated frets immediately.
- Q: How does Notes per string define the position? → A: **Derived** (FR-7.16) **+ Default** (the position numbering). Seven-note scales use three notes per string and give **7 positions**; pentatonic scales use two notes per string and give **5 positions**. Position *n* starts, on the lowest string (string 6), at the *n*th note of the scale counted from the root, at its lowest fret (0 to 11), moved up 12 frets when the pattern would otherwise leave frets 0 to 17 (see the clarify-review entry). Each string carries the stated number of consecutive scale notes, rising in pitch; the next string up starts on the first scale note above the last note of the string below. Strings turned off still count for this pattern, so a position keeps its shape whichever strings are on. The user picks a position by number (1 to 7, or 1 to 5), position 1 being the default. The status line states "Frets {from}–{to}" for the lowest to highest fret holding a note of the position. Pentatonic means minor pentatonic and major pentatonic; the blues scale is not a pentatonic here (FR-7.16).
- Q: When is Notes per string unavailable? → A: **Derived** (FR-7.16, scenario). For chord mode, for layers (which include a chord), and for the blues scale. The control is then shown as unavailable with the reason in its accessible name (or not offered, never an enabled control that does nothing). It is available for the ten other scales.
- Q: What happens when a choice makes the selected region unavailable? → A: **Derived** (scenario) **+ Default** (which option). When Notes per string is selected and the user switches to the blues scale, to chord mode or to layers, the region falls back to **Whole neck** and a notice says the region changed and why (for example "Notes per string is not available for the blues scale. The region is now the whole neck."). The notice is announced to assistive technology and stays until the user changes the region or leaves the editor. Switching between the 7-note and 5-note scales while Notes per string stays valid keeps it, but the position is kept if it still exists and otherwise becomes position 1 (a position 6 or 7 does not exist in a pentatonic).
- Q: What does a change of root, scale, chord or tuning do to the region? → A: **Default.** The region choice (kind, fret range, shape, position) carries over and the marked notes are recomputed from it. The tuning change recomputes Fret range, CAGED and Notes per string against the new tuning like any other note, and the existing tuning warning still applies.
- Q: What is stored, and what does the server accept? → A: **Derived** (DM-6, FR-7.13 to FR-7.16, 022 server rules). The region kind with the values it needs: first and last fret (Fret range only), shape (CAGED only), position (Notes per string only). Saved all or nothing with the rest of the configuration by the existing explicit Save; it counts as an unsaved change; reopening restores every region choice. The server refuses an unknown region, a fret outside 0 to 17, a first fret greater than the last, a shape other than C, A, G, E or D, a position outside the scale's positions, and Notes per string with a mode or scale that does not allow it. Fields that do not apply to the chosen region are stored as given so that switching back restores them, as with the other mode-specific fields.
- Q: Where else does the region show? → A: **Derived** (spec 022). The practice tool and the status line use it. Plan copies carry the region with the rest of the configuration. The exercise list text is unchanged ("fretboard").
- Q: What does the status line say now? → A: **Derived** (EC-2.7) **+ Default** (form). It keeps the 022 form "In the session it shows as: {name} · {count} notes", extended for any region other than Whole neck by stating the covered frets, "Frets {from}–{to}"; and says "no notes marked" when the count is 0. The exact composition is in the clarify-review entry on the status line.
- Q: Is the open fingering of each CAGED shape in scope? → A: **Derived** (breakdown scope boundary, Q-9). No. Only the approximate region. Which notes a teacher might expect to see inside or outside it is the open question Q-9.

### Session 2026-12-10 (clarify review)

- Q: What if a notes-per-string position, started at its lowest fret on string 6, needs a fret below 0 on a higher string? → A: **Default** (move the whole pattern up an octave; the convention for patterns that do not fit at the nut). This does happen. F melodic minor, position 7, Standard: E(0), F(1), G(3) on string 6, then A♭ would need fret −1 on string 5. It happens more often in Drop D, where string 6 is 7 semitones below string 5. Rule: let *f* be the lowest fret (0 to 11) of the position's starting note on string 6. If every note of the six-string pattern lies within frets 0 to 17 when started at *f*, use *f*. Otherwise start at *f* + 12. Every scale, root, position and tuning in this product fits one of the two (checked over 11 scales × 12 roots × every position × 3 tunings). The F melodic minor position 7 example therefore starts at fret 12 and covers frets 11–17. Every string always carries exactly 3 notes (seven-note scales) or 2 notes (pentatonics), and no note is ever dropped.
- Q: Does CAGED depend on the tuning? → A: **Default** (the shapes sit on strings 5 to 1, as on a real neck). Yes. In Half-step down every string sounds a semitone lower, so the same shape sits one fret higher. Shift = (root − shape name + tuning offset) mod 12, 0 to 11. The offset is 0 for Standard and for Drop D (strings 5 to 1 are unchanged) and 1 for Half-step down. Examples: G, shape E, Half-step down → frets 4–8; G, shape E, Drop D → frets 3–7. The region is still shift to shift + 4, so it never goes past fret 15.
- Q: How does the status line combine the count and the covered frets? → A: **Default** (extends the 022 form). Whole neck: unchanged from 022, "In the session it shows as: {name} · {count} notes", or "no notes marked". Any other region appends " · Frets {from}–{to}": "In the session it shows as: {name} · {count} notes · Frets {from}–{to}". With no marked notes it reads "no notes marked · Frets {from}–{to}", so the user still sees which frets are empty. The frets stated are the region's frets: Fret range → first–last; CAGED → shift–shift+4; Notes per string → lowest to highest fret of the position's full six-string pattern. Turning strings off does not change these frets; only the count changes. The session states the frets it actually shows after cropping and widening (FR-012), which can differ.
- Q: How do the stored values that do not apply to the chosen region interact with validation? → A: **Default.** The server checks every region value it receives, whether or not it applies: kind is one of the four; first and last fret are integers 0 to 17 with first ≤ last; shape is C, A, G, E or D; position is an integer 1 to 7. Two checks apply only when the kind is Notes per string: the position must be 1 to 5 for a pentatonic, and the mode or scale must allow it. A stored position that does not exist for the current scale (for example 7 kept while on Fret range, then a pentatonic chosen) becomes 1 when the user selects Notes per string.
- Q: Is a change made by the automatic fallback to Whole neck an unsaved change? → A: **Default.** Yes. Like any edit to the configuration, it counts as an unsaved change and the unsaved-changes confirmation applies. Nothing is saved until the explicit Save. Only Notes per string can be the source of a fallback: Fret range and CAGED are valid in every mode and scale.
- Q: What does the fret-range input do with a value outside 0 to 17 or a non-integer? → A: **Default** (bound a value by its allowed range). Typed values are kept within 0 to 17 (below 0 becomes 0, above 17 becomes 17), and non-integer input is not accepted. The keyboard step is one fret. After this, the rule that first ≤ last applies (FR-003).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Crop the diagram to a fret range (Priority: P1)

A guitarist studying one area of the neck sets the first and last fret so the diagram only shows the notes there.

**Why this priority**: The simplest, most direct way to crop, and the base every other region builds on.

**Independent Test**: Pick a scale, choose Fret range 5 to 8, and verify only notes on frets 5 to 8 are marked and counted.

**Acceptance Scenarios**:

1. **Given** a scale diagram on Whole neck, **When** the user picks Fret range, **Then** the first and last fret start at 0 and 17 and the diagram is unchanged.
2. **Given** Fret range with first fret 5 and last fret 8, **When** the diagram renders, **Then** only scale notes on frets 5 to 8 appear and the count covers only those.
3. **Given** a range with no notes of the chosen scale on the enabled strings, **When** the diagram renders, **Then** the status line says "no notes marked" and the fretboard stays visible.
4. **Given** first fret 10, **When** the user sets the last fret to 7, **Then** the first fret also becomes 7 so the range stays valid; no range with first greater than last can be created.
5. **Given** the fret-range inputs, **When** the user types a value below 0 or above 17, **Then** it is kept at 0 or 17 respectively, and non-integer input is not accepted.
6. **Given** Fret range 5 to 8 with no notes of the scale there, **When** the status line renders, **Then** it reads "no notes marked · Frets 5–8".

---

### User Story 2 - Show a CAGED region (Priority: P1)

The guitarist picks one of the five CAGED shapes and sees the part of the neck around the root where that shape lives, with the covered frets stated.

**Why this priority**: The most common way guitarists divide the neck.

**Independent Test**: G major, shape E: the diagram shows frets 3–7 and the status line says "Frets 3–7".

**Acceptance Scenarios**:

1. **Given** the G major scale, **When** the user picks CAGED and shape E, **Then** the notes shown are those on frets 3 to 7, around the root at fret 3, and the status line states "Frets 3–7".
2. **Given** CAGED with shape C, **When** the user changes the root, **Then** the region and stated frets update immediately.
3. **Given** CAGED, **When** the user changes shape among C, A, G, E and D, **Then** the stated frets change accordingly.
4. **Given** a chord or layers diagram, **When** the user picks CAGED, **Then** the region follows the (chord) root and shape.
5. **Given** G major, shape E, in Half-step down, **When** the diagram renders, **Then** the region is frets 4–8; in Drop D it is frets 3–7.

---

### User Story 3 - Show a position by notes per string (Priority: P2)

The guitarist studying a scale picks a position and sees the fixed pattern of notes per string (three per string for seven-note scales, two for pentatonics).

**Why this priority**: A standard practice pattern for scales, secondary to the two region types above.

**Independent Test**: A natural minor, Notes per string, position 1: every enabled string shows three consecutive scale notes.

**Acceptance Scenarios**:

1. **Given** a seven-note scale, **When** the user picks Notes per string and a position (1 to 7), **Then** each string shows three consecutive scale notes and the status line states the covered frets.
2. **Given** a minor or major pentatonic, **When** the user picks Notes per string, **Then** the positions are 1 to 5 and each string shows two notes.
3. **Given** chord or layers mode, or the blues scale, **When** the user looks at the region choice, **Then** Notes per string is unavailable and says why.
4. **Given** minor pentatonic with Notes per string and position 4, **When** the user switches to the blues scale, **Then** the region falls back to Whole neck and a notice explains it.
5. **Given** Notes per string with a chord picked, **When** the user switches to chord mode, **Then** the region falls back to Whole neck with a notice; the option is not offered for chords.
6. **Given** a seven-note scale at position 7, **When** the user switches to a pentatonic, **Then** the position becomes 1.
7. **Given** F melodic minor, position 7, Standard tuning, **When** the diagram renders, **Then** the pattern starts at fret 12 on string 6 (it would need fret −1 on string 5 if started at fret 0), every string shows three notes, and the status line states "Frets 11–17".

---

### User Story 4 - The region is saved and seen in practice (Priority: P1)

The chosen region is part of the diagram: reopening restores it and the session shows the fretboard cropped to it.

**Why this priority**: Without it the region is lost on every visit and its purpose, focused practice, is not met.

**Independent Test**: Save CAGED shape A on A minor, reopen, and open the session; both show the same region.

**Acceptance Scenarios**:

1. **Given** a saved region, **When** the exercise is reopened, **Then** the region kind and its values are restored.
2. **Given** a region with notes spanning fewer than five frets, **When** the session shows it, **Then** at least five frets are shown, within 0 to 17, and "Frets {from}–{to}" is stated.
3. **Given** unsaved region changes, **When** the user leaves, **Then** the existing unsaved-changes confirmation applies.
4. **Given** an exercise saved before this feature, **When** opened, **Then** its region is Whole neck and its diagram is unchanged.
5. **Given** a plan copy of an exercise with a region, **When** opened, **Then** the region is present and independent of the original.

---

### User Story 5 - Region choice is accessible (Priority: P2)

All region controls work by keyboard and with assistive technology.

**Why this priority**: Accessibility requirement carried from 022.

**Independent Test**: Choose each region type and set its values using only the keyboard.

**Acceptance Scenarios**:

1. **Given** the editor, **When** the user uses only the keyboard, **Then** the region choice, the fret inputs, the shape choice and the position choice are reachable with visible focus and accessible names.
2. **Given** the region selected, **When** it changes, **Then** the stated frets and any fallback notice are announced to assistive technology.
3. **Given** an unavailable region option, **When** it is read, **Then** its accessible name says why it is unavailable.
4. **Given** narrow screens (320 points), **When** the controls render, **Then** they fit or scroll inside their own box.

### Edge Cases

- Fret range with first = last: allowed; a single fret.
- Fret range, CAGED or position that yields no marked notes (including all strings off): "no notes marked" in the editor; the no-diagram notice in practice.
- Shape and root combinations that leave the five-fret region touching frets above 17: not possible, since the shift (tuning offset included) is at most 11 and the region ends at fret 15.
- Notes-per-string position whose lowest start would need a fret below 0 (or above 17) on some string: the whole pattern starts 12 frets higher; one of the two always fits.
- Layers with a scale that has Notes per string selected: the region falls back to Whole neck with a notice.
- Scale switched between seven-note and pentatonic with Notes per string: position kept if valid, else 1.
- Tuning change: marked notes recomputed against the region; the existing warning applies.
- Mirror on: the region is mirrored with the neck.
- Existing diagrams with no region: Whole neck.
- A region and a string turned off: both limit the notes.
- Narrow screens: the region controls and the fretboard scroll inside their own boxes.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The editor MUST let the user choose the region among exactly Whole neck (default), Fret range, CAGED and Notes per string.
- **FR-002**: Whole neck MUST be frets 0 to 17, as before.
- **FR-003**: For Fret range, the user MUST be able to set the first and last fret, each between 0 and 17, starting at 0 and 17; the first fret MUST NOT exceed the last, and the system MUST keep the pair valid by moving the other bound.
- **FR-004**: For CAGED, the user MUST choose the shape among C, A, G, E and D, and the system MUST show the region from the shift to the shift plus four frets, where the shift is (the (chord) root − the shape's name + the tuning offset) mod 12, the offset being 0 for Standard and Drop D and 1 for Half-step down, and MUST state the frets covered.
- **FR-005**: For Notes per string, the user MUST choose a position: seven-note scales use three notes per string (positions 1 to 7), pentatonic scales use two (positions 1 to 5), following the numbering in Clarifications; the pattern MUST start at the lowest fret of the starting note on string 6 and move up 12 frets when any note would otherwise fall outside frets 0 to 17, so every string carries exactly 2 or 3 notes; and the system MUST state the frets covered by the full six-string pattern.
- **FR-006**: Notes per string MUST be unavailable for chord mode, layers and the blues scale, and the unavailability and its reason MUST be perceivable without color or pointer.
- **FR-007**: Only marked positions inside the region MUST appear, be counted and appear in the legend; the strings toggle MUST still apply on top of it.
- **FR-008**: When a change makes the selected region unavailable, the system MUST fall back to Whole neck and show a notice stating what changed and why. When the scale changes and Notes per string stays valid, the position MUST be kept if it exists and otherwise become 1.
- **FR-009**: The status line MUST read "In the session it shows as: {name} · {count} notes" for Whole neck (or "no notes marked"), and for any other region MUST append " · Frets {from}–{to}" with the region's frets, including when it reads "no notes marked".
- **FR-010**: The region and its values MUST be part of the configuration stored by the existing explicit Save, counted as an unsaved change (including an automatic fallback) and restored on reopening. The server MUST refuse an unknown kind, a fret outside 0 to 17, first > last, a shape other than C/A/G/E/D, or a position outside 1 to 7, whether or not the value applies to the chosen kind. When the kind is Notes per string, it MUST also refuse a position above 5 for a pentatonic, and chord mode, layers or the blues scale.
- **FR-011**: Diagrams saved before this feature MUST open as Whole neck with the same notes.
- **FR-012**: In practice, the fretboard MUST be cropped to the region: from the lowest to the highest fret holding a marked note, widened to at least five frets within 0 to 17, stating the frets shown.
- **FR-013**: Plan copies MUST carry the region, independent of the original.
- **FR-014**: The region controls MUST be keyboard-operable with accessible names, changes and the fallback notice MUST be announced, and narrow screens MUST scroll the controls and the fretboard in their own box.
- **FR-015**: The marked notes inside the region MUST be recomputed from the exercise tuning whenever the tuning, root, scale, chord or region changes, without waiting for the server.
- **FR-016**: The system MUST NOT show the exact fingering of the CAGED shapes in this slice, only the approximate region.

### Key Entities

- **Fretboard diagram** (from 022): gains a region: kind (whole neck, fret range, CAGED, notes per string), first and last fret (fret range only), CAGED shape (C, A, G, E, D), and position (notes per string only, 1 to 7 or 1 to 5). Region values that do not apply to the chosen kind are kept so switching back restores them.
- **Region**: The set of frets, or positions, of the neck whose notes are marked. It is derived from the kind and its values plus the (chord) root, scale and tuning.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: For all 12 roots × 5 shapes × 3 tunings, the CAGED region stated and the notes marked match the rule. For each of the 11 scales that allow Notes per string, in every root, position and tuning, every enabled string shows exactly the stated number of notes (2 or 3), all within frets 0 to 17.
- **SC-002**: A user can crop a scale to a chosen CAGED shape in under 30 seconds on first use.
- **SC-003**: Every region change appears on the diagram within 0.2 seconds, without waiting for the server.
- **SC-004**: Reopening an exercise restores 100% of the saved region choices.
- **SC-005**: In practice the cropped fretboard never shows fewer than five frets and always states the frets shown.
- **SC-006**: Every region control is reachable and operable by keyboard alone, from 320 to 1920 points wide.
- **SC-007**: A region that becomes unavailable always produces a fallback to Whole neck and a notice; no combination leaves the user with an enabled control that does nothing.

## Assumptions

- Spec 022 (scales, chords, degrees) is in place; this slice only adds the region.
- The CAGED region is approximate (five frets from the shift, lowest occurrence only); the exact fingering of each shape follows once Q-9 is decided.
- Notes-per-string positions are numbered from the scale's root on the lowest string, and the three-per-string and two-per-string patterns are the common ones for seven-note and pentatonic scales.
- The editor shows the whole neck with the region marked; only the session crops.
- The product's existing language and design system apply to all text.
- Team template exercises carry no diagram; copying is verified with a source exercise that has one.
