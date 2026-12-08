# Feature Specification: Video Clip Player

**Feature Branch**: `feature/007-clip-player`

**Created**: 2026-12-08

**Status**: Clarified

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/001-mvp/007-clip-player.md (id 007, clip-player)."

## Clarifications

### Session 2026-12-08 (clarify reviewer)

Each entry is marked **Derived** (settled by a cited source) or **Default** (no source settles it; conventional, constitution-consistent choice). Defaults are local behavior or configuration values and can be changed without redesign. No material ambiguity remained, so nothing is escalated.

- Q: What clip data does the player work with? Can a clip have no end, and is there a "label"? → A: **Derived** (004 data model and clarifications; INT-2 "video identifier, start, end, clip name"). Every clip has a video identifier, a start (≥ 0 s), an end that is always present and greater than the start (≤ 720:00), a name (1–100 characters, always present) and a "Loop clip" default (on/off). Clips are ordered by their position in the exercise (at most 20). There is no clip without an end and no separate label; the earlier "clip with no defined end" edge case is removed. The video title is not stored and the session does not look it up; the clip list in the session shows the clip name, interval and duration.
- Q: What counts as "material" in this feature, and when does the section appear? → A: **Derived** (FR-9.10, EC-4.4, breakdown scope boundary; 006 clarification "no material section appears"). In this feature video clips are the only material shown in the session (audio and tablature come with wave 003). The material section appears for the block in focus if and only if its exercise has at least one clip, and never on the summary or rest-day views. When later features add other material, the section's presence follows FR-9.10 (any of tablature, video, audio).
- Q: What does "reopening the block" mean for updated material (EC-4.12)? → A: **Derived** (006 clarification "the session reflects the plan when it is reopened (reloaded or visited again), not live"; 006 FR-013). Material is loaded with the session. Changes saved in another tab appear when the Practice screen is reopened (page reloaded or navigated to again); moving focus between blocks within an already-open screen uses the material loaded with it and makes no extra server request (so block switching keeps working offline, Principle I). Testable: with the session open, remove a clip and change another clip's end in a second tab and save; reload Practice → the removed clip is gone and the new end is used; if no clips remain, no material section.
- Q: What is selected when a block opens, and does picking a clip start playback? → A: **Default** (conventional; satisfies SC-002 and browser rules that block sound before a user action, EC-4.11). When a block with clips gets focus, the first clip in exercise order is selected and cued at its start, paused, with no sound. Pressing play starts it (2 interactions from opening Practice: the block in focus already shows it, then play; at most 2 from selecting a block). Picking a different clip from the list selects it, positions the player at its start and starts playback. The selected clip is marked in the list as text/shape, not only color, and its selected state is announced.
- Q: How is position shown? → A: **Default** (same minutes:two-digit-seconds notation as 004). The player shows elapsed time within the clip and the clip length as text, `elapsed / length` (for example `0:12 / 0:30`), plus a non-interactive progress indicator exposed to assistive technology with the same values. Elapsed is position − start, clamped to 0..length, updated at least once per second while playing. For a clip 2:15–2:45 at video position 2:27 the display is `0:12 / 0:30`. Seeking by dragging the indicator is not offered in this feature.
- Q: What are the speed rules? → A: **Derived** (FR-9.13) **+ Default** (initial value and scope). Speed options are exactly 0.5×, 0.75× and 1×, shown as a single-choice group with the current choice announced. Speed starts at 1× whenever a block gets focus, is kept when switching clips within the block, and is not persisted. If the platform reports that a speed is not available for a video, that option is disabled and labeled as unavailable.
- Q: What is the scope of the loop override? → A: **Derived** (FR-9.14) **+ Default** (scope). The loop control starts at the selected clip's stored "Loop clip" value. Changing it affects only the current selection on this device and is never sent to the server. Selecting a clip (including re-selecting one previously overridden) and refocusing the block reset loop to that clip's stored value.
- Q: What exactly happens at the clip end, and what is "treated as finished"? → A: **Derived** (breakdown scenarios, NFR-9.6) **+ Default** (finished state). The clip end is the earlier of the defined end and the real end of the video. Loop on: on reaching it, playback returns to the clip start within 1 s and keeps playing. Loop off: on reaching it, playback pauses within 1 s of it, the elapsed display shows the full length, and the play control offers "Play again", which restarts from the clip start. Testable: clip 2:15–2:45 loop on → at 2:45 the position returns to 2:15 (±1 s) and keeps playing; clip 1:00–20:00 on a 3:30 video, loop off → ends at 3:30 in the finished state; loop on → restarts at 1:00. When the real length is shorter, the length shown is the effective length (2:30 in the example) once the platform reports the video duration.
- Q: What happens if the user seeks outside the clip with the platform's own controls (INT-2 requires showing them)? → A: **Default** (keeps the clip contract). While a clip is selected, a position at or past the clip end is handled as reaching the end (loop or finish), and a position before the clip start while playing is moved to the clip start. Ads shown by the platform are outside the clip's timing; the 1 s limits apply to the video content.
- Q: How do start/stop/loop behave with the tab in the background? → A: **Derived** (NFR-9.6, Principle III) **+ Default.** While the tab is visible, the start, stop and loop limits hold within 1 s. While hidden, the device may slow checks; on becoming visible again, if the position is at or past the clip end the end behavior is applied immediately. The player never affects the timer or metronome (they keep running on their own clocks).
- Q: What does "back to clip start" do when paused or finished? → A: **Default.** It moves the position to the clip start and keeps the current play/pause state (finished counts as paused); the elapsed display shows `0:00`.
- Q: What happens on switching blocks, leaving or reaching the summary? → A: **Default** (spec edge case "playback stops"). Playback stops immediately. Returning to a block shows its first clip cued, loop at the stored value and speed 1×. Nothing about player state is saved or restored across reloads, and no player action produces a server fact.
- Q: When does the player load, and when is the session usable? → A: **Derived** (NFR-1.2, FR-010, Principle I). The session (focus block, timer, block list, completion) becomes usable without waiting for the player; the player is requested only after that, and only when the block in focus has clips. Its loading state is shown in the player area as text with an accessible busy state and a placeholder of the same size, so the layout does not shift the timer. Testable: with the video platform blocked or delayed, the timer starts and a block completes while the player area still shows "loading" or a failure.
- Q: Which failures are distinguished and what do they say? → A: **Derived** (EC-4.5, INT-2, Principle I "say what happened and what to do, without error codes") **+ Default** (split and timeout). Two messages: (1) **Video unavailable** — the platform reports the video as removed, nonexistent, private, region-restricted or not allowed to be embedded: "This video can't be played here. It may have been removed, made private or blocked in your region." with "Open on YouTube"; (2) **Player couldn't load** — offline, the platform's player did not load within 10 seconds, or an unexpected playback error: "The video player couldn't load. Check your connection and try again, or open the video on YouTube." with "Try again" and "Open on YouTube". "Try again" reloads the player for the selected clip. A failure is per clip: other clips remain selectable and each selection tries again. The failure text replaces the video area at the same size, is announced politely, never shows a platform error code, and the rest of the session keeps working (timer, block list, completion, offline queue). Exact wording comes from the PT and EN catalogs.
- Q: What does "Open on YouTube" open? → A: **Derived** (FR-9.15, 004 clarification on the link) **+ Default** (time parameter). It opens `https://www.youtube.com/watch?v=ID&t=Ns` in a new tab, where `ID` is the stored identifier and `N` the clip start in whole seconds, built only from stored values (never from user text), with no access back to the opener. Testable: clip `dQw4w9WgXcQ` starting at 2:15 → `https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=135s`. Playback in the session pauses when it is pressed; the session tab stays on the same block.
- Q: How does preview work in the exercise editor? → A: **Derived** (breakdown "same player in the exercise editor to preview each clip"; 004 clarifications: clips cannot be edited in place, availability states) **+ Default** (trigger and draft semantics). Each clip in the editor's list has a "Preview" action naming the clip. There is one player per editor; it loads only when the author first presses "Preview" (opening the editor makes no extra platform request beyond 004's availability lookup), and appears below the clip list. Preview uses the clip exactly as it is in the editor's current list, including clips added but not yet saved and the current, possibly unsaved, "Loop clip" value at the moment preview starts. Previewing and using the player controls (including its loop control) never change the draft and never count as an unsaved change; only the editor's own "Loop clip" toggle changes the stored setting. Removing the clip being previewed stops and closes the player. Preview of an unavailable video shows the same failure message as the session.
- Q: Keyboard shortcuts and focus? → A: **Default** (Principle V). No global keyboard shortcuts are added (they could clash with session keys and the platform's own player). All controls are native-order focusable buttons with visible focus; the clip picker is a list of buttons; toggle states (play/pause, loop on/off, selected speed, selected clip) are announced. Focus stays on the control that was used; after "Try again" it moves to the player area's status text. Reduced motion: no animated transitions in the player beyond the platform's own video.
- Q: Is the metronome auto-mute during media (FR-9.17) part of this feature? → A: **Derived** (breakdown prompt does not include it; metronome is feature 008). No. The player does not change any other tool's sound.
- Q: How is the 1 s limit verified? → A: **Derived** (Principle III, quality gates). Automated client tests with a simulated player and simulated clock verify start, stop, loop, end-past-video-length and background-return behavior, all within 1 s of the defined limits, including the 2:15–2:45 loop scenario. In addition a documented measurement procedure against the real platform (at least 10 runs each of start, stop and loop, recording the observed positions) is part of the feature's quickstart and must show every run within 1 s.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Watch the right clip during practice (Priority: P1)

During a practice session, a guitarist has a block in focus whose exercise has video clips. The session shows a material section with the clip list and an embedded YouTube player with the first clip cued. The guitarist presses play (or picks another clip), and playback starts at the clip start and ends at the clip end, without leaving the session screen.

**Why this priority**: This is the core value: the exact passage that matters is available in place, so the guitarist doesn't hunt for material.

**Independent Test**: Open a block whose exercise has two clips, see the first cued at its start, press play and confirm playback stops at the clip end; pick the second clip and confirm it starts playing at its own start.

**Acceptance Scenarios**:

1. **Given** a block whose exercise has video clips, **When** the block gets focus, **Then** a material section lists the clips in exercise order (name, interval, duration) and shows a player with the first clip selected and cued at its start, paused.
2. **Given** several clips, **When** the guitarist picks another clip, **Then** it becomes the selected clip, playback starts within 1 second of its start, and the position shown is relative to the clip (`0:00 / length` at its start).
3. **Given** a clip playing with loop off, **When** playback reaches the clip end, **Then** playback pauses within 1 second of the end, shows `length / length` and offers "Play again".
4. **Given** a block whose exercise has no clips, **When** the block gets focus, **Then** no material section appears.
5. **Given** the session has just loaded, **When** the player is still loading, **Then** the timer, block list and completion are already usable, and the player area shows a loading state without moving the timer.

---

### User Story 2 - Control playback: loop, speed, restart (Priority: P1)

The guitarist controls the clip with play/pause, back to clip start, loop clip, and speed of 0.5×, 0.75× or 1×. The loop setting starts as defined in the exercise and can be changed during practice without changing the exercise.

**Why this priority**: Looping a short passage at reduced speed is the main way a clip is used for practice.

**Independent Test**: With a clip defined from 2:15 to 2:45 and loop on, play until 2:45 and confirm the video jumps back to 2:15; switch speed to 0.5× and confirm playback slows; turn loop off and confirm playback stops at the end; open the exercise in the editor and confirm loop is still on.

**Acceptance Scenarios**:

1. **Given** a clip from 2:15 to 2:45 with loop on, **When** playback reaches 2:45, **Then** the video jumps back to 2:15 within 1 second of the end and keeps playing.
2. **Given** a clip with loop stored as on, **When** the guitarist turns loop off during practice, **Then** the clip no longer loops, no request changes the exercise, and the exercise still has loop on in the editor; re-selecting the clip or refocusing the block shows loop on again.
3. **Given** a playing clip, **When** the guitarist chooses 0.5×, 0.75× or 1×, **Then** playback speed changes and the chosen speed is indicated and announced; picking another clip keeps the chosen speed; focusing another block resets it to 1×.
4. **Given** a clip in progress, paused or finished, **When** the guitarist chooses "back to clip start", **Then** the position returns to the clip start and the play/pause state is unchanged.
5. **Given** the guitarist toggles play/pause, **Then** playback pauses and resumes, and the control state is announced (playing/paused, loop on/off, current speed).
6. **Given** a playing clip from 2:15 to 2:45 at video position 2:27, **Then** the player shows `0:12 / 0:30`, updated at least once per second.
7. **Given** a clip selected, **When** the user seeks past the clip end or before its start with the platform's own controls, **Then** the end behavior (loop or finish) is applied, or the position is moved to the clip start, respectively.

---

### User Story 3 - Open the clip on YouTube (Priority: P2)

A button opens the video on YouTube at the clip start, in a new tab, so the guitarist can use the platform's own features without losing the session.

**Why this priority**: A useful escape hatch, and the recovery path when embedding fails.

**Independent Test**: Press the button and confirm that YouTube opens in a new tab at the clip start time while the session remains open on the same block.

**Acceptance Scenarios**:

1. **Given** a selected clip `dQw4w9WgXcQ` starting at 2:15, **When** the guitarist presses "Open on YouTube", **Then** `https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=135s` opens in a new tab, playback in the session pauses, and the session tab stays on the same block.

---

### User Story 4 - Preview clips in the exercise editor (Priority: P2)

In the exercise editor, the same player lets the author preview each clip with its defined start, end and loop.

**Why this priority**: Authors need to check that a clip's limits are right before using it in practice.

**Independent Test**: In the editor of an exercise with a clip, press "Preview" on it and confirm that it plays between its defined start and end; add a new clip without saving and preview it.

**Acceptance Scenarios**:

1. **Given** an exercise with clips in the editor, **When** the author presses "Preview" on a clip, **Then** the player appears below the clip list and plays it from its start to its end with the same controls as in the session.
2. **Given** a clip added (or whose "Loop clip" was toggled) in the editor but not yet saved, **When** the author previews it, **Then** the preview uses the values in the editor's current list.
3. **Given** a clip being previewed, **When** the author uses the player's controls, **Then** the draft is not changed and no unsaved change is flagged; **When** the author removes that clip, **Then** the player stops and closes.
4. **Given** the editor is opened, **When** the author has not pressed "Preview", **Then** no player is loaded.

---

### User Story 5 - Failures never stall the session (Priority: P1)

If the video cannot be played, the guitarist is told what happened and what to do, and the rest of the session keeps working.

**Why this priority**: The constitution requires that practice never stalls because of a peripheral failure.

**Independent Test**: Use a clip whose video is removed or private; confirm the player area shows the "video unavailable" message with "Open on YouTube", while the timer and block completion still work. Block the video platform and confirm the "player couldn't load" message with "Try again" appears within 10 seconds.

**Acceptance Scenarios**:

1. **Given** a video that was removed, is private, is blocked in the user's region or does not allow embedding, **When** the player tries to play it, **Then** the player area shows that the video can't be played here, offers "Open on YouTube", and shows no error code.
2. **Given** the video failed to load, **Then** timer, block navigation, block completion and the offline queue keep working, and other clips remain selectable.
3. **Given** the defined clip end (20:00) is past the real video length (3:30), **When** playback reaches 3:30, **Then** with loop off it ends there in the finished state; with loop on it restarts from the clip start.
4. **Given** the guitarist is offline, or the platform's player does not load within 10 seconds, **Then** the player area says the player couldn't load, suggests checking the connection, and offers "Try again" and "Open on YouTube"; the rest of the session works.

---

### User Story 6 - Updated material appears on reopening (Priority: P3)

If the exercise was edited in another tab, reopening the Practice screen shows the updated clips.

**Why this priority**: Prevents practicing with stale material.

**Independent Test**: With the session open, edit a clip's limits (remove and re-add it) and remove another in a second tab and save; reload Practice and confirm the new limits are used and the removed clip is gone.

**Acceptance Scenarios**:

1. **Given** an exercise edited and saved in another tab, **When** the guitarist reopens the Practice screen (reload or navigate back), **Then** the clips shown and played reflect the latest saved definitions.
2. **Given** a clip removed from the exercise in another tab, **When** the Practice screen is reopened, **Then** that clip is no longer listed; if none remain, the material section does not appear.
3. **Given** an open session, **When** the guitarist moves focus between blocks, **Then** the clips loaded with the screen are used and no server request is made.

---

### Edge Cases

- Defined end beyond the real video length: the clip end is the real end; with loop off the clip finishes there, with loop on it restarts from the clip start.
- Video removed, private, embedding disabled or region-blocked: "video unavailable" message with "Open on YouTube".
- Offline or platform player not loaded within 10 s: "player couldn't load" message with "Try again" and "Open on YouTube".
- Switching clips while one is playing: the new clip starts at its own start with its own stored loop value; the chosen speed is kept.
- Switching blocks, leaving the screen or reaching the summary: playback stops; returning shows the first clip cued, stored loop value, 1×.
- Seeking outside the clip with the platform's controls: past the end → end behavior; before the start while playing → moved to the start.
- Ads shown by the platform: outside the clip timing; limits apply to video content.
- Loop toggled during practice never persists to the exercise.
- Clip names are untrusted text and are shown as plain text.
- Exercise with 20 clips: all are listed and selectable at 320 points wide.
- Mobile widths (320 points): controls remain reachable with 44-point targets.
- Background tab: on returning to visible, a position at or past the clip end gets the end behavior immediately; timer and metronome are unaffected by the player.
- Speed not offered by the platform for a video: that option is disabled and labeled unavailable.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: When the block in focus has an exercise with at least one video clip, the session MUST show a material section with the clips in exercise order (name, interval and duration as minutes:seconds) and an embedded YouTube player; the first clip MUST be selected and cued at its start, paused. Picking another clip MUST select it and start its playback from its start.
- **FR-002**: When the block's exercise has no clips, the material section MUST NOT appear; it MUST NOT appear on the summary or rest-day views.
- **FR-003**: Playback of a clip MUST start within 1 second of the clip's defined start and stop, or loop, within 1 second of its clip end (the earlier of the defined end and the real video end) while the tab is visible; on returning from the background, a position at or past the clip end MUST get the end behavior immediately.
- **FR-004**: The player MUST show the position within the clip as `elapsed / length` text (elapsed clamped to 0..length, updated at least once per second while playing) and a non-interactive progress indicator exposing the same values.
- **FR-005**: The player MUST offer play/pause, back to clip start (keeps the play/pause state), loop clip, and speed 0.5×, 0.75× and 1× (single choice, 1× when a block gets focus, kept across clip switches within the block, not persisted; options the platform reports unavailable are disabled and labeled).
- **FR-006**: "Loop clip" MUST start with the selected clip's stored value, be changeable during practice without any request to change the exercise, and reset to the stored value when the clip is re-selected or the block refocused.
- **FR-007**: With loop on, reaching the clip end MUST return playback to the clip start and continue. With loop off, reaching it MUST pause in a finished state that offers "Play again" from the clip start.
- **FR-008**: An "Open on YouTube" button MUST open `https://www.youtube.com/watch?v=ID&t=Ns` (stored identifier, clip start in whole seconds) in a new tab without access back to the opener, and pause playback in the session.
- **FR-009**: The exercise editor MUST offer a "Preview" action per clip that plays it in the same player with the same controls, loaded only on first preview, using the clip's values in the editor's current list (including unsaved ones); preview MUST NOT change the draft or count as an unsaved change; removing the previewed clip MUST close the player.
- **FR-010**: The player MUST be requested only after the session is usable and MUST NOT block or delay the timer or other session controls; while loading it MUST show a same-size placeholder with a text loading state.
- **FR-011**: If the defined end is past the real video length, playback MUST end at the end of the video and the clip MUST be treated as finished (loop on restarts from the clip start).
- **FR-012**: If the video is unavailable (removed, nonexistent, private, region-restricted, embedding not allowed), the player area MUST say the video can't be played here and offer "Open on YouTube". If the player cannot load (offline, not loaded within 10 seconds, unexpected playback error), it MUST say so, suggest checking the connection, and offer "Try again" and "Open on YouTube". Messages MUST NOT contain error codes, MUST be announced politely, and failures MUST be per clip; the rest of the session MUST keep working.
- **FR-013**: The session MUST present the latest saved clips when the Practice screen is opened or reloaded; moving focus between blocks MUST use the clips loaded with the screen without a server request.
- **FR-014**: Player controls and the clip list MUST be fully keyboard operable with visible focus, have accessible names (clip pick and preview actions name the clip), announce toggle state (play/pause, loop, speed, selected clip), meet 44-point touch targets and 4.5:1 contrast, work from 320 to 1920 points wide, and respect reduced motion; no information may depend on color alone. No global keyboard shortcuts are added.
- **FR-015**: All player texts MUST come from the Portuguese and English catalogs, with correct interpolation.
- **FR-016**: Clip names MUST be treated as untrusted and shown as plain text; the open-on-platform address MUST be built only from the stored identifier and start.
- **FR-017**: Player behavior (clip limits, looping, speed, position) MUST run on the device without a server round trip per playback event; no player action or state is sent to or stored on the server.
- **FR-018**: The 1-second start/stop/loop tolerance MUST have automated client tests with a simulated player and clock, and a documented measurement procedure against the real platform (at least 10 runs each of start, stop and loop, all within 1 s).
- **FR-019**: When a clip is selected, a position at or past the clip end MUST be handled as reaching the end, and a position before the clip start while playing MUST be moved to the clip start.
- **FR-020**: Switching blocks, leaving the screen or reaching the summary MUST stop playback.
- **FR-021**: Backing audio, tablature and the metronome auto-mute during media (FR-9.17) are out of scope.

### Key Entities

- **Video clip** (existing, from 004): belongs to an exercise; has a video identifier, start, end (always present, after start), name and stored "Loop clip" value; ordered by position, at most 20 per exercise.
- **Clip playback state**: Transient, per-device state of the player (selected clip, loading/ready/playing/paused/finished/failed, loop override, speed, position). Never persisted or sent to the server.
- **Block material**: The clips of the block's exercise, loaded with the session; empty means no section.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: In 100% of verification runs (automated and the documented real-platform procedure), playback starts within 1 second of the defined start and stops or loops within 1 second of the clip end.
- **SC-002**: A guitarist can go from a block in focus to playing a clip in at most 2 interactions (1 for the first clip).
- **SC-003**: The session timer is usable and accurate while the player is loading or failed, and its display is never delayed by player load or failure.
- **SC-004**: When a video is unavailable or the player can't load, 100% of cases show a plain-language message with "Open on YouTube", and block completion still succeeds.
- **SC-005**: Changing loop or speed during practice or preview leaves the exercise's saved definition (and the editor draft) unchanged in 100% of cases.
- **SC-006**: All player controls pass keyboard-only operation and automated accessibility checks at widths from 320 to 1920 points, in both Portuguese and English.

## Assumptions

- Clips (identifier, start, end, name, loop) exist from the video-clips feature (004), and the daily session with its timer and offline queue from the daily-session feature (006).
- The player is a single instance per screen; picking another clip replaces the current one.
- The chosen speed is not persisted beyond the current block view.
- The platform's embedded player is subject to the platform's availability and terms, including its own controls and ads; no video content is hosted by the product.
- Offline, the embedded video is not available; the "player couldn't load" message applies.
- Video titles are not looked up in the session; the editor keeps 004's title display.
