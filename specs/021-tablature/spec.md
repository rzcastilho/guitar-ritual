# Feature Specification: Tablature

**Feature Branch**: `feature/021-tablature`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/003-exercise-material/001-tablature.md (id 001, tablature)."

## Clarifications

### Session 2026-12-10

Each entry is marked **Derived** (settled by a cited source) or **Default** (no source settles it; conventional, constitution-consistent choice). "Design prototype" means `docs/system-design/screens/source/Exercicio.dc.html` and "design 13" means `docs/system-design/03-domain-components.md` § 13 (Principle VIII).

- Q: Where does a note sit, and what happens when the time signature changes? → A: **Derived** (DM-5 "position on the staff", FR-6.13 "rearranges the positions; notes that end up past the last measure", breakdown scenario "notes would fall past the last measure", design prototype keys notes by string + staff column). A note is placed by **string (1–6) and staff position**, a number counted from the start of the staff (1 to measures × positions per measure). Measure and position-in-measure are derived: in 4/4 staff position 17 is measure 2, position 1; in 3/4 or 6/8 it is measure 2, position 5. The number of measures does not change when the signature changes. Changing the signature therefore reflows notes across measure boundaries, and a note whose staff position is greater than measures × positions per measure is past the last measure. Example: 2 measures of 4/4 (32 positions) switched to 3/4 (24 positions) leaves notes at staff positions 1–24 visible (a note at 4/4 measure 1 position 14 now shows at measure 2 position 2) and puts notes at 25–32 (4/4 measure 2 positions 9–16) past the last measure. Going from 3/4 or 6/8 to 4/4, or between 3/4 and 6/8, never puts a note past the last measure.
- Q: What happens to notes past the last measure before saving? → A: **Default.** They are hidden but kept in the editor until Save, and they show again as soon as they fit (switching back to a larger signature or adding a measure) before saving. On Save they are discarded and never stored. Removing the last measure erases the notes in it and every hidden note past it (FR-6.10). The warning appears before the signature change is applied, gives how many notes would be hidden, and has "Continue" and "Cancel"; Cancel leaves signature and notes unchanged. No warning appears when no note would be hidden.
- Q: What is the maximum number of measures (Q-4, EC-2.6)? → A: **Derived** (design prototype caps "New bar" at 16). At most **16 measures** (256 positions per string in 4/4). At 16 measures "Add measure" is disabled and a visible message says the 16-measure limit is reached. The server refuses a tablature with more than 16 or fewer than 1 measure.
- Q: Does a tablature always exist for an exercise? → A: **Derived** (design prototype: the tablature section is always present in the editor and the summary reads "Written" or "Blank"; the library lists "tablature" only when notes exist; FR-3.6, FR-9.10, EC-4.4). The editor always shows the tablature section; there is no "Add tablature" or "Remove tablature" action. A new exercise, and every existing exercise, starts with a blank tablature: **2 measures, 4/4**, no notes. An exercise **has tablature** when its saved tablature holds at least one note; only then does the tablature count as material in the library and the practice session (copies always carry the whole tablature, FR-014). Signature and measure count are stored with the exercise even with no notes. "Clear" followed by Save gives an exercise without tablature.
- Q: Which tunings and string names? → A: **Derived** (FR-6.3, FR-6.4, DM-2, design prototype). Tuning is an attribute of the **exercise** (not of the tablature), one of Standard, Drop D, Half-step down. Every existing and new exercise defaults to Standard. Staff rows, from top (string 1) to bottom (string 6), are named: Standard **e B G D A E**; Drop D **e B G D A D**; Half-step down **e♭ B♭ G♭ D♭ A♭ E♭** (the highest string is lower-case so it can be told from the lowest). The editor's tuning control is in the tablature section; the fretboard features (003-exercise-material/002 to 004) read the same value later. This feature does not recalculate any fretboard.
- Q: Does a tuning change alter notes? → A: **Derived** (EC-2.8). Fret numbers never change; only string names do. When the tablature has at least one note (visible or hidden), a warning says the sounding notes will change, with "Continue" and "Cancel"; Cancel keeps the previous tuning. With no notes no warning is shown.
- Q: Which string is drawn at the top, and how do arrows move? → A: **Derived** (design 13, design prototype). String 1 (highest pitch) is at the top. Up moves towards string 1, Down towards string 6. Left/Right move one staff position, continuing into the previous or next measure and across staff lines; every arrow stops at the edge (string 1/6, first/last position of the last measure). Entering a fret does not move the selection.
- Q: Can a position hold more than one note? → A: **Derived** (DM-5). One note per string per staff position, so a position column holds up to six notes (a chord). Entering a fret on an occupied string/position replaces its fret.
- Q: How do two-digit frets work on the keyboard and number pad? → A: **Derived** (FR-6.6, A-21, design prototype). Typing a digit on the selected position sets the fret to that digit and starts a sequence. If the next input is another digit, the current fret is 1 or 2, and the two digits together give 24 or less, the fret becomes the two-digit value and the sequence ends; otherwise the new digit replaces the fret and starts a new sequence. Any other action (moving, clicking, erasing, technique, mute, signature, tuning, measure actions) ends the sequence. There is no time-out. Examples: "1","2" → 12; "2","4" → 24; "2","5" → 5; "3","4" → 4; "1","2","3" → 3. Frets above 24 are never stored. Typing a fret on a muted position replaces the "x" with the fret; typing on a note with a technique keeps the technique.
- Q: What do techniques and muted notes do? → A: **Derived** (FR-6.8, FR-6.9, design 13.2/13.4, design prototype). Techniques are toggle controls with full names: Hammer-on (mark "h"), Pull-off ("p"), Slide ("/"), Bend ("b"), Vibrato ("~"). A note carries at most one technique; choosing another replaces it; choosing the active one removes it. Techniques are unavailable on an empty or muted position. "Muted" is a toggle in the same group: on an empty or fretted position it makes a muted note ("x", no fret, no technique); on a muted note it erases the note. Each mark is a distinct symbol with an accessible name, never color alone.
- Q: How is saving handled? → A: **Derived** (FR-3.8, EC-2.9, EC-2.10; 004 clip-save clarification; design prototype marks every tablature change as unsaved). Tablature edits and tuning are part of the exercise and are stored only by the existing explicit Save, all or nothing with the other exercise fields, and count as unsaved changes for the leave confirmation. The tablature and tuning are part of the exercise's stored version for the other-tab check; "Overwrite" replaces them. Edits appear on the staff on the device without waiting for the server (constitution stack: "client components with immediate response"); no per-keystroke server round trip may delay input.
- Q: What does the beat count show? → A: **Derived** (FR-6.1, design 13.1, design prototype). Above each measure, at the positions where beats fall: 4/4 → "1 2 3 4" on positions 1, 5, 9, 13; 3/4 → "1 2 3" on 1, 5, 9; 6/8 → "1 2 3 4 5 6" on 1, 3, 5, 7, 9, 11. Other positions are unlabeled.
- Q: How does the staff wrap and scroll? → A: **Derived** (FR-6.12, design 13.1). At every width each staff line holds two measures (the last line holds one when the count is odd). The staff container has a minimum width (editor 860, session 600) and scrolls horizontally inside itself when the screen is narrower; the page never scrolls horizontally.
- Q: What is read-only in practice? → A: **Derived** (FR-9.10, FR-9.11, EC-4.4, design 13.1/13.5, Principle I). When the block's exercise has tablature, the session material section shows it at session density with time signature, tuning name and string names, beat count, frets, "x" and technique marks; nothing is selectable or editable and nothing plays. It is exposed to assistive technology as one image with a text description giving time signature, tuning and number of measures and notes. It stays visible when the connection is lost after the session loaded. An exercise without tablature shows no tablature in practice.
- Q: Do plan copies and publications carry the tablature? → A: **Derived** (FR-15.3, FR-15.7, breakdown prompt; 012 "everything the exercise has") **+ Default** (what is testable in this wave). Copying an exercise as part of a plan copy copies its tuning, signature, measure count and all notes, and the copy is independent of the original. Team template exercises carry no tablature (009), so in this wave copies get the blank default; the copy rule is verified at domain level with a source exercise that has tablature. Publications do not exist yet (community gallery wave); when they arrive they show the tablature read-only like the session. This feature does not extend the team template load operation.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Write tablature in the exercise editor (Priority: P1)

