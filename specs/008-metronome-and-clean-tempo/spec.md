# Feature Specification: Metronome and Clean Tempo

**Feature Branch**: `feature/008-metronome-and-clean-tempo`

**Created**: 2026-12-08

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/001-mvp/008-metronome-and-clean-tempo.md (id 008, metronome-and-clean-tempo)."

## Clarifications

Sources: constitution v1.2.0, breakdown `001-mvp/008-metronome-and-clean-tempo.md`, product spec (FR-2.10, FR-9.17, FR-9.18, FR-10.1–10.6, FR-14.1–14.4, DM-11, DR-3, NFR-9.1/9.2/9.7, EC-4.6, EC-4.7, EC-4.9–4.11, EC-5.1, EC-5.3, Q-15) and delivered specs 005–007. **Derived** = settled by a source; **Default** = conventional choice made here so planning is not blocked.

### Session 2026-12-08

- Q: Are the precision limits (5 ms per interval, under one click of drift in 10 minutes) acceptance criteria (breakdown open question, Q-15)? → A: **Derived** (constitution Principle III: "MUST keep the interval between clicks within 5 ms … MUST NOT accumulate drift of one click or more over 10 minutes … MUST have automated verification or a documented measurement procedure"). Yes. Verified by automated tests on a simulated audio clock at 40, 120 and 240 bpm over 10 minutes, and by a documented manual measurement (tab in background and a clip playing) whose results are recorded before merge.
- Q: Which blocks show the metronome and the clean tempo log? → A: **Derived** (breakdown: "In blocks with the metronome turned on in the plan"; FR-14.1 logs "the metronome's current tempo", which needs a metronome) **+ Default**. Only blocks whose plan has the metronome tool on show the metronome, the "Log clean tempo" control and the exercise's history. Other blocks keep the 006 tools panel (lists the tools on, or says none is on).
- Q: What is the metronome's state when a block gets focus? → A: **Derived** (breakdown scenarios, FR-10.2, EC-4.7) **+ Default**. Off on the first block opened in the screen (nothing sounds until the user turns it on). On/off is a property of the open screen, not of the block: switching to another metronome block keeps it on or off as it was; switching to a block without the metronome stops it; returning later to a metronome block leaves it off. Tempo is re-derived (FR-010) every time a block gets focus, never while it stays in focus.
- Q: Which entry is "the last clean tempo"? → A: **Default**. The exercise's entry with the latest logged date and time (ties: the one logged last on this device), including entries still pending on this device and excluding deleted ones. An entry above the block's target is still used as is. Deleting the latest entry makes the previous one the last clean tempo the next time a block of the exercise gets focus.
- Q: What exactly is shown about the origin and the target? → A: **Derived** (FR-10.2) **+ Default** (wording). With an entry: "From your last clean tempo (‹date›)"; with none: "Block's starting tempo". Always also "Target: ‹n› bpm" using the block's target tempo. Texts from the PT and EN catalogs.
- Q: Which date and time does an entry store? → A: **Default** (the fact is produced on the device, possibly offline). The device's date and time at the moment "Log clean tempo" is pressed, not the time the server receives it. The server rejects an entry whose time is more than 24 hours in the future or before 2026-01-01, and whose tempo is not a whole number in 40–240.
- Q: What is "a double tap" versus logging the same tempo twice on purpose? → A: **Default**. A second press of "Log clean tempo" within 1 second of the previous accepted press in the same tab is ignored (no entry, no announcement). Presses 1 second or more apart create separate entries even with the same tempo. Each entry carries a unique identity created on the device, so a resend, an interrupted send or the same fact sent from a second tab is stored once.
- Q: Does deletion ask for confirmation? → A: **Default** (the breakdown calls for "deletes an entry made by mistake"; one entry is low-stakes). No confirmation dialog: the entry disappears immediately, the deletion is announced, and focus moves to the next entry in the list (or the "Log clean tempo" control when the list becomes empty). No undo in this feature.
- Q: How do two open tabs see each other's entries? → A: **Derived** (EC-4.10, 006 clarification "reflects the plan when it is reopened, not live") **+ Default**. Each tab shows its own changes immediately; entries logged or deleted in another tab appear when the session is reopened or reloaded. After both tabs' pending facts are sent, reopening shows every entry exactly once. Deleting an entry already deleted elsewhere succeeds silently; a log fact never resurrects an entry deleted by a later delete fact of the same identity.
- Q: Which tempos does the session summary list as "logged that day"? → A: **Derived** (FR-9.18, 006 "Which calendar day") **+ Default** (scope). All of the user's non-deleted entries — any exercise, from this or another block — whose logged time falls on the session's date in the user's time zone (the 006 zone rule), oldest to newest, each with exercise name and tempo, plus their count ("1 tempo logged", "3 tempos logged"). With none, the line says no tempo was logged today. Pending entries are included and marked pending. An entry logged after midnight in a session that started the day before belongs to its own calendar date and is not listed. The summary reflects logs and deletes made while it is shown or before it appears. The Progress link stays out of scope.
- Q: Which name identifies the entries of a deleted exercise? → A: **Derived** (FR-2.10 "the name the exercise had", DM-11 "Exercise name at the time", DR-3). While the exercise exists, entries are shown under its current name. Each entry also stores the exercise's name; when the exercise is deleted, its entries are kept, lose the link to the exercise, and keep the name the exercise had at deletion. They are no longer shown in any block (deleting an exercise removes its blocks, DR-3). If a pending log for an exercise deleted in the meantime reaches the server, it is stored the same way with the name it carried; a log or delete for an exercise or entry that does not belong to the user is rejected and dropped from the queue as in 006.
- Q: Is the time signature per block or per screen, and is it saved? → A: **Default**. One time signature for the open screen, 4/4 when the screen opens, kept across block switches while the screen stays open, not saved anywhere. Tempo, time signature and on/off are never sent to the server.
- Q: How does tap tempo compute the value? → A: **Default** (conventional tap tempo). Tempo = 60000 ÷ mean of the most recent intervals (up to 4) between taps in the current sequence, rounded to the nearest whole number (half rounds up), clamped to 40–240, applied on every tap from the second one. A gap over 2 seconds starts a new sequence and that tap changes nothing by itself. Example: taps 500 ms apart → 120 bpm.
- Q: What are the two click sounds and is there a volume control? → A: **Default**. The first beat of each measure uses a clearly higher-pitched click than the other beats; both are short synthesized clicks generated on the device (no download needed, so they work offline). No volume control in this feature: device volume applies.
- Q: What does "mute while a video plays" cover? → A: **Derived** (FR-9.17, EC-4.6) **+ Default**. Covers the 007 clip player only (audio material is out of scope). The option is a single switch in the metronome area, default off, stored on the device per user and kept across reloads and days. "Playing" means the clip player reports playback (not paused, finished, buffering-before-first-play or failed). Clicks are silenced within 1 s of playback starting and resume on the original beat grid within 1 s of it stopping; the indicator never stops.
- Q: What does the indicator show? → A: **Default** (Principle V: not color alone, reduced motion). A row of as many marks as beats in the measure, the current one highlighted by fill and shape, the first beat drawn larger, plus the text "beat n of m" available to assistive technology without announcing every beat. With reduced motion, marks change state without animation.
- Q: What if sound cannot play after the unlock attempt? → A: **Derived** (EC-4.11, Principle I) **+ Default** (wording). The metronome shows "on", the indicator keeps beating and a visible, politely announced message says sound could not start and asks the user to check that the device is not muted and press "turn on" again. No error code.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Practice with an accurate metronome (Priority: P1)

