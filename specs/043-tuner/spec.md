# Feature Specification: Tuner

**Feature Branch**: `feature/043-tuner`

**Created**: 2026-12-14

**Status**: Clarified

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/007-microphone-tools/001-tuner.md (id 001, tuner)."

## Clarifications

### Session 2026-12-14

Resolutions are marked **[source]** when derived from an authoritative source and **[default]**
when no source settles the point and the conventional choice was taken.

- Q: Does this feature add the plan's "Tuner" toggle or a new stored field? → A: No. The block's
  tool set already stores and lets the user set `tuner` (plan block tool chips, `03-domain-components.md`
  §27/§29; data model "Tools" set). This feature only makes the session show the tuner well for
  blocks whose tools include the tuner. No data model change and no new server data. **[source:
  existing code and `04-data-model.md` Block.Tools]**
- Q: Where does the tuner appear and in what order? → A: As a well in the "Block tools" card of
  the session, in the fixed order metronome, tuner, recorder, beside the other tools with no tabs;
  it keeps the same height in all its states. **[source: `03-domain-components.md` §9, §27]**
- Q: Which states and texts does the tuner have? → A: The six states of `03-domain-components.md`
  §9 (before permission; denied or missing; listening with no note; flat; in tune; sharp), with
  the texts of the `tuner.*` keys in the strings catalog, plus the states added below (start
  without explanation, in use by another program, disconnected, unsupported browser). Every new
  text is a catalog key in Portuguese and English. **[source: design system; Principle V]**
- Q: Is the deviation shown against the nearest note or against the chosen string? → A: Both
  modes exist. When no string is chosen (the initial state each time the tuner opens), the
  tuner is chromatic: it shows the nearest note and the deviation from it. When the user chooses a
  string chip, the reference becomes that string's open pitch in the exercise's tuning; pressing
  the chosen chip again clears the choice and returns to chromatic mode. In string mode the large
  note still shows the detected nearest note, while needle, cents and status measure against the
  chosen string. **[default: satisfies FR-11.2 "nearest note" and FR-11.3 "chosen string" without
  adding a control the design does not have; client-only and trivially changed later]**
- Q: Is the string reference a pitch class or an exact pitch? → A: The exact open-string pitch
  including octave (e.g. standard 6th string = E2, 82.41 Hz). **[default: conventional guitar-tuner
  behavior; playing E4 against the 6th string reads as 2,400 cents sharp, clamped on the dial]**
- Q: What are the target pitches? → A: With A4 = 440 Hz, strings 6 → 1: Standard E2 A2 D3 G3 B3 E4;
  Drop D D2 A2 D3 G3 B3 E4; Half-step down E♭2 A♭2 D♭3 G♭3 B♭3 E♭4. **[source: breakdown prompt,
  FR-11.4, music-theory module tunings]**
- Q: How are notes spelled? → A: In half-step down, accidentals are spelled as flats (E♭, A♭, D♭,
  G♭, B♭), matching the string names of that tuning; in standard and Drop D, as sharps. The note
  is shown without an octave number. **[default: consistent with the existing tuning string names]**
- Q: What counts as "in tune"? → A: The deviation, rounded to the nearest whole cent, is between
  −5 and +5 inclusive. Below −5 is flat ("N cents flat · tighten the string"), above +5 is sharp
  ("N cents sharp · loosen the string"), where N is the absolute rounded deviation.
  **[source: `03-domain-components.md` §9 rules]**