The guitarist opens an exercise, chooses time signature and tuning, selects positions on the staff and types frets, building a riff or exercise inside the product.

**Why this priority**: Writing the tablature is the core value; without it nothing can be read in practice.

**Independent Test**: Open an exercise, select string 3, measure 1, position 1, type "12", save, reopen: the note shows 12 on that string and position.

**Acceptance Scenarios**:

1. **Given** a new exercise or an exercise never given tablature, **When** the editor opens, **Then** the tablature section shows a blank six-string staff with 2 measures of 4/4 (16 positions each), the exercise tuning (Standard by default) with string names e B G D A E from top to bottom, the beat count above, and nothing selected.
2. **Given** the staff, **When** the user clicks a string at a point in the measure, **Then** that position is highlighted and a text line describes string, measure, position and fret (or "empty"), plus the technique when there is one.
3. **Given** a selected position, **When** the user types "1" then "2", **Then** the fret is 12; "2" then "5" gives 5; "3" then "4" gives 4; the selection does not move.
4. **Given** a selected position, **When** the user uses the on-screen number pad (0–9 and "Erase"), **Then** it behaves exactly as the physical keyboard.
5. **Given** a selected note, **When** the user presses Backspace or Delete (or "Erase"), **Then** the note is erased.
6. **Given** a selection, **When** the user presses the arrow keys, **Then** the selection moves between positions (left/right, continuing into the adjacent measure) and strings (up towards string 1, down towards string 6), stopping at the edges.
7. **Given** a tablature with 2 measures, **When** the user adds a measure, **Then** it is appended; **When** the user removes the last measure, **Then** it and its notes are removed; with one measure left, removal is unavailable.
8. **Given** notes in several measures, **When** the user presses "Clear" and confirms, **Then** all notes are erased and the measures, time signature and tuning remain.
9. **Given** 16 measures, **When** the user tries to add another, **Then** the action is unavailable and a message names the 16-measure limit.
10. **Given** a width of 320 points, **When** the staff is wider than the screen, **Then** the staff scrolls horizontally inside its container and the page does not; at every width each staff line holds two measures.