A guitarist has a block in focus whose plan turned the metronome on. The tools panel shows a metronome with the current tempo, steps to change it, a tap button, a time signature choice and an on/off control. When on, it clicks once per beat with a distinct first-beat sound and lights a visual indicator with each click, independently of the block timer.

**Why this priority**: Accurate timing is the core of the tool; a metronome that drifts is worse than none (Principle III).

**Independent Test**: Open a block with the metronome on, turn it on at 100 bpm in 4/4 with the timer stopped, and verify click intervals, the accented first beat and the indicator; start and pause the timer and verify the metronome is unaffected.

**Acceptance Scenarios**:

1. **Given** a block with the metronome on in the plan, **When** it gets focus, **Then** the tools panel shows the metronome with tempo, time signature, tap button and an "off" state, and nothing sounds until the user turns it on.
2. **Given** the metronome is off, **When** the user turns it on, **Then** it clicks once per beat, the first beat of each measure sounds distinct from the others, and an indicator lights together with every click, showing which beat of the measure it is in text or shape, not color alone.
3. **Given** a tempo of 100 bpm, **When** the user adjusts it with −5, −1, +1 and +5, **Then** the tempo changes by exactly that step, never goes below 40 or above 240, and the new tempo applies from the next click without stopping the metronome.
4. **Given** the user taps the tap button at a steady pace (at least two taps), **When** they stop, **Then** the tempo is set to the tapped pace rounded to a whole number and limited to 40–240; a pause of more than 2 seconds starts a new tapping sequence.
5. **Given** the time signature options 2/4, 3/4, 4/4 and 6/8, **When** the user picks one, **Then** the measure has 2, 3, 4 or 6 beats respectively, the first beat is accented, and the change takes effect at the next measure start without stopping.
6. **Given** the timer is stopped, **When** the metronome is on, **Then** it keeps clicking; **and given** the timer is running, **when** the metronome is off, **then** the timer is unaffected.
7. **Given** the metronome has been on for 10 minutes at 120 bpm, **When** its click times are measured, **Then** consecutive intervals differ from 500 ms by no more than 5 ms and the total drift from the ideal schedule is under one click (500 ms).