- Q: What is the dial range? → A: ±50 cents. A deviation beyond that pins the needle at the
  corresponding edge, and the status line still states the full amount. **[source: §9 "spans 50
  cents"; clamping is the default]**
- Q: How are the frequency and cents formatted? → A: Frequency in hertz with one decimal and
  tabular figures ("82.4 Hz"); cents as whole numbers. The frequency is a new data format and gets
  exactly one client formatter. **[source: catalog `tuner.frequency`; Principle VIII rule 3]**
- Q: Which pitch range is detected? → A: 70 Hz to 1,000 Hz (covers D2, the lowest supported open
  string, through high frets of the 1st string). Sound outside it, or without a defined pitch,
  shows no note. **[default: smallest range that covers all supported strings]**
- Q: How are accuracy (under 3 cents) and latency (under 200 ms) verified? → A: Accuracy by
  automated client tests that feed synthesized plucked-string signals to the pitch detector at
  each of the 18 target pitches and at −25, −10, +10, +25 cents around each, asserting the error is
  under 3 cents. Latency by an automated test that the detector produces a reading from no more
  than 200 ms of audio after onset, plus a real-device measurement listed under pre-merge manual
  verification. **[source: Principle III, Development Workflow]**
- Q: How is "noise or unpitched sound" decided and tested? → A: A sound counts as pitched only when
  the detector's confidence passes a threshold fixed in the plan; otherwise state 3 ("Play one
  string at a time", no note). Automated tests feed white noise, pink noise and percussive clicks
  and require no note in at least 95% of analysis windows. Silence (input below a level threshold)
  also shows state 3. **[default; SC-006]**
- Q: What happens when the sound decays? → A: When no pitched reading arrives for 1 second, the
  note, frequency and needle clear and the tuner returns to state 3. **[default: conventional hold
  time; prevents freezing on the last note]**
- Q: When is the explanation shown and when is the microphone opened? → A: The microphone is
  opened only when the user presses a button in the tuner, never when the session or block opens.
  If this device has no record of the explanation having been seen, the tuner shows state 1
  (explanation + "Allow microphone"). Pressing it records "explanation seen" on this device, then
  requests the microphone. When the record exists, the tuner shows a compact start state with a
  primary "Start tuner" button and no explanation paragraph. **[source: §9 rules "requested only
  when the user presses"; device storage per Assumptions; compact start state is the default]**
- Q: When does listening stop? → A: When the user presses "Stop tuner" (shown while listening),
  when the focused block changes, when the session view closes, or when the microphone is
  disconnected. A stopped tuner shows the start state again; it never restarts by itself.
  **[default: microphone open only while the user is tuning — privacy-first, Principle IV]**
- Q: Which failures are distinguished? → A: Four, each with cause and fix in words and a "Try
  again" outline button: permission denied (how to allow the microphone for this site in the
  browser); no microphone found (connect one); microphone in use by another program (close the
  other program); browser without microphone support (treated as no microphone, suggests a
  current browser). Disconnection during use stops listening and shows the start state with the
  message "The microphone was disconnected" and how to reconnect. **[source: EC-6.1–6.3, INT-4;
  texts default]**
- Q: What triggers the ambient-sound warning? → A: While the tuner is listening and the block's
  metronome is running or any exercise media of the session (video clip or audio player) is
  playing, a notice says that ambient sound may interfere with the reading. It disappears when
  that playback stops. The tuner does not stop the other playback. **[source: EC-6.5; inclusion of
  the audio player is the default, since it also produces sound]**
- Q: Does the tuner send or store anything? → A: No audio, reading or tuner event is sent to the
  server or stored; the only stored item is the "explanation seen" flag on the device. The tuner
  works offline once the session has loaded. **[source: Principles I, II, IV; INT-4]**
- Q: Accessibility rules? → A: The status line is announced politely and always states direction,
  amount and action in words; string chips expose their selected state and are named "String
  {number}, {note}"; all controls are reachable by keyboard with 44-point targets; with reduced
  motion the needle jumps instead of gliding. **[source: Principle V; §9 rules; 04-patterns §4.5]**
- Q: What does the help line say? → A: It names the exercise's tuning ("Standard tuning",
  "Drop D tuning", "Half-step down tuning") followed by the existing instruction text.
  **[source: catalog `tuner.help`; parameterized by tuning as default]**

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Tune a string with live feedback (Priority: P1)

A guitarist is on the session screen with a block that has the "Tuner" tool turned on. After allowing the microphone, they pluck a string and see the detected note, its frequency in hertz, and how far it is from the nearest note, shown with a needle that sits centered when the string is in tune and with the words "in tune" in text.