---

### User Story 2 - Techniques and muted notes (Priority: P2)

The guitarist annotates notes with hammer-on, pull-off, slide, bend, vibrato, or marks a muted note.

**Why this priority**: Makes the tablature faithful to real exercises, but a plain-fret tablature is already useful.

**Independent Test**: Select a note, mark "Slide", see "/" next to the number; mark it again and it disappears.

**Acceptance Scenarios**:

1. **Given** a note with fret 7, **When** the user marks Hammer-on, **Then** "h" appears next to the number and the position description includes the technique.
2. **Given** a note with a technique, **When** the user marks the same technique again, **Then** it is removed; marking a different one replaces it.
3. **Given** an empty or fretted position, **When** the user marks it Muted, **Then** "x" is shown and any fret and technique are dropped; marking Muted again erases the note; typing a fret replaces the "x".
4. **Given** an empty or muted position, **When** the user looks at the technique controls, **Then** they are unavailable.

---

### User Story 3 - Time signature and tuning with safe warnings (Priority: P2)

The guitarist changes time signature or tuning on an existing tablature and is warned about the effects before they apply.

**Why this priority**: Protects written work from silent loss or silent meaning changes.

**Independent Test**: In 2 measures of 4/4, write notes in measure 2 positions 9–16, switch to 3/4: a warning names the count; confirming hides them; saving discards them.

**Acceptance Scenarios**:

1. **Given** 2 measures of 4/4 with notes at measure 2 positions 9–16 (staff positions 25–32), **When** the user switches to 3/4, **Then** a warning gives how many notes would be hidden and offers "Continue" or "Cancel"; on Cancel nothing changes.
2. **Given** the user continued, **Then** the staff shows 2 measures of 3/4 and a note that was at 4/4 measure 1 position 14 is shown at measure 2 position 2; **When** they save and reopen, **Then** the hidden notes are gone; if instead they switch back to 4/4 or add a measure before saving, the hidden notes that fit reappear.
3. **Given** no note would be hidden, **When** the user switches (e.g. 3/4 to 6/8, or 3/4 to 4/4), **Then** no warning is shown.
4. **Given** a tablature with notes, **When** the user changes tuning to Drop D, **Then** a warning says the sounding notes change; on Continue fret numbers stay the same and the lowest string name becomes D; on Cancel the tuning stays.
5. **Given** a tablature with no notes, **When** tuning changes, **Then** no warning is shown.

---

### User Story 4 - Read the tablature during practice (Priority: P1)

During a daily session the guitarist reads the exercise's tablature in the material section without leaving the practice screen.

**Why this priority**: The reason the tablature exists.

**Independent Test**: Start a session with a block whose exercise has tablature: it is shown read-only with signature, tuning, count and techniques; with the connection cut it still shows.

**Acceptance Scenarios**:

1. **Given** a block whose exercise has tablature (at least one saved note), **When** the practice screen opens, **Then** the material section shows it read-only, with time signature, tuning, string names, count, frets, "x" and technique marks, exposed to assistive technology as an image with a text description.
2. **Given** a block whose exercise has no notes in its tablature, **Then** no tablature appears.
3. **Given** the session has loaded, **When** the connection is lost, **Then** the tablature remains visible.
4. **Given** the read-only tablature, **Then** nothing can be selected or edited and nothing plays.