---

### User Story 2 - Start from the last clean tempo (Priority: P1)

When a block opens, the metronome tempo is set from where the guitarist last played the exercise cleanly: the exercise's latest clean tempo, or the block's starting tempo when there is none. The screen says which one it is and shows the block's target.

**Why this priority**: This is how tempo is raised methodically: each session starts where the last clean one ended.

**Independent Test**: With an exercise whose last entry is 92 bpm, open a block of it and confirm the tempo is 92 with a "from your last clean tempo" notice and the target; for an exercise with no entries confirm the block's starting tempo with a "block's starting tempo" notice.

**Acceptance Scenarios**:

1. **Given** the exercise's most recent clean tempo entry is 92 bpm, **When** a block of it gets focus, **Then** the metronome tempo is 92 and the screen states that it came from the last clean tempo (with its date) and shows the block's target tempo.
2. **Given** the exercise has no entries and the block's starting tempo is 80, **When** the block gets focus, **Then** the tempo is 80 and the screen states that it is the block's starting tempo and shows the target.
3. **Given** the metronome is on, **When** the user switches to another block that has the metronome on, **Then** it keeps playing without stopping and changes to the tempo that block would open with (rule above), without losing the beat grid for more than one click.
4. **Given** the metronome is on, **When** the user switches to a block that does not have the metronome on in the plan, **Then** the metronome stops and the tools panel for that block says which tools are on.
5. **Given** the user adjusted the tempo in a block, **When** they stay in that block (including pressing "Log clean tempo"), **Then** the adjusted tempo is kept; only opening or returning to a block re-derives the tempo from the rule above.
6. **Given** the same exercise appears in two blocks, **When** an entry is logged in one, **Then** opening the other uses that entry as its last clean tempo.

---

### User Story 3 - Log and review clean tempos (Priority: P1)

In a block, the guitarist logs the metronome's current tempo as a "clean tempo", sees the exercise's previous entries from oldest to newest with their dates, and deletes an entry made by mistake. The session summary lists the tempos logged that day.

**Why this priority**: The log is the memory that makes the next session start higher; without it the metronome does not serve progress.

**Independent Test**: Log 80, 85 and 90 for one exercise from two different blocks of it, verify the list shows the three oldest to newest, delete 85, reload and verify only 80 and 90 remain, complete the day and verify the summary shows the tempos logged that day.

**Acceptance Scenarios**:

1. **Given** the metronome shows 88 bpm, **When** the user chooses "Log clean tempo", **Then** an entry with the exercise, 88 bpm and the current date and time is added at the end of the exercise's list immediately, even before the server confirms.
2. **Given** an exercise with entries, **When** a block of it is in focus, **Then** all of the exercise's entries are listed from oldest to newest, each with tempo and date (and time), whichever block they were logged from.
3. **Given** an entry made by mistake, **When** the user deletes it, **Then** it disappears from the list immediately and does not return after reload; other entries are unaffected.
4. **Given** the user has logged tempos today, **When** the last block is completed and the summary appears, **Then** it lists the tempos logged that day (exercise name and tempo each) and their count; with none logged, it says so or omits the line.
5. **Given** an exercise with no entries, **When** its block is in focus, **Then** the log area says there are no entries yet and how to add one.
6. **Given** an exercise that is later deleted, **When** its entries are inspected, **Then** they are kept, associated with the name the exercise had when deleted, and are no longer reachable through any block.

