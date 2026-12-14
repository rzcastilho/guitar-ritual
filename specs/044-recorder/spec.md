# Feature Specification: Clip recorder

**Feature Branch**: `feature/044-recorder`

**Created**: 2026-12-14

**Status**: Clarified

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/007-microphone-tools/002-recorder.md (id 002, recorder)."

## Clarifications

### Session 2026-12-14

Resolutions are marked **[source]** when an authoritative source settles the point and
**[default]** when none does and the conventional choice was taken.

- Q: What is the maximum length of a recording (open question Q-8 / A-12)? → A: **2 minutes
  (2:00)**. The recording stops automatically when the elapsed time reaches 2:00. This replaces
  the draft's 5 minutes. The limit is a single client constant, and tests may shorten it.
  **[source: `03-domain-components.md` §10 "A take is at most 2 minutes", "of 2:00", state 5;
  Principle VIII binds screens to the design system]**
- Q: How are the elapsed time, the limit and durations written? → A: They use the "Media time"
  format of `04-patterns.md` §5.3 (minutes, colon, two-digit seconds) through the existing media-time
  formatter. While recording, the screen shows "0:42" in large type followed by "of 2:00". A
  6-point bar below fills in proportion to elapsed / 2:00. The review player shows "0:05 of 0:12".
  Take rows show the duration as "0:12". A take shorter than 1 second shows "0:00" and is still
  valid. **[source: §10 Parts; §5.3; Principle VIII rule 3]**
- Q: How are the date and time of a kept recording written? → A: In one line, in the interface
  language: a localized medium date, then a spaced middle dot, then a localized short time (en-US
  "Dec 14, 2026 · 7:42 PM"; pt-BR "14 de dez. de 2026 · 19:42"). This is a new data format. It gets
  exactly one client formatter and no server twin, because recordings never reach the server, and
  a row added to `04-patterns.md` §5.3 in the same pull request. **[default: conventional
  localized date-time; Principle VIII rule 3]**
- Q: Which states does the recorder well have? → A: The six states of `03-domain-components.md` §10
  (Ready, Recording, Listen and decide, With saved takes, Time limit reached, No space on the device).
  The recorder also adds these states: the explanation before the first use, the compact start, the
  four microphone errors (denied, missing, in use, unsupported), the disconnection notice and the
  ambient notice. They match the tuner's built states (§9 "Built variants and states (043)"). The
  well keeps one minimum height in every state, and every new state is documented in §10 in the same
  pull request. **[source: §9, §10; Principle VIII]**
- Q: Is the "explanation seen" flag shared with the tuner, and is the text the same? → A: Yes,
  the flag is shared. The recorder reads and writes the same device flag as the tuner
  (`fretmonk:tuner:explained`), so seeing the explanation in either tool hides it in both. The
  recorder shows its own explanation sentence, which says that recordings are kept only on this
  device and never sent. The tuner's sentence says that sound is not recorded, so it would be false
  in the recorder. Layout and button are the same as tuner state 1 (microphone icon, "Allow
  microphone"). **[source: breakdown "same upfront explanation as the tuner"; 043 built flag; text
  default for accuracy]**