---

### User Story 5 - Keyboard-only and screen-reader use (Priority: P2)

A guitarist who cannot use a pointer navigates, edits and reads the tablature entirely with the keyboard and assistive technology.

**Why this priority**: Constitution Principle V; the staff cells are the one place where 44-point targets are exempt because a keyboard alternative exists.

**Independent Test**: With only the keyboard, tab into the staff, move across positions and enter a note; each move is announced.

**Acceptance Scenarios**:

1. **Given** keyboard focus on the staff, **When** the user moves to a position, **Then** string, measure, position and content (fret, "x", technique or "empty") are announced politely.
2. **Given** keyboard focus, **When** the user types digits, presses arrows, Backspace/Delete, **Then** everything possible with the pointer can be done, including techniques, mute, signature, tuning and measure actions through their focusable controls.
3. **Given** any state, **Then** the selected position has a visible indicator (inner ring) that does not rely on color alone, technique and mute toggles announce their state, and all controls have accessible names in Portuguese and English.

---

### User Story 6 - Tablature travels with plan copies (Priority: P3)

Copying a plan's exercises brings the tablature along; publications will show it read-only when they exist.

**Why this priority**: Completes the material; depends on the copy/gallery features.

**Independent Test**: At domain level, copy an exercise that has tablature and Drop D tuning: the copy has the same tuning, signature, measures and notes and can be edited without altering the original.

**Acceptance Scenarios**:

1. **Given** an exercise with tablature used in a copied plan, **When** the copy is made, **Then** the new exercise has the same tuning, signature, measure count and notes.
2. **Given** the copy, **When** the user edits its tablature or tuning, **Then** the original is unchanged.
3. **Given** a ready-made plan of template exercises (no tablature), **When** it is copied, **Then** each copied exercise has Standard tuning and a blank 2-measure 4/4 tablature.

### Edge Cases

- Tablature at the 16-measure limit: the staff stays usable and scrolls; the limit message is clear (EC-2.6).
- Saving fails: everything typed stays, hidden notes included, and the user can retry (EC-2.10); the same exercise edited in two tabs follows the last-save-wins warning (EC-2.9).
- Leaving the editor with unsaved tablature or tuning changes triggers the existing unsaved-changes confirmation.
- Removing the last measure erases the notes in it and any hidden notes past it immediately in the editor (restored only by leaving without saving); no confirmation is asked.
- "Clear" on a tablature with no notes does nothing and asks nothing; with notes (visible or hidden) it asks for confirmation, and confirming erases hidden notes too.
- Typing a digit, Backspace or a technique with nothing selected does nothing, and the status line says to select a position.
- When the signature or a measure removal makes the selected position disappear, the selection moves to the last position of the staff on the same string.
- A user can read and edit only their own exercise's tablature; another user's exercise gives the same not-found outcome as other exercise data.
- Template exercises have no tablature and Standard tuning; they are not edited by this feature.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Every exercise MUST have one tablature (time signature, measure count, notes), blank by default with 2 measures of 4/4; the exercise "has tablature" only when at least one note is saved. Tablature MUST be independent of video, audio and fretboard.
- **FR-002**: The editor MUST always show the tablature section as a six-string staff divided into measures with the beat count above (4/4: 1–4 on positions 1, 5, 9, 13; 3/4: 1–3 on 1, 5, 9; 6/8: 1–6 on odd positions).
- **FR-003**: Users MUST be able to choose 4/4 (16 positions per measure), 3/4 or 6/8 (12 positions).
- **FR-004**: Users MUST be able to choose the exercise tuning: Standard (e B G D A E), Drop D (e B G D A D) or Half-step down (e♭ B♭ G♭ D♭ A♭ E♭), listed from string 1 at the top; string names on the staff MUST follow it, and the tuning MUST be stored on the exercise (default Standard) for use by its fretboard.
- **FR-005**: Users MUST be able to select a position by choosing a string and a point in the measure; the position MUST be highlighted and described in text (string, measure, position, fret or "empty", technique).
- **FR-006**: Users MUST be able to enter a fret from 0 to 24 with the physical keyboard or an on-screen number pad, with the two-digit sequence rule in Clarifications (no time-out); values above 24 MUST NOT be stored.
- **FR-007**: Arrow keys MUST move the selection between staff positions (across measures and lines) and strings, stopping at the edges; Backspace and Delete MUST erase the selected note.
- **FR-008**: Users MUST be able to mark one of hammer-on, pull-off, slide, bend or vibrato on a fretted note (marking again removes it, another replaces it), and toggle a position muted, shown as "x"; techniques MUST be unavailable on empty or muted positions.
- **FR-009**: Users MUST be able to add a measure at the end and remove the last measure (minimum 1, maximum 16), and "Clear" MUST erase all notes while keeping measures, signature and tuning.
- **FR-010**: Each staff line MUST hold two measures at every width, and the staff MUST scroll horizontally inside its container on narrow screens without making the page scroll horizontally.
- **FR-011**: Notes MUST be placed by string and staff position, so a time-signature change keeps the measure count and reflows notes across measures. When a change would leave notes past the last measure, the system MUST warn first with the count and allow cancelling; those notes MUST be hidden, reappear if they fit again before Save, and be discarded on Save.
- **FR-012**: Changing the tuning on a tablature with notes MUST warn that the sounding notes change and allow cancelling; it MUST keep fret numbers and change only string names.
- **FR-013**: The practice session MUST show the tablature read-only (time signature, tuning, string names, count, frets, muted marks, techniques) when the block's exercise has tablature, as an image with a text description for assistive technology, and it MUST remain visible offline once the session has loaded.
- **FR-014**: Copying an exercise as part of a plan copy MUST carry its tuning and full tablature, and the copy MUST be independent of the original.
- **FR-015**: Under keyboard-only navigation each position MUST announce string, measure, position and content.
- **FR-016**: Tablature and tuning MUST be saved only through the exercise editor's explicit Save, all or nothing with the exercise, following its unsaved-changes, stale-tab and failure behavior; the server MUST validate every value (signature, tuning, measure count 1–16, string 1–6, staff position within measures × positions per measure, at most one note per string and position, fret 0–24 or muted, technique only on a fretted note) regardless of the client and refuse the whole save on any invalid value.
- **FR-017**: A user MUST only read and change tablature of their own exercises.
- **FR-018**: There MUST be no rhythmic notation and no audio playback.
- **FR-019**: All interface text MUST be available in Portuguese and English, and no information MUST depend on color alone.