---

### User Story 4 - Mute the metronome while a video plays (Priority: P2)

The guitarist can choose to have the metronome silenced automatically while a clip plays in the block's material, and hear it again when the clip stops.

**Why this priority**: Useful when the video has its own pulse; secondary to the core metronome and log.

**Independent Test**: Turn the option on, turn the metronome on, press play on a clip and verify no clicks sound while the visual indicator keeps beating; pause the clip and verify clicks resume on the beat grid.

**Acceptance Scenarios**:

1. **Given** the option is off (default), **When** a clip plays with the metronome on, **Then** both sound.
2. **Given** the option is on, **When** a clip starts playing, **Then** clicks are silent within 1 second while the metronome keeps its schedule and indicator; **When** the clip pauses, ends or the user leaves the block, **Then** clicks resume without a phase shift.
3. **Given** the user set the option, **When** they reload or return another day on the same device, **Then** the option keeps its value.

---

### User Story 5 - Keep working offline, locked audio and two tabs (Priority: P2)

The metronome and the log keep working without connection; logged and deleted entries are sent later without duplicates. When the browser blocks sound, the first tap on "turn on" unlocks it. With the session open in two tabs, no entry is duplicated or lost.

**Why this priority**: Required by Principle I and edge cases EC-4.10 and EC-4.11, but builds on stories 1–3.

**Independent Test**: Go offline, log two tempos and delete one, see them marked pending, reconnect and verify the server list matches exactly; open the session in two tabs, log in each, reload both and verify all entries appear once.

**Acceptance Scenarios**:

1. **Given** the connection drops after the session loaded, **When** the user adjusts, turns the metronome on and off, taps, and logs or deletes entries, **Then** everything keeps working and each logged or deleted entry is marked "pending" in text and announced.
2. **Given** pending entries, **When** the connection returns, **Then** they are sent automatically and in order, markers clear, and none is duplicated or lost, even when the send is repeated or interrupted.
3. **Given** the browser has not yet allowed sound, **When** the user presses "turn on" for the first time, **Then** that tap unlocks audio and the first click sounds; if sound still cannot play, a visible message says so and tells what to do, while the visual indicator keeps running.
4. **Given** the session is open in two tabs, **When** each logs a different entry and one deletes another, **Then** after both are reopened every entry appears exactly once and none is lost; a double tap or retry never creates two entries.

---

### Edge Cases

- Tempo at a limit: "+5" at 238 gives 240; "−5" at 42 gives 40; the buttons for steps that cannot apply are shown as unavailable or clamp to the limit.
- Tap with a single tap, or taps at a pace outside 40–240 bpm: a single tap changes nothing; a pace outside the range is clamped to the nearest limit.
- Tab in background, device busy, video playing: click intervals and drift limits still hold (see success criteria); on return to the foreground the metronome is still on the original schedule rather than restarting.
- Logging the same tempo twice: presses 1 second or more apart create two entries (each is a separate practice fact); a second press within 1 second is ignored; a resend of the same entry stores only one.
- Deleting an entry that is still pending: it is withdrawn locally and never reaches the server. Deleting an entry already deleted in the other tab: no error, nothing is restored.
- Block whose exercise was edited or whose plan changed in another tab: the session reflects it when reopened (as in 006); logged entries are not affected.
- Completed block or timer at 0:00: the metronome and log remain usable.
- Block with the metronome off in the plan: no metronome or log area; the tools panel behaves as in 006 (lists tools on, or says none is on).
- Audio output unavailable on the device: visual indicator and message keep working; no data is lost.
- Leaving the screen or closing the browser with pending entries: warning first, as in 006 for other pending facts.

## Requirements *(mandatory)*

### Functional Requirements

**Metronome**