**Why this priority**: This is the core value: tuning the guitar without leaving the session.

**Independent Test**: Open a block with the tuner on, allow the microphone, play each of the six strings of a guitar in standard tuning, and check that note, frequency, deviation, needle and text status are shown correctly.

**Acceptance Scenarios**:

1. **Given** the tuner is listening in chromatic mode (no string chosen), **When** the user plays 81.0 Hz, **Then** the tuner shows note E, "81.0 Hz", the needle left of center, and the status "30 cents flat · tighten the string".
2. **Given** the tuner is listening, **When** the sound is within ±5 cents (rounded) of the reference, **Then** the needle sits on the center, a check icon precedes the status "In tune", and the success color is used.
3. **Given** the tuner is listening, **When** the sound is more than 5 cents sharp, **Then** the needle sits right of center and the status reads "N cents sharp · loosen the string".
4. **Given** the tuner is listening, **When** the user plucks a string, **Then** the reading appears in under 200 ms.
5. **Given** the tuner is listening and no sound is being played, **Then** the dial has no needle, a dash replaces the note, and the status reads "Play one string at a time".
6. **Given** a reading is shown, **When** no pitched sound arrives for 1 second, **Then** the tuner returns to the no-note state of scenario 5.
7. **Given** the deviation is beyond ±50 cents, **Then** the needle is pinned at the corresponding dial edge and the status states the full amount.

---

### User Story 2 - First-time explanation and microphone permission (Priority: P1)

The first time the user opens the tuner, the system explains why it needs the microphone and that audio is analyzed only on the device and is never stored or sent. Only after the user continues does the browser ask for microphone access.

**Why this priority**: Privacy and trust; the browser's permission prompt must not appear without context.

**Independent Test**: As a user who has never opened the tuner on this device, open it and verify the explanation appears before any permission request.

**Acceptance Scenarios**:

1. **Given** this device has no record of the explanation, **When** a block with the tuner is shown, **Then** the tuner shows the microphone icon, the explanation that sound is analyzed on the device and neither recorded nor sent, and the "Allow microphone" button, and no microphone request has been made.
2. **Given** the explanation is shown, **When** the user presses "Allow microphone", **Then** the device records that the explanation was seen and the microphone is requested.
3. **Given** the device has the record, **When** a block with the tuner is shown, **Then** the explanation is not repeated; the tuner shows the "Start tuner" button, and the microphone is requested only when the user presses it.
4. **Given** the tuner is listening, **When** the user presses "Stop tuner" or moves to another block, **Then** the microphone is released and the start state is shown.

---

### User Story 3 - Choose the string and follow the exercise tuning (Priority: P2)

The user picks which string they are tuning. The tuner compares the sound against that string's target note, following the tuning of the block's exercise (standard, Drop D, or half-step down).

**Why this priority**: Makes tuning against a known target easy and correct for non-standard tunings.

**Independent Test**: With exercises in each of the three tunings, select each string and verify the displayed target note matches the tuning table in Clarifications.

**Acceptance Scenarios**:

1. **Given** the exercise is in Drop D, **When** the user picks the sixth string, **Then** the chip reads D and the reference is D2 (73.42 Hz), not E.
2. **Given** the exercise is in half-step down, **When** the user picks the first string, **Then** the reference is E♭4 (311.13 Hz).
3. **Given** a string is picked, **When** the user plays a sound, **Then** needle, cents and status are measured against that string's pitch, while the large note shows the detected nearest note.
4. **Given** a string is picked, **When** the user presses the same chip again, **Then** no string is chosen and the tuner returns to chromatic mode.
5. **Given** the user switches strings during a reading, **Then** the reference, needle and status update on the next reading.
6. **Given** the block has no exercise tuning, **Then** standard tuning is used.
7. **Given** any tuning, **Then** the six chips are shown from the sixth to the first string, each named "String {number}, {note}" and exposing whether it is selected.