### Key Entities

- **Tablature**: One per exercise; holds time signature (4/4, 3/4, 6/8), number of measures (1–16, default 2) and a list of notes. Counts as material only when it has at least one note.
- **Note**: One per string per staff position; has string (1–6), staff position (1 to measures × positions per measure; measure and position-in-measure are derived from the signature), either a fret (0–24) or muted, and at most one technique (only when fretted).
- **Exercise tuning**: Standard, Drop D or Half-step down (default Standard); a property of the exercise shared by tablature and fretboard.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user can enter an 8-note measure using only the keyboard in under 2 minutes.
- **SC-002**: 100% of invalid values (fret above 24, staff position outside the measures, more than 16 or fewer than 1 measures, two notes on one string and position, technique on a muted note, unknown signature or tuning) are refused with nothing stored.
- **SC-003**: A signature change never hides notes without a prior warning, and a tuning change on a tablature with notes never applies without a prior warning.
- **SC-004**: Edits appear on the staff within 100 ms of the keystroke or click.
- **SC-005**: The read-only tablature is shown in practice for 100% of blocks whose exercise has tablature, including after the connection is lost, and for 0% of blocks whose exercise has none.
- **SC-006**: Every position is announced with string, measure, position and content when navigated by keyboard, and every function available by pointer is available by keyboard.
- **SC-007**: At 320 points wide there is no page-level horizontal overflow, and a 16-measure tablature stays fully reachable by scrolling the staff.
- **SC-008**: A copied tablature is identical to the original in 100% of copies and editing the copy never changes the original.

## Assumptions

- Prerequisites exist: exercise library (editor and save) and daily session (material section); plan copy exists but copies only template exercises, which have no tablature; publications arrive in a later wave.
- The fretboard features (003-exercise-material/002 to 004) are out of scope; this feature only stores and exposes the exercise tuning.
- Frets accepted are 0–24 (A-21); the maximum of 16 measures follows the design prototype and answers Q-4 for tablature.
- Staff cells are exempt from the 44-point touch target rule because of the keyboard alternative (Principle V); cells are 32 high in the editor (design 13.5).
- The staff follows design 13 (structure, note, selection, editor controls, accessibility); any deviation is documented in `docs/system-design/` with its states (Principle VIII).
- Tablature content is untrusted only in the sense of validation; it contains no free text.