- **FR-001**: For a block with the metronome on in the plan, the session MUST show the metronome in the tools panel with the current tempo, an on/off control, a tap button and the time signature.
- **FR-002**: The user MUST be able to change the tempo in steps of −5, −1, +1 and +5, within 40 to 240 bpm inclusive; values outside the range MUST NOT be reachable by any control, including tap.
- **FR-003**: The user MUST be able to set the tempo by tapping at the desired pace; at least two taps are needed, the tempo is 60000 ÷ the mean of the most recent intervals (up to the last 4) in the current sequence, rounded to the nearest whole number (half up), limited to 40–240 and applied from the second tap on; a gap of more than 2 seconds starts a new sequence, and a lone tap changes nothing.
- **FR-004**: The user MUST be able to choose the time signature among 2/4, 3/4, 4/4 and 6/8 (4/4 when the screen opens, one choice for the whole screen kept across block switches while it stays open, never saved); each measure has 2, 3, 4 and 6 beats respectively and the tempo is the number of beats per minute.
- **FR-005**: When on, the metronome MUST click once per beat, with a sound on the first beat of each measure that is distinct from the others, and MUST light a visual indicator with each click that also shows the beat position without relying on color.
- **FR-006**: The metronome MUST be independent of the block timer: either may run while the other is stopped, and neither changes the other.
- **FR-007**: Changing tempo or time signature while on MUST NOT stop the metronome; tempo applies from the next click and time signature from the next measure start.
- **FR-008**: Intervals between consecutive clicks MUST NOT vary by more than 5 ms from the interval of the set tempo, including with the tab in the background and with a video playing, and after 10 minutes the total drift from the ideal schedule MUST be less than one click.
- **FR-009**: The visual indicator MUST light together with the click, with no noticeable delay (no more than 20 ms apart from the click).
- **FR-010**: Every time a block gets focus, the tempo MUST start at the exercise's most recent clean tempo (the non-deleted entry with the latest logged date and time, including entries still pending on the device, used as is even above the target); with no entry it MUST start at the block's starting tempo. The screen MUST state which of the two it is ("From your last clean tempo (‹date›)" or "Block's starting tempo") and show "Target: ‹n› bpm" from the block's target tempo. While the block stays in focus the tempo is never re-derived.
- **FR-011**: The metronome MUST be off on the first block opened in the screen. When the user switches to another block with the metronome on in the plan while it is playing, it MUST keep playing and take that block's tempo per FR-010; when the new block does not have the metronome on, it MUST stop, and it stays off when a metronome block later gets focus.
- **FR-012**: When the browser blocks sound, the first press of the control that turns the metronome on MUST unlock audio; if sound still cannot play, the screen MUST show and politely announce that sound could not start and ask the user to check that the device is not muted and press "turn on" again, with no error code, while the metronome stays on and the indicator continues.
- **FR-013**: The user MUST be able to choose, with one switch in the metronome area, to mute the metronome automatically while a video clip of the 007 player is playing (default off, stored on the device per user and kept across reloads and days); while muted by this option the metronome MUST keep its schedule and indicator, and clicks MUST resume on the original beat grid when the clip stops, ends or the block changes. The mute MUST take effect within 1 second of playback starting.
- **FR-014**: The metronome MUST work with no connection once the session has loaded.

**Clean tempo log**

- **FR-015**: In a block with the metronome on, the user MUST be able to log the current tempo as a clean tempo; the entry stores the exercise, the exercise's name, the tempo (whole number, 40–240), the device's date and time at the moment of logging and a unique identity created on the device, and appears in the block's list immediately. The server MUST reject an entry with a tempo outside 40–240 or a time before 2026-01-01 or more than 24 hours in the future.
- **FR-016**: Log entries MUST belong to the exercise, not the block: all blocks of the same exercise show and use the same history.
- **FR-017**: The block MUST list the exercise's entries from oldest to newest, each with tempo, date and time in the user's local time and language.
- **FR-018**: The user MUST be able to delete an entry without a confirmation dialog; it disappears immediately, the deletion is announced, focus moves to the next entry (or to "Log clean tempo" when the list is empty), and it does not return. There is no undo.
- **FR-019**: Logging and deleting MUST be recorded as facts on the device when not yet confirmed, shown as pending in text and announced, sent automatically and in order on reconnection, and MUST NOT be duplicated or lost by retries, double taps, interrupted sends or a second open tab. A press of "Log clean tempo" within 1 second of the previous accepted press in the same tab MUST be ignored; presses 1 second or more apart create separate entries. Changes made in another tab appear when the session is reopened or reloaded; deleting an already deleted entry succeeds silently and never restores it. Warning before closing the browser with pending facts MUST include them.
- **FR-020**: The session summary MUST list all of the user's non-deleted entries (any exercise) whose logged time falls on the session's date in the user's time zone (006 rule), oldest to newest, with exercise name and tempo for each, pending ones marked, and their count with correct plurals; with none it MUST say no tempo was logged today. It MUST reflect logs and deletes made before or while it is shown. Entries logged after midnight in a session started the day before are not listed. The link to Progress remains out of this feature.
- **FR-021**: While an exercise exists its entries MUST be shown under its current name. When it is deleted, its log entries MUST be kept, unlinked from it and identified by the name it had at deletion; they MUST NOT appear in any block or other user's data. A pending log reaching the server after its exercise was deleted MUST be stored the same way with the name it carried.
- **FR-022**: A user MUST be able to read, create or delete only their own log entries; a log for an exercise, or a delete for an entry, that does not belong to the user MUST be rejected with the same outcome as missing data and dropped from the device queue as in 006.

