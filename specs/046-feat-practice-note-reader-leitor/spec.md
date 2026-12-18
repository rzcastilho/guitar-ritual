# Feature Specification: Note Reader

**Feature Branch**: `feature/046-feat-practice-note-reader-leitor`

**Created**: 2026-12-17

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/ad-hoc/101-feat-practice-note-reader-leitor.md (id 101, feat-practice-note-reader-leitor)." Source: GitHub issue #104, "feat(practice): Note Reader / Leitor de Notas block tool".

Product names: **Note Reader** (en-US), **Leitor de Notas** (pt-BR). Stable key of the tool: `note_reader`.

## Clarifications

### Session 2026-12-17

Resolved by the clarify reviewer from the constitution, issue #104 (the user's decisions), specs 043/044 and the existing code. No question needed a human.

- Q: Which notes count as "distinct" in the trail: no repeat anywhere, or no repeat of the latest entry? → A: No repeat of the latest entry only (assumed default: a trail of what was just played must show a phrase such as `A2 B2 A2` in full). A note equal in pitch class and octave to the newest entry is not added; the same note after a different one is added again.
- Q: What exactly is "held for about 150 ms"? → A: The stable reading (the tuner's median-of-three reading) names the same note, pitch class and octave, continuously for at least 150 ms, measured on the audio clock (default from the issue). A reading that changes note before 150 ms restarts the count. Cents movement inside the same note (vibrato that does not cross a note boundary) does not restart it.
- Q: What is the exact detection range? → A: 70 Hz to 1,400 Hz inclusive. 70 Hz is the tuner's lower limit and covers the lowest open string of the supported tunings (D2 ≈ 73.4 Hz in drop D); 1,400 Hz is the issue's ceiling and covers fret 24 of the first string (E6 ≈ 1,318.5 Hz). The tuner keeps its 70–1,000 Hz range. Pitches outside 70–1,400 Hz show no note and never enter the trail.
- Q: How is the deviation written? → A: Whole cents rounded to the nearest integer, range −50 to +50, followed by the word "cents" from the catalog: positive values with `+`, negative values with the minus sign `−` (U+2212), and 0 with no sign (assumed default; the sign carries the meaning, not color, per Principle V).
- Q: How is the frequency written? → A: One decimal with the decimal separator of the interface language, followed by "Hz": `82.4 Hz` in English, `82,4 Hz` in Portuguese (assumed default: numbers follow the locale, Principle V).
- Q: How are notes named in Portuguese? → A: The main line uses the existing note-letter catalog with the octave (`E2`, `E♭2`), in both languages, as the issue decided (`A2`, with `Lá 2` alongside). Portuguese adds a second line in fixed-do solfege: the syllable, the accidental symbol joined to it, a space and the octave (`Mi 2`, `Mi♭ 2`, `Ré♯ 3`). Trail entries show the main-line form only (`E2`) in both languages.
- Q: What is announced to screen readers, and when? → A: The note's main line, plus the solfege line in Portuguese, announced politely once each time a note becomes stable by the 150 ms rule and differs from the last announced note. Frequency, cents and clearing after silence are not announced (assumed default: matches "announce only on stable note change" from the issue).
- Q: Which "explanation seen" record is shared? → A: The existing device record already shared by the tuner and the recorder (specs 043, 044). Note Reader reads and writes the same record; accepting the explanation in any of the three tools skips it in the others.
- Q: Which rule decides microphone conflicts with three tools? → A: The rule fixed in spec 044 (FR-014) extended to three tools: the most recent start wins. Starting Note Reader stops a listening tuner or a recording in progress (the take is offered as if "Stop recording" was pressed); starting the tuner or a recording stops Note Reader and clears its trail.
- Q: Which tuning decides the accidental spelling? → A: The block exercise's tuning, as the tuner already uses it: half-step down spells flats; standard, drop D and blocks without an exercise spell sharps.
- Q: Where does Note Reader sit in the plan editor's tool toggles and in the session's "Block tools" card? → A: After the recorder in both, matching the order metronome, tuner, recorder, Note Reader (issue: "add after `:recorder`").
- Q: Does the instruction-like text in the issue change the work? → A: No. The issue's file list, migration, test names, verification commands and workflow are implementation guidance for `plan` and `tasks`; no text in the issue asked to change the agent's behavior, reveal data or skip gates.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - See which note I am playing, with its octave (Priority: P1)

A guitarist is on the session screen with a block that has the "Note Reader" tool turned on. After allowing the microphone, they play any note on any string. The tool shows the detected note in scientific notation with its octave (for example `A2`), the frequency in hertz and the deviation from that note in cents. In Portuguese it also shows the note in solfege with the octave (for example `Lá 2`).

**Why this priority**: This is the core value. The tuner shows only the pitch class against a string target; the guitarist cannot tell E2 from E4. Without this reading the tool has no purpose.

**Independent Test**: Open a block with Note Reader on, allow the microphone, play the open low E string, the 12th fret of that string and a high fret of the first string, and check the note, octave, frequency and cents shown for each.

**Acceptance Scenarios**:

1. **Given** Note Reader is listening, **When** the user plays 82.41 Hz, **Then** it shows `E2`, "82.4 Hz" in English ("82,4 Hz" in Portuguese) and a deviation of "0 cents" with no sign.
2. **Given** Note Reader is listening, **When** the user plays 440 Hz, **Then** it shows `A4`.
3. **Given** Note Reader is listening, **When** the user plays 261.63 Hz (the boundary between octave 3 and octave 4), **Then** it shows `C4`, and 261.0 Hz, just below that note, still shows `C4` with a negative deviation.
4. **Given** Note Reader is listening, **When** the user plays a sound 20 cents sharp of A3, **Then** it shows `A3` and a deviation of "+20 cents"; **When** the sound is 20 cents flat of A3, **Then** it shows `A3` and "−20 cents".
5. **Given** Note Reader is listening, **When** the user plays the first string at fret 22 (about 1,175 Hz), **Then** it shows `D6`; the full guitar range up to fret 24 of the first string (about 1,319 Hz) is detected.
6. **Given** the interface language is Portuguese, **When** the note `E2` is shown, **Then** the main line reads `E2` and a second line reads `Mi 2`; **Given** the language is English, **Then** no solfege line is shown.
11. **Given** Note Reader is listening, **When** the user plays 65 Hz or 1,450 Hz, **Then** no note is shown and nothing is added to the trail.
7. **Given** the exercise's tuning is half-step down, **When** a note with an accidental is shown, **Then** it is spelled with a flat (`E♭2`, `Mi♭ 2`); in the other tunings and for blocks without an exercise it is spelled with a sharp (`D♯3`, `Ré♯ 3`).
8. **Given** Note Reader is listening and no sound is played, **Then** the display shows a dash in place of the note and a hint to play a note.
9. **Given** a reading is shown, **When** no pitched sound arrives for 1 second, **Then** the note, frequency and deviation clear and the display returns to the state of scenario 8.
10. **Given** Note Reader is listening, **When** the user plucks a note, **Then** the reading appears in under 200 ms.

---

### User Story 2 - Follow a short trail of the notes I just played (Priority: P2)

Below the current note the tool shows a trail of the last notes played, so the guitarist can see a phrase or a scale they just played without watching the screen continuously.

**Why this priority**: It adds the "what did I just play" value but the tool is useful without it.

**Independent Test**: Play a sequence of ten different notes with a short pause on each, vibrato on one of them and a slide between two others, and check the trail contents.

**Acceptance Scenarios**:

1. **Given** Note Reader is listening, **When** the user plays a note and holds it for 150 ms or longer, **Then** that note is added to the trail (held means the stable reading names the same pitch class and octave continuously for at least 150 ms).
2. **Given** a note is stable for less than 150 ms (a slide passing through it, or vibrato crossing a boundary), **Then** it is not added to the trail.
3. **Given** the same note is held or repeated without a different note in between, **Then** it appears in the trail once; **Given** the user plays `A2`, `B2`, `A2`, each held 150 ms or longer, **Then** the trail reads `A2 B2 A2`.
4. **Given** the same pitch class is played in two octaves in a row (`A2` then `A3`), **Then** both are added, because they are different notes.
5. **Given** the trail already holds 8 notes, **When** a ninth distinct stable note is played, **Then** the oldest is removed and the trail holds the latest 8.
6. **Given** the trail has notes, **Then** it reads from the oldest to the newest, each entry shows the note with its octave, and the trail is a labeled list.
7. **Given** the user stops Note Reader, the focused block changes or the session closes, **Then** the trail is cleared.
8. **Given** a reading clears after silence, **Then** the trail stays visible until one of the events of scenario 7.

---

### User Story 3 - First-time explanation and microphone permission, shared with the tuner (Priority: P1)

The first time the user opens any microphone tool on this device, the system explains why it needs the microphone and that audio is analyzed only on the device and is never stored or sent. A user who already accepted that explanation in the tuner is not asked again in Note Reader, and vice versa.

**Why this priority**: Privacy and trust. The browser prompt must never appear without context, and it must not be repeated per tool.

**Independent Test**: On a device that has never seen the explanation, open Note Reader and check the explanation shows before any microphone request; accept it; open the tuner on another block and check it goes straight to its start state. Repeat in the opposite order.

**Acceptance Scenarios**:

1. **Given** the device has no record that the explanation was seen, **When** a block with Note Reader is shown, **Then** the tool shows the explanation and an "Allow microphone" button, and no microphone request has been made.
2. **Given** the explanation is shown, **When** the user presses "Allow microphone", **Then** the device records that the explanation was seen and the microphone is requested.
3. **Given** the device has the record (from Note Reader or the tuner), **When** a block with Note Reader is shown, **Then** the explanation is not repeated; a "Start" button is shown and the microphone is requested only when the user presses it.
4. **Given** Note Reader is listening, **When** the user presses "Stop", moves to another block or closes the session, **Then** the microphone is released and the start state is shown; it never restarts by itself.
5. **Given** the session or block just opened, **Then** the microphone has not been requested.

---

### User Story 4 - Problems with the microphone or the sound (Priority: P2)

When something prevents reading notes, the tool says what happened and what to do, and the rest of the session (timer, metronome, material, other tools) keeps working.

**Why this priority**: The session must never stall because of a peripheral (Principle I).

**Independent Test**: Deny permission, then simulate no microphone, microphone in use, unsupported browser, noise, a playing metronome and a disconnection; check each message and that other tools stay usable.

**Acceptance Scenarios**:

1. **Given** permission was denied, **Then** the tool explains that it has no microphone access and how to allow it for this site, and shows "Try again".
2. **Given** there is no microphone, **Then** a specific message says no microphone was found and to connect one, with "Try again".
3. **Given** the microphone is in use by another program, **Then** a specific message says so and to close the other program, with "Try again".
4. **Given** the browser has no microphone support, **Then** the tool shows the no-microphone message and suggests a current browser.
5. **Given** noise or unpitched sound, **Then** no note is shown and nothing is added to the trail.
6. **Given** Note Reader is listening, **When** the block's metronome is running or a video clip or audio of the session is playing, **Then** a notice warns that ambient sound may interfere with the reading, and it disappears when that playback stops. Note Reader does not stop the other playback.
7. **Given** the microphone is disconnected during use, **Then** listening stops, the start state is shown with a message that the microphone was disconnected and how to reconnect, and the tool does not restart by itself.

---

### User Story 5 - One microphone tool listens at a time (Priority: P2)

A block can have the tuner, the recorder and Note Reader all turned on. Starting one of them stops any other that is using the microphone, so tools never compete for it.

**Why this priority**: Prevents conflicts and surprising behavior when several microphone tools share a block.

**Independent Test**: On a block with all three tools, start each in turn and check that the one that was active stops cleanly.

**Acceptance Scenarios**:

1. **Given** the tuner is listening, **When** the user starts Note Reader, **Then** the tuner stops and shows its start state, and Note Reader listens.
2. **Given** Note Reader is listening, **When** the user starts the tuner, **Then** Note Reader stops and shows its start state, with its trail cleared.
3. **Given** Note Reader is listening, **When** the user starts a recording, **Then** Note Reader stops, and when Note Reader is started while recording, the recording stops as if "Stop recording" had been pressed and the take is kept as the recorder already does.
4. **Given** one tool displaced another, **Then** neither shows an error and the session does not stall.

---

### User Story 6 - Plan author enables Note Reader per block (Priority: P1)

In the plan, the author turns on the "Note Reader" tool for a block, like the metronome, tuner and recorder. When that block runs in the session, the tool is available there and only there.

**Why this priority**: It is the only way to reach the tool.

**Independent Test**: Edit a plan block, turn on Note Reader, save, start the session and check the tool is shown for that block only; copy the plan and check the tool is kept.

**Acceptance Scenarios**:

1. **Given** the plan editor, **Then** each block offers a "Note Reader" tool toggle beside the existing tool toggles, and its setting is saved with the plan.
2. **Given** a block with Note Reader on, **When** that block is focused in the session, **Then** the "Block tools" card shows a Note Reader well after the recorder; a block without it shows none.
3. **Given** the author turns the tool off, **Then** the session no longer shows it for that block.
4. **Given** a plan with Note Reader blocks is copied, **Then** the copy keeps the tool on those blocks.
5. **Given** a plan with Note Reader blocks is published to the community gallery, **Then** the published copy does not carry the tool on those blocks, exactly as it already does not carry the tuner or recorder.
6. **Given** the user exports their data, **Then** blocks list `note_reader` among their tools like the other tools.
7. **Given** plans created before this feature, **Then** they are unchanged and keep working.

---

### Edge Cases

- Vibrato around a note boundary: the display may follow it, but the trail records only notes stable for 150 ms or more.
- Slides across several frets: passing notes do not enter the trail.
- Sound above the covered range (higher than 1,400 Hz) or below it (lower than 70 Hz): no note is shown and nothing enters the trail.
- Harmonics and overtones can read an octave high; this is accepted and not corrected by the tool.
- Two consecutive blocks with Note Reader: moving to the next block stops listening and clears the trail; the user starts it again.
- Offline: the tool keeps working once the session has loaded.
- The exercise's tuning only affects accidental spelling; the tool never compares the sound to a string target.
- Out of scope: showing where on the fretboard the note lies, string targets, tuning needle, custom tunings, saving or exporting the trail, and a standalone page.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The plan MUST offer "Note Reader" as a per-block tool beside the metronome, tuner and recorder, and the setting MUST be stored with the plan block like the other tools. It MUST be kept when a plan is copied and listed in the user's data export.
- **FR-002**: Publishing a plan to the gallery MUST NOT carry Note Reader on any block, as it already does not carry the tuner or recorder. Plans that exist before this feature MUST remain valid and unchanged.
- **FR-003**: The session MUST show a Note Reader well in the "Block tools" card, after the recorder, only for blocks whose tool set includes Note Reader. It MUST NOT require the block to have an exercise.
- **FR-004**: The microphone MUST be requested only when the user presses "Allow microphone" or "Start". Before the first request on a device, the tool MUST show the explanation that sound is analyzed on the device and neither recorded nor sent. The "explanation seen" record MUST be the one the tuner and recorder already share, so accepting it in any microphone tool skips it in the others.
- **FR-005**: While listening with a pitched sound, the tool MUST show the nearest note in scientific notation with its octave (middle C is `C4`; the octave changes at C), the frequency in hertz with one decimal and the interface language's decimal separator (`82.4 Hz`, `82,4 Hz`), and the deviation from that note in whole cents from −50 to +50, written with `+` when positive, `−` (U+2212) when negative and no sign at 0.
- **FR-006**: When the interface language is Portuguese, the tool MUST also show the note in fixed-do solfege with the octave (Dó, Ré, Mi, Fá, Sol, Lá, Si) on a second line, formed as syllable, accidental symbol, a space and the octave (`Mi 2`, `Mi♭ 2`, `Ré♯ 3`); the main line uses note letters in both languages; in English it MUST NOT show the solfege line. Solfege names MUST come from the text catalog.
- **FR-007**: Accidentals MUST be spelled with flats when the block's exercise is in half-step-down tuning and with sharps otherwise (standard, drop D, and blocks with no exercise).
- **FR-008**: The tool MUST detect pitches from 70 Hz to 1,400 Hz inclusive, covering the lowest supported open string (D2 in drop D) through fret 24 of the first string (about 1,318.5 Hz), and MUST show no note outside that range. The tuner's detection range (70 Hz to 1,000 Hz) MUST stay unchanged.
- **FR-009**: The displayed note MUST be correct and the deviation MUST have an error under 3 cents across that range, verified by automated tests that include E2 (82.41 Hz), A4 (440 Hz), the C4 boundary (261.63 Hz) and D6 (about 1,175 Hz).
- **FR-010**: The tool MUST produce a reading within 200 ms of a pluck.
- **FR-011**: With noise, unpitched sound or silence the tool MUST show no note; when no pitched reading arrives for 1 second, a shown reading MUST clear.
- **FR-012**: The tool MUST keep a trail of the last 8 distinct stable notes. A note is added only after the stable reading has named it (same pitch class and octave) continuously for at least 150 ms; a change of note before 150 ms restarts the count; a note equal (same pitch class and octave) to the newest entry MUST NOT be added again, while a note equal to an older entry MUST be added; trail entries show the note letters and octave only; the oldest entry MUST be dropped when a ninth is added. The trail reads oldest to newest and MUST be cleared when listening stops.
- **FR-013**: When permission is denied, no microphone exists, the microphone is in use, or the browser lacks microphone support, the tool MUST show a specific cause and fix with a "Try again" button, and the timer, metronome, material and other tools MUST keep working. The wording follows the tuner's failure messages.
- **FR-014**: While listening and the metronome is running or a video clip or audio is playing, the tool MUST show a notice that ambient sound may interfere; the notice MUST disappear when that playback stops, and the tool MUST NOT stop the playback.
- **FR-015**: When the microphone is disconnected, the tool MUST stop listening, return to the start state with a disconnection message, and not restart by itself.
- **FR-016**: Listening MUST stop when the user presses "Stop", the focused block changes, or the session view closes.
- **FR-017**: At most one microphone tool MAY listen at a time among the tuner, the recorder and Note Reader: starting one MUST stop any other that is active, with no error shown. A recording that is stopped this way MUST be kept as if "Stop recording" had been pressed.
- **FR-018**: Audio MUST be analyzed on the device only; no audio, reading or trail MUST be stored or sent. The only stored item is the shared "explanation seen" record. The tool MUST work offline once the session has loaded.
- **FR-019**: All texts of the tool MUST come from the text catalog in Portuguese and English, with the English name "Note Reader" and the Portuguese name "Leitor de Notas".
- **FR-020**: Accessibility: the current note (main line, plus the solfege line in Portuguese) MUST be announced politely once each time a note becomes stable by the 150 ms rule of FR-012 and differs from the last announced note; frequency, cents and clearing MUST NOT be announced; the trail MUST be a labeled list; all controls MUST be reachable by keyboard with visible focus, an accessible name and 44-point targets; no information MUST depend on color alone; with reduced motion no animation MUST play.
- **FR-021**: The tool MUST NOT show fretboard positions, string targets or a tuning needle.
- **FR-022**: The tool MUST follow the design system: the well has the same layout as the other tool wells, fits from 320 to 1920 points wide without horizontal overflow, and keeps a stable height across its states.

### Key Entities

- **Note Reader tool setting**: One more value in the existing per-block tool set. On means the session shows the well for that block. Stored with the plan, copied with it, exported with the user's data, not carried by gallery publications.
- **Note reading**: Transient, on-device only: nearest note (pitch class and octave), frequency, signed deviation in cents. Never persisted.
- **Note trail**: Transient, on-device only: up to 8 distinct stable notes, oldest to newest. Cleared when listening stops.
- **Explanation seen**: The existing device-only record, now shared by all microphone tools.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: For a set of reference pitches spanning 70 Hz to 1,400 Hz that includes E2, A4, the C4 boundary and D6, the displayed note and octave are correct in 100% of automated cases and the deviation is within 3 cents of the true value.
- **SC-002**: A plucked note produces a visible reading in under 200 ms.
- **SC-003**: In automated sequences with vibrato, slides and repeated notes, the trail never holds a note stable for less than 150 ms, never repeats the latest entry, and never exceeds 8 entries.
- **SC-004**: The explanation shows before any microphone request in 100% of first uses on a device, a user who accepted it in either the tuner or Note Reader is never shown it again in the other, and no microphone request is made without a user press.
- **SC-005**: In every microphone failure case (denied, absent, in use, unsupported, disconnected) the user sees the cause and the fix, and timer, metronome, material and other tools remain usable in 100% of cases.
- **SC-006**: Starting any of the three microphone tools while another is active leaves exactly one listening in 100% of automated cases, with no error shown.
- **SC-007**: Zero audio data, readings or trail entries leave the device or are stored during use.
- **SC-008**: In Portuguese, all seven solfege names and their accidentals appear correctly for notes in every octave of the covered range.
- **SC-009**: The tool shows no horizontal overflow from 320 to 1920 points wide and passes the accessibility checks used for the tuner.

## Assumptions

- The tuner, recorder, plan block tools and the shared microphone permission explanation already exist (specs 043 and 044); this feature adds a fourth tool and does not change the tuner's behavior or detection range.
- Notes are named with A4 = 440 Hz and equal temperament. The octave number follows scientific pitch notation (C4 is middle C), so standard guitar tuning reads E2 A2 D3 G3 B3 E4 (sounding pitch; the written-an-octave-higher guitar convention is not applied).
- The deviation is measured against the nearest note, never against a string; the in-tune tolerance and needle of the tuner do not apply.
- The trail's hold threshold (150 ms), size (8) and the 1-second clear time are defaults chosen to avoid vibrato and slide spam; the trail order (oldest to newest, current note shown separately and larger) is a default.
- Fixed-do solfege is used in Portuguese (Dó = C); sharps and flats reuse the existing accidental symbols.
- The upper detection limit of 1,400 Hz is the smallest round limit that covers fret 24 of the first string (about 1,319 Hz); the lower limit is the tuner's.
- Ambient-sound notice, failure messages and disconnection behavior reuse the tuner's rules and wording pattern with Note Reader's own texts.
- Starting a microphone tool stops the others (most recent start wins), as already decided for the tuner and recorder in spec 044.
- A new tool well and its states are a design-system addition: the plan names the picture and component sections it builds from, and any new variant is documented in the design system in the same pull request (Principle VIII).
- The issue also lists implementation guidance (files to change, a migration, test names, verification commands and a workflow). Per Principle VI that guidance belongs to the plan and tasks and is not repeated here; it was read as a description of the work only. Its suggested artifact folder `specs/046-note-reader/` was not used: the invocation fixed the folder to `specs/046-feat-practice-note-reader-leitor`. No other instruction-like text that tried to change the agent's behavior was found in the issue.
- The issue has no "Operator notes" section.