---

### User Story 4 - Problems with the microphone or the sound (Priority: P2)

When something prevents tuning, the tuner says what happened and what to do, and the rest of the session (timer, metronome, material) keeps working.

**Why this priority**: The session must never stall because of a peripheral.

**Independent Test**: Deny permission, then simulate no microphone, microphone in use, unsupported browser, noise, metronome playing, and disconnection, checking each message and that other tools stay usable.

**Acceptance Scenarios**:

1. **Given** permission was denied, **When** the microphone request fails, **Then** the tuner explains that it has no microphone access and how to allow it for this site in the browser, shows "Try again", and timer, metronome and material keep working.
2. **Given** there is no microphone, **Then** a specific message says no microphone was found and to connect one, with "Try again", and the rest of the session works.
3. **Given** the microphone is in use by another program, **Then** a specific message says so and to close the other program, with "Try again".
4. **Given** the browser has no microphone support, **Then** the tuner shows the no-microphone message suggesting a current browser.
5. **Given** noise or unpitched sound, **Then** no note is shown and the status reads "Play one string at a time".
6. **Given** the tuner is listening, **When** the metronome is running or a video clip or audio is playing, **Then** a notice warns that ambient sound may interfere, and it disappears when that playback stops.
7. **Given** the microphone is disconnected during use, **Then** listening stops, the start state is shown with a message that the microphone was disconnected, and the tuner does not restart by itself.

---

### User Story 5 - Tuner available from the plan block's tools (Priority: P2)

In the plan, the user turns on the "Tuner" tool for a block (already possible), so the tuner is available when that block runs in the session.

**Why this priority**: It is how the tuner is reached in the session.

**Independent Test**: Edit a plan block, enable the Tuner tool, start the session, and verify the tuner well shows in that block only.

**Acceptance Scenarios**:

1. **Given** a block with the Tuner tool on, **When** that block is focused in the session, **Then** the "Block tools" card shows a Tuner well, after the metronome and before the recorder.
2. **Given** a block without the tool, **Then** no tuner well is shown.

---

### Edge Cases