**Accessibility and language**

- **FR-023**: All metronome and log controls MUST be fully operable by keyboard with visible focus, have accessible names, announce toggle state (on/off, time signature chosen) and entry creation/deletion, have touch targets of at least 44 points, and work from 320 to 1920 points wide; no information may depend on color alone; the indicator MUST respect reduced motion (shape or text change instead of animation).
- **FR-024**: Every text, including notices about tempo origin, pending markers, plurals ("1 entry", "3 entries") and dates, MUST come from the Portuguese and English catalogs; user-supplied text such as exercise names MUST be shown as plain text.

### Key Entities

- **Metronome state**: tempo (40–240), time signature (2/4, 3/4, 4/4, 6/8), on/off, current beat; lives on the device and is never sent to the server.
- **Mute-during-video preference**: the user's on/off choice for FR-013, kept on the device per user.
- **Clean tempo entry**: one record per logged tempo — owner, exercise reference (cleared when the exercise is deleted), exercise name (the name at deletion once deleted), tempo, device date and time of logging, and a unique identity created on the device that makes resending safe. Belongs to the exercise.
- **Pending fact (tempo logged / tempo entry deleted)**: a log or delete action not yet confirmed, kept on the device with a unique identity (extends the pending facts of 006).
- **Session summary tempo line**: the entries logged on the session's day.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: At every supported tempo, over a 10-minute run, every interval between consecutive clicks is within 5 ms of the set interval and the total drift is under one click, including with the tab in the background and a video playing (verified by automated simulated-clock tests and by a documented measurement procedure with recorded results, per Principle III).
- **SC-002**: A guitarist can open a block, see the starting tempo and its origin, turn the metronome on and hear the first click in at most 2 interactions from the block being in focus.
- **SC-003**: The visual indicator and the click are never more than 20 ms apart in the measured run.
- **SC-004**: 100% of logged entries are shown on any other block of the same exercise and survive reload; across offline use, retries and two open tabs, 0 entries are duplicated or lost in the acceptance scenarios.
- **SC-005**: In the acceptance scenario with a last entry of 92 bpm, 100% of block openings start at 92 with the origin and target shown; with no entry, 100% start at the block's starting tempo.
- **SC-006**: Muting during a video takes effect within 1 second of playback starting and clicks resume on the original beat grid.
- **SC-007**: All metronome and log functions can be operated by keyboard alone and pass the product's accessibility and bilingual checks at 320 and 1920 points wide.

## Assumptions

- **Scope**: the Progress screen with per-exercise evolution, the tuner, other tools, audio material and tablature are out of scope; the summary shows tempos logged that day but not the Progress link.
- **Log availability**: the log (log button, history, delete) is shown in blocks with the metronome on in the plan, as part of the metronome tool; blocks without it keep the tools panel of 006.
- **Beat definition**: one click per beat of the chosen signature (6 clicks per measure in 6/8); tempo is clicks per minute.
- **Block switch without metronome**: switching to a block with no metronome stops it, since its tool is off there.
- **Day of an entry**: "logged that day" follows the same calendar-day rule as the session in 006; times display in the user's local zone.
- **Offline deletes**: deleting is queued like logging (same pending/resend rules); an entry that was never sent is simply withdrawn.
- **Device preferences**: the mute-during-video choice is stored on the device, not on the server.
- **Dependencies**: relies on the daily session (006: block focus, timer, tools panel, summary, pending-facts queue) and on the clip player (007) reporting when a clip is playing.
- **Precision limits** (5 ms, one click in 10 minutes, 1 s video start/stop) are accepted as acceptance criteria per the constitution (Principle III, Q-15).