- Q: When is the microphone open? → A: Only from the press of "Start recording" (or "Allow
  microphone") until the recording ends. It is released when the user presses "Stop recording",
  the 2:00 limit is reached, the focused block changes, the session view closes, the microphone
  is disconnected, or the tuner starts. Pressing "Allow microphone" requests the microphone and,
  on success, starts recording immediately. **[source: FR-13.1, Principle IV; immediate start is
  the default, mirroring the tuner's Allow → listening]**
- Q: What happens when the tuner and the recorder both want the microphone? → A: The most recent
  start wins. Pressing "Start recording" while the tuner is listening stops the tuner, which
  returns to its compact start, and then recording begins. Pressing "Start tuner" while recording
  stops the recording as if "Stop recording" had been pressed: the take is offered to play, keep
  or discard, and then the tuner starts. Nothing is lost, no error is shown and the session does
  not stall. **[default: symmetric and lossless; replaces the draft's "or the recorder says the
  microphone is busy"]**
- Q: What happens to other sound sources when a recording starts? → A: Starting a recording
  pauses any exercise video clip or audio player that is playing in the session. They do not
  resume by themselves. The metronome keeps running. While recording with the metronome running,
  a neutral notice says that the click will be part of the recording, and it goes away when the
  metronome stops. **[source: §10 Rules "recording and the metronome can run together; starting a
  recording pauses video and audio playback"; notice text default]**
- Q: How is a kept recording deleted? → A: With the design system's two-step destructive button.
  The first press on the row's delete button turns it into the danger "Confirm deletion" state, and
  a second press deletes. Moving focus away or pressing Escape disarms it, and the recording stays.
  No dialog is used. **[source: §10 Rules "confirmation in place, with the pattern used for deleting
  an exercise"; `02-components.md` destructive two-step rule]**
- Q: What happens when there is no space on the device? → A: Space is checked only when a write
  fails. When "Keep" fails for lack of space, the "No space on the device" error notice appears
  (`role="alert"`) and asks the user to delete old recordings. The take stays in Listen and decide
  with Keep and Discard available, and "Start recording" stays disabled while the notice shows. The
  user can still delete kept recordings from the list. After a delete succeeds, the notice clears
  and pressing "Keep" again retries the save. **[source: §10 state 6, EC-6.6, INT-5; retry flow
  default]**
- Q: What happens to an undecided take when the user leaves it? → A: The take is held in memory
  for the block it was recorded in, for as long as the session view is open. Returning to that
  block shows Listen and decide again. Closing or reloading the session view discards the take
  without storing it and without a confirmation prompt. A take is never kept automatically.
  **[default: matches US1 scenario 6 and FR-013]**
- Q: Which recordings does a device show for a user (shared browsers, account deletion)? → A:
  Recordings are stored under the signed-in account and the exercise. A different account signed
  in on the same browser never sees them. Signing out does not erase them. Deleting the account or
  the exercise does not erase them from the device, but they are never shown again (Principle IV:
  the server knows nothing about them). **[source: `06-screens.md` delete-account notice
  "recordings stay on this device"; per-account scoping default]**
- Q: What does the device notice say, and when does it show? → A: It shows in every recorder state
  after the explanation. It says "Recordings exist only on this device and may be lost if browser
  data is cleared." In the empty state it adds that recordings made on other devices do not
  appear here. **[source: FR-13.8, EC-6.8; §10 state 4 note]**
- Q: Accessibility? → A: The record button exposes its pressed state while recording, and the
  indicator changes shape (circle to square) as well as color. Start, stop, the limit reached,
  disconnection, keep and delete are announced through one polite live region; errors use
  `role="alert"`. After Stop, focus moves to the review play button. After Keep or Discard, focus
  moves to "Start recording". Play buttons are named "Play recording from {date}". Every control is
  at least 44 × 44. Under reduced motion no indicator pulses. **[source: Principle V; §4.5
  "Recording"; focus targets default]**
- Q: How is the 2:00 stop verified (SC-006)? → A: An automated client test with an injected clock
  and a shortened limit asserts that recording stops when the limit is reached and that the take's
  duration is within 1 second of the limit. A real-device check of a full 2:00 take is listed under
  pre-merge manual verification. **[source: Principle III, Development Workflow]**

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Record, listen back, keep or discard (Priority: P1)

A guitarist is on the session screen with a block that has the "Recorder" tool turned on. With the microphone allowed, they start a recording, play, and stop it. While recording, the screen says it is recording and shows the elapsed time. After stopping, they listen to the take on the same screen and decide to keep or discard it.

**Why this priority**: Listening back is the core value; without it nothing else matters.

**Independent Test**: Open a block with the recorder on, allow the microphone, record a few seconds, stop, play the take, then keep it and, separately, discard another.

**Acceptance Scenarios**:

1. **Given** the recorder is ready, **When** the user presses "Start recording", **Then** a visible and spoken-by-text "Recording" indicator and an elapsed-time counter in media-time format ("0:42 of 2:00") with a limit bar appear and advance every second.
2. **Given** a recording is in progress, **When** the user presses "Stop recording", **Then** the recorder shows the take with a play control, its duration, and the "Keep" and "Discard" buttons.
3. **Given** a stopped take, **When** the user presses play, **Then** the take plays on the same screen and can be paused and restarted.
4. **Given** a stopped take, **When** the user presses "Keep", **Then** it is saved to this device and appears in the list of kept recordings of the exercise.
5. **Given** a stopped take, **When** the user presses "Discard", **Then** it is removed and nothing is saved; the recorder is ready to record again.
6. **Given** a recording is in progress, **When** the focused block changes or the session view closes, **Then** the recording stops, the microphone is released and the take is offered for keeping or discarding when the user returns to it, or discarded without storing if the view closed.

---

### User Story 2 - Microphone explanation and permission (Priority: P1)

The first time the user opens a recorder, the system explains why it needs the microphone and that the audio stays on the device. The explanation is the same one used by the tuner, and seeing it for either tool counts for both. Only after the user continues does the browser ask for access.

**Why this priority**: Privacy and trust; the permission prompt must never appear without context.

**Independent Test**: On a device that has never seen the explanation, open the recorder and verify the explanation appears before any permission request, then verify the explanation is not repeated afterwards.

**Acceptance Scenarios**:

1. **Given** this device has no record of the explanation, **When** a block with the recorder is shown, **Then** the recorder shows the explanation and an "Allow microphone" button, and no microphone request has been made.
2. **Given** the explanation is shown, **When** the user presses "Allow microphone", **Then** the device records that the explanation was seen and the microphone is requested; if access is granted, recording starts immediately.
3. **Given** the device already has the record (from the tuner or the recorder), **When** a block with the recorder is shown, **Then** the explanation is not repeated and a "Start recording" button is shown.
4. **Given** the microphone has not been requested, **Then** opening a session or focusing a block never requests it; only a button press does.
5. **Given** a recording is not in progress, **Then** the microphone is released.

---

### User Story 3 - Kept recordings of the exercise (Priority: P1)

Kept recordings are tied to the exercise, each with its date and time and duration. In this and future sessions on this same device, the user can play them and delete them.

**Why this priority**: Without durable recordings, "listen back later" and comparing takes over days is lost.

**Independent Test**: Keep two takes, reload the app, open a block of the same exercise (also from a different plan), play each, delete one, reload and confirm only the other remains.

**Acceptance Scenarios**:

1. **Given** the user kept recordings for an exercise, **When** any block of that exercise is shown in a later session on the same device, **Then** the recordings are listed newest first, each with date, time and duration.
2. **Given** a list of recordings, **When** the user plays one, **Then** only that one plays and starting another stops the first.
3. **Given** a list of recordings, **When** the user presses its delete button and then "Confirm deletion" on the same button, **Then** it disappears and its storage is freed; moving focus away or pressing Escape before the second press keeps it.
4. **Given** the same exercise is used in two blocks, **Then** both show the same list.
5. **Given** an exercise without kept recordings, **Then** the list shows an empty message that explains how recordings appear.
6. **Given** a recording whose exercise was later deleted, **Then** it is no longer reachable from the session; it never appears for another exercise.

---

### User Story 4 - Recordings live only on this device (Priority: P1)

The user always knows that recordings stay on the device: the recorder states that they exist only on this device and may be lost if browser data is cleared. On another device the recordings do not appear and the screen explains why.

**Why this priority**: Set expectations and honor the privacy rule; users must not assume a backup.

**Independent Test**: Read the recorder on any device; check network traffic during recording and keeping; open the same exercise on a second device.

**Acceptance Scenarios**:

1. **Given** the recorder is shown in any state with the microphone available, **Then** a notice states that recordings exist only on this device and may be lost if the browser data is cleared.
2. **Given** the user opens the exercise on a device with no recordings for it, **Then** the list is empty and the notice explains that recordings made on other devices do not appear here.
3. **Given** any recording action (record, keep, play, delete), **Then** no audio, recording data or recorder event is sent to the server, and no recording is part of a plan copy, publication or data export.

---

### User Story 5 - Maximum length and storage limits (Priority: P2)

A recording has a maximum length so storage is not consumed by a forgotten recording. When it is reached, the recording stops with a notice and the take stays available. When the device runs out of storage, the recorder says so and asks the user to delete recordings.

**Why this priority**: Prevents surprises and silent data loss.

**Independent Test**: Record until the limit (with a shortened limit in test), and simulate a full storage when keeping.

**Acceptance Scenarios**:

1. **Given** a recording in progress, **Then** the maximum length is shown next to the elapsed time (e.g. "0:42 of 2:00").
2. **Given** the elapsed time reaches the maximum, **Then** the recording stops by itself, a notice says "The recording stopped at 2:00", and the take can be played, kept or discarded.
3. **Given** the device storage is full, **When** the user presses "Keep", **Then** nothing is lost silently: the recorder says there is no space left, asks the user to delete recordings, "Start recording" is disabled, and the take stays on screen with Keep and Discard so it can be kept after freeing space.
4. **Given** the storage is full, **When** the user deletes a recording and presses "Keep" again, **Then** the take is kept.

---

### User Story 6 - Problems with the microphone (Priority: P2)

When something prevents recording, the recorder says what happened and what to do, and the rest of the session (timer, metronome, material, tuner) keeps working.

**Why this priority**: The session must never stall because of a peripheral.

**Independent Test**: Deny permission, simulate no microphone, microphone in use, unsupported browser and disconnection during a recording.

**Acceptance Scenarios**:

1. **Given** permission was denied, **Then** the recorder explains it has no microphone access and how to allow it for this site, with a "Try again" button; the session continues normally.
2. **Given** there is no microphone or the browser has no microphone support, **Then** a specific message says no microphone was found (and suggests connecting one or using a current browser), with "Try again".
3. **Given** the microphone is in use by another program, **Then** a specific message says so and to close the other program, with "Try again".
4. **Given** a recording is in progress, **When** the microphone is disconnected, **Then** the recording ends, a notice says the microphone was disconnected, and what was captured so far is offered as a take to play, keep or discard.
5. **Given** a failure, **Then** kept recordings of the exercise remain listed and playable, because playback does not need the microphone.

---

### User Story 7 - Recorder available from the plan block's tools (Priority: P2)

In the plan, the user turns on the "Recorder" tool for a block, so the recorder is available when the block runs in the session.

**Why this priority**: It is how the recorder is reached.

**Independent Test**: Enable the Recorder tool on a plan block, open the session, and verify the recorder shows in that block only.

**Acceptance Scenarios**:

1. **Given** a block with the Recorder tool on, **When** it is focused, **Then** the "Block tools" card shows the recorder after the metronome and the tuner.
2. **Given** a block without the tool, **Then** no recorder is shown.
3. **Given** the plan is copied or published, **Then** only the tool setting is included, never recordings.

---

### Edge Cases

- Recording while a video clip or the audio player plays: starting the recording pauses them; they do not resume by themselves.
- Recording while the metronome runs: the metronome keeps running and a neutral notice says the click will be part of the recording; it goes away when the metronome stops.
- Recording and tuner at the same time: the most recent start wins. Starting a recording stops the tuner (back to its compact start); starting the tuner stops the recording and offers the take. Neither shows an error or stalls the session.
- Recording is very short (under 1 second): it can still be played, kept or discarded.
- The user leaves a stopped, undecided take and moves to another block: the take is not kept automatically; leaving the session discards it.
- Browser data cleared: recordings are gone; the list shows the empty state and the device notice.
- Offline: recording, playing and deleting work with no connection.
- Same exercise opened in two browser tabs: a recording kept in one appears in the other on its next view.
- A recording whose audio can no longer be played (corrupted): the entry says it cannot be played and still can be deleted.
- Out of scope: syncing recordings across devices, exporting or sharing them, editing or trimming takes, naming takes, and recording without an exercise.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The session MUST show the Recorder in the "Block tools" card, after the metronome and the tuner, only for blocks whose tool set includes the recorder. The existing plan toggle is reused; no new stored data is added to the account.
- **FR-002**: The microphone MUST be requested only when the user presses "Allow microphone" or "Start recording". Before the first request on a device, the recorder MUST show the explanation that audio stays on the device; once the explanation has been seen on the device (for the tuner or the recorder) it MUST NOT be repeated.
- **FR-003**: The user MUST be able to start and stop a recording. While recording, the screen MUST show that it is recording (text and icon, not color alone) and the elapsed time, and MUST announce start and stop to assistive technology.
- **FR-004**: After stopping, the user MUST be able to play the take on the same screen, and to keep or discard it. A take MUST NOT be kept without an explicit "Keep".
- **FR-005**: Each kept recording MUST be associated with the exercise of the block, and store its date and time and its duration. The recordings of an exercise MUST be shown newest first, with date, time and duration, in every block of that exercise, in this and future sessions on the same device.
- **FR-006**: The user MUST be able to play any kept recording (one at a time) and delete it after a confirmation.
- **FR-007**: Recordings MUST be stored on the user's device only. No audio, recording data or recorder event MUST be sent to the server, published, exported, or included in plan copies. The recorder MUST work offline once the session has loaded.
- **FR-008**: The recorder MUST state, whenever the recorder is usable, that recordings exist only on this device and may be lost if the browser data is cleared; with no recordings for the exercise, the empty state MUST also explain that recordings made on other devices do not appear.
- **FR-009**: Each recording MUST have a maximum length of 2 minutes. The maximum MUST be displayed with the elapsed time in media-time format ("0:42 of 2:00") with a limit bar. When reached, the recording MUST stop by itself, show the notice "The recording stopped at 2:00", and leave the take available to play, keep or discard.
- **FR-010**: When the microphone is disconnected during a recording, the recording MUST end with a notice, and what was captured MUST be offered as a take to play, keep or discard.
- **FR-011**: When the device has no space to keep a recording, the recorder MUST say so, ask the user to delete recordings, disable "Start recording" while the notice shows, and keep the take on screen with Keep and Discard so it can be kept after space is freed. A successful delete MUST clear the notice. Nothing MUST be lost silently.
- **FR-012**: When permission is denied, no microphone exists, the microphone is in use, or the browser lacks microphone support, the recorder MUST show a specific cause and fix with a "Try again" button, while timer, metronome, material, tuner and playback of kept recordings keep working.
- **FR-013**: A recording in progress MUST stop and the microphone MUST be released when the user presses "Stop recording", the 2:00 limit is reached, the microphone is disconnected, the tuner starts, the focused block changes, or the session view closes. An undecided take MUST be held in memory for its block while the session view is open, and returning to that block shows it again. Closing or reloading the view MUST discard it without storing anything. An undecided take MUST NOT be kept automatically.
- **FR-014**: The recorder and the tuner MUST NOT use the microphone at the same time. The most recent start MUST win: "Start recording" stops a listening tuner, and "Start tuner" stops a recording in progress and offers its take. Neither case shows an error or stalls the session.
- **FR-014a**: Starting a recording MUST pause any playing exercise video clip or audio player, and they MUST NOT resume by themselves. The metronome MUST keep running. While recording with the metronome running, a neutral notice MUST say that the click will be part of the recording.
- **FR-014b**: Deleting a kept recording MUST use the two-step destructive button. The first press arms "Confirm deletion" and the second press deletes. Blur or Escape disarms the button.
- **FR-014c**: Kept recordings MUST be stored under the signed-in account and the exercise, and they MUST NOT be shown to another account signed in on the same browser.
- **FR-014d**: Kept recordings MUST show the date and time in one localized line ("Dec 14, 2026 · 7:42 PM"), using a single client formatter added to `04-patterns.md` §5.3.
- **FR-015**: All recorder texts MUST come from the text catalog in Portuguese and English, with correct plurals; recorder controls MUST be keyboard-operable with visible focus, 44-point touch targets and accessible names; the recording indicator MUST not depend on color alone; with reduced motion any pulsing indicator MUST be static.
- **FR-016**: Deleting an exercise MUST NOT make its recordings visible under another exercise.

### Key Entities

- **Recorder tool setting**: Existing per-block tool set; the recorder is on when the set includes it. Unchanged by this feature.
- **Recording**: Exists only on the user's device. Attributes: the exercise it belongs to, the audio, its duration in seconds, and the date and time it was recorded. Never sent to the server.
- **Take**: A transient recording just stopped, not yet kept or discarded. Never persisted until kept.
- **Explanation seen**: A flag on the user's device, shared with the tuner, recording that the microphone explanation was shown and accepted.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user can start a recording, stop it, listen back and keep it in under 30 seconds of interaction (excluding the recording itself).
- **SC-002**: 100% of kept recordings are still listed and playable, with the right exercise, date, time and duration, after closing and reopening the app on the same device.
- **SC-003**: Zero audio, recording data or recorder events leave the device during record, keep, play and delete, and recordings are absent from every plan copy, publication and export.
- **SC-004**: The explanation is shown before any microphone request in 100% of first uses on a device, and no microphone request is made without a user press.
- **SC-005**: In every failure case (denied, absent, in use, unsupported, disconnected, maximum reached, storage full), the user sees a message stating the cause and the fix, no recording is lost silently, and the rest of the session remains usable in 100% of cases.
- **SC-006**: A recording left running stops automatically at the 2-minute maximum, and the take's duration is within 1 second of 2:00. An automated test uses an injected clock and a shortened limit, and a real-device check of a full take is done before merge.
- **SC-007**: The recorder and its list work on screens from 320 to 1920 points wide and meet the accessibility rules of the constitution.

## Assumptions

- Prerequisite: the tuner feature (microphone explanation and permission flow, start and failure states, "explanation seen" flag) is delivered and is reused as is.
- The maximum length is 2 minutes per recording, taken from the design system (`03-domain-components.md` §10). This resolves the open question Q-8 / A-12 for this feature. The limit is one constant and may be changed later without altering the behavior.
- The "explanation seen" flag is the tuner's existing device flag; the recorder has its own explanation sentence, because the tuner's says audio is not recorded.
- Following the user across devices (Q-8) is out of scope: recordings stay on the device and are never synced.
- Kept recordings are not automatically limited in number; the browser's storage space is the only limit, reported as in FR-011.
- Recordings are tied to the exercise (not the block, not the plan), so they are shared across blocks of the same exercise, like tempo log entries.
- The plan's per-block Recorder toggle already exists; this feature builds only the session recorder.
- Audio capture requires a browser with microphone support; others are treated as "no microphone".
- Playback of kept recordings does not require microphone permission.
- Takes and recordings cannot be renamed, trimmed or exported.
- The tuner is a separate, already delivered feature; only its shared microphone behavior is touched here.