- The microphone is already in use by another program: the tuner says so and how to free it (US4-3).
- The user switches strings mid-reading: the reference and deviation update on the next reading.
- Sound decays or stops: after 1 second without a pitched reading the display returns to the no-note state instead of freezing on the last note.
- Detected pitch is far from the picked string (e.g. playing the A string while the 6th is picked): the large note shows the detected note (A), and needle and status measure against the picked string, with the needle pinned at the edge beyond ±50 cents.
- Browser without microphone support: treated like "no microphone".
- Offline: the tuner keeps working once the session has loaded.
- Two consecutive blocks with the tuner: moving to the next block stops listening; the user starts it again.
- Out of scope: custom tunings and seven- or eight-string instruments.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The session MUST show the Tuner well, in the "Block tools" card after the metronome and before the recorder, only for blocks whose tool set includes the tuner. The existing plan toggle is reused; no new stored data is added.
- **FR-002**: The microphone MUST be requested only when the user presses "Allow microphone" or "Start tuner". Before the first request on a device, the tuner MUST show the explanation that the sound is analyzed on the device and neither recorded nor sent; after it has been seen on the device, the tuner MUST show "Start tuner" without the explanation.
- **FR-003**: While listening with a pitched sound, the tuner MUST show the detected nearest note (flats in half-step down, sharps otherwise, no octave), the frequency in hertz with one decimal, and the deviation in whole cents.
- **FR-004**: The tuner MUST show a needle on a dial spanning ±50 cents: centered when in tune, left when flat, right when sharp, pinned at the edge beyond ±50.
- **FR-005**: The tuner MUST state the reading in text: "In tune" with a check icon when the rounded deviation is within ±5 cents; otherwise "N cents flat · tighten the string" or "N cents sharp · loosen the string".
- **FR-006**: With no string chosen, the reference MUST be the nearest note. The user MUST be able to choose one of six string chips (sixth to first), making the reference that string's exact open pitch, and to clear the choice by pressing the chosen chip again.
- **FR-007**: String targets MUST follow the tuning of the block's exercise (standard when none), per the table in Clarifications, with A4 = 440 Hz; the help line MUST name that tuning.
- **FR-008**: The tuner MUST detect all six strings in all three supported tunings, within a detection range of 70 Hz to 1,000 Hz.
- **FR-009**: The deviation MUST be displayed with 1-cent resolution and an error under 3 cents, verified by automated tests at the 18 target pitches and at ±10 and ±25 cents around each.
- **FR-010**: The tuner MUST produce a reading within 200 ms of a pluck.
- **FR-011**: When permission is denied, no microphone exists, the microphone is in use, or the browser lacks microphone support, the tuner MUST show a specific cause and fix with a "Try again" button, and the timer, metronome and material MUST keep working.
- **FR-012**: With noise, unpitched sound or silence, the tuner MUST show no note and the status "Play one string at a time"; with no pitched reading for 1 second, a shown reading MUST clear.
- **FR-013**: While listening and the metronome is running or a video clip or audio is playing, the tuner MUST show a notice that ambient sound may interfere; the notice MUST disappear when that playback stops.
- **FR-014**: When the microphone is disconnected, the tuner MUST stop listening, return to the start state with a disconnection message, and not restart by itself.
- **FR-015**: Listening MUST stop when the user presses "Stop tuner", the focused block changes, or the session view closes.
- **FR-016**: Audio MUST be analyzed on the device only; no audio, reading or tuner event MUST be stored or sent. The only stored item is the "explanation seen" flag on the device. The tuner MUST work offline once the session has loaded.
- **FR-017**: All tuner texts MUST come from the text catalog in Portuguese and English; the status line MUST be announced politely; string chips MUST expose their selected state; with reduced motion, the needle MUST jump instead of gliding.
- **FR-018**: The tuner MUST NOT support custom tunings or instruments with more than six strings.

### Key Entities

- **Tuner tool setting**: Existing per-block tool set; the tuner is on when the set includes it. Unchanged by this feature.
- **Tuning**: The exercise's tuning (standard, Drop D, half-step down) giving the target pitch of each of the six strings.
- **Tuner reading**: Transient, on-device only: detected note, frequency, deviation in cents, reference (nearest note or chosen string), and state (start, before permission, listening/no note, flat, in tune, sharp, error). Never persisted.
- **Explanation seen**: A flag stored on the user's device recording that the first-time explanation was shown and accepted.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: For each of the 18 target pitches (six strings × three tunings) and at ±10 and ±25 cents around each, the displayed deviation is within 3 cents of the true value in automated tests.
- **SC-002**: A plucked string produces a visible reading in under 200 ms (automated detector test plus real-device measurement before merge).
- **SC-003**: The explanation is shown before any microphone request in 100% of first uses on a device, and no microphone request is ever made without a user press.
- **SC-004**: In every microphone failure case (denied, absent, in use, unsupported, disconnected), the user sees a message stating the cause and the fix, and timer, metronome and material remain usable in 100% of cases.
- **SC-005**: Zero audio data or tuner readings leave the device or are stored during tuning.
- **SC-006**: With white noise, pink noise and percussive clicks, no note is shown in at least 95% of analysis windows.

## Assumptions

- Audio analysis requires a browser with microphone support; others are treated as "no microphone".
- The in-tune tolerance is ±5 cents (rounded); it is a display threshold, separate from the 3-cent measurement accuracy.
- Tuner reference pitch is A4 = 440 Hz; half-step down tunes every string one semitone lower.
- The tuning of the exercise is already available from the tablature feature (prerequisite); blocks without an exercise use standard tuning.
- The plan's per-block Tuner toggle already exists; this feature builds only the session tuner.
- Prerequisites: daily session and exercise tablature/tuning are already delivered.
- "Having seen the explanation" is remembered on the user's device only, not on the account.
- Recorder is a separate feature and out of scope here.
