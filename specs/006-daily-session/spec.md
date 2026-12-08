# Feature Specification: Day's practice session

**Feature Branch**: `feature/006-daily-session`

**Created**: 2026-12-08

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/001-mvp/006-daily-session.md (id 006, daily-session)."

## Clarifications

Sources: constitution v1.2.0, breakdown `001-mvp/006-daily-session.md`, product spec (FR-9.1–9.9, FR-9.18–9.21, DM-9, DM-10, EC-4, EC-5, NFR-9, J-5, A-8, Q-17) and delivered specs 001–005. **Derived** = settled by a source; **Default** = conventional choice made here so planning is not blocked.

- Q: Which blocks make up the session and in what order? → A: **Derived** (FR-9.1). Today's blocks in the user's single plan, in plan order, where "today" is the current day in the user's time zone (same zone rule as the Plan screen: the browser's zone, America/Sao_Paulo if none or unknown). "Practice" opens this session directly; there is nothing to configure first. Without a plan, the screen says there is no plan yet and links to the Plan screen.
- Q: Does practicing another day's blocks count, and can there be several completed sessions per day (Q-17)? → A: **Derived** (EC-7.7: "the minutes add up on the day they were practiced", which presupposes two sessions on one day) **+ Default** (Q-17 is still formally open in the product spec). A session is identified by the day whose blocks are practiced and by the day it started. A session practiced for another day is recorded on the day it was practiced (the real calendar day it started), not on the day whose blocks were used. More than one completed session per day is allowed: each completion is stored as its own record, and minutes add up on that day. Testable: complete today's session, then complete a second one for another day's blocks the same day → two records on today's date.
- Q: What is the state of a block? → A: **Derived** (FR-9.4, J-5 state diagram: "InProgress → Pending: user goes to another block"). *In progress* = the block in focus when it is not completed; *pending* = any other block not completed, including one left with part of its time elapsed (its remaining time is kept and shown in the list next to the duration, e.g. "4:00 left"); *completed*. So at most one block is in progress at a time. The state is always shown as text as well as color/icon. Exactly one block is in focus at a time; on first opening of the day it is the first pending block (the first block if none is pending); on returning the same day it is the block that was in focus.
- Q: Which calendar day does an open session belong to? → A: **Derived** (EC-4.9) **+ Default** (when it is fixed). The session's date is "today" in the user's time zone at the moment the Practice screen loads, and it stays fixed while that screen remains open — unlike the Plan screen (005), it is **not** recomputed on reconnection, so a session open across midnight keeps its start date for its state and its record. Reloading or reopening the screen after midnight computes the new day and starts that day's session from scratch. Testable: load at 23:50, lose and regain connection at 00:05, complete the last block at 00:10 → recorded on the previous date.
- Q: When is the day's state saved? → A: **Default** (FR-9.20 says "preserved"; saving on each state-changing action is the conventional choice). The state is saved on every start, pause, block selection, "Complete block", "Restart timer", on reaching zero, and when the page is hidden or closed. If the moment of leaving could not be saved (e.g. the browser crashed), the last saved remaining time is restored. A running timer is never restored with more time than it actually had.
- Q: How does a completed block, or a block left at 0:00, behave when selected? → A: **Default** (follows FR-9.7 and FR-9.8). A completed block shows "Completed" and offers "Restart timer"; start is unavailable until it is restarted. A pending block whose timer reached 0:00 and was left without acting shows 0:00 and, when selected again, shows the "Complete block" / "Restart timer" choice again without replaying the sound; start is unavailable at 0:00.
- Q: What does the header's progress show? → A: **Derived** (FR-9.2). The day's name and date, the number of blocks, total minutes (sum of block durations) and a progress bar whose value is minutes of completed blocks over total minutes, with a text equivalent (e.g. "30 of 60 min") and an accessible progress value. Restarting a completed block lowers it.
- Q: How does the timer behave? → A: **Derived** (FR-9.6, FR-9.7, NFR-9.3) **+ Default** (display). Each block has a countdown starting at the block's duration, shown as minutes and seconds, with start, pause and "Restart timer". Switching blocks pauses a running timer and keeps its remaining time; returning to the block shows the same remaining time. "Restart timer" sets remaining time back to the full duration, pauses it, and clears the block's completed state. The timer is based on elapsed real time, not on counting screen updates, so it shows the correct time after the tab was in the background or the screen was locked (drift at most 1 second after 10 minutes).
- Q: What happens at zero? → A: **Derived** (FR-9.8, EC-4.8, EC-4.11) **+ Default** (wording). The timer stops at 0:00, a sound plays (also with the tab in the background) and a visible message offers "Complete block" or "Restart timer"; the message is announced to screen readers. If the browser blocks the sound, the visible and announced message still appear. A first tap on start unlocks sound. Reaching zero does not complete the block by itself.
- Q: How do completing, skipping and selecting blocks work? → A: **Derived** (FR-9.9). "Complete block" marks the block in focus completed (also before time runs out) and moves focus to the next pending block after it in plan order, wrapping to the first earlier pending block if none follows. The user can select any block at any time; leaving a block without completing keeps it pending (skip). Selecting a completed block shows it with "Restart timer" available.
- Q: What is the summary and when does it appear? → A: **Derived** (FR-9.18, EC-4.2) **+ Default** (tempos). When the last pending block is completed, the summary replaces the focus area, showing blocks completed and minutes, and links to the Plan; the link to Progress and the tempos-logged line are not shown in this feature because those screens and the tempo log come later (007/008 and the progress wave). If all blocks are already completed on opening, the session opens on the summary, and the user can pick a block to restart it, which returns the session to the in-progress view.
- Q: What is recorded as the completed session, and how often? → A: **Derived** (FR-9.19, DM-10, FR-9.2). One record per completion with: user, the session's date (see "Which calendar day" above), minutes (sum of the full planned durations of the completed blocks — a block completed early still counts its full duration, as in the header progress) and number of blocks, plus a reference to the plan. Completing the last pending block records it once; repeated delivery of the same completion (resend, double tap, second tab) never creates a second record.
- Q: What is recorded when a finished day is re-completed after "Restart timer" (or after new blocks are added to it)? → A: **Resolved by product owner (clarify round 1, option A).** Each time the day becomes fully completed again, a **new** record is created counting **only the blocks completed since the previous record** of that day's session: their number and the sum of their full planned durations. The earlier record is kept unchanged; records are never edited after they are written. To support this, the day's session state remembers, for each block, whether its completion has already been counted in a record; "Restart timer" clears that mark for the block. Testable: finish a 60-minute day (record 1: all blocks, 60 min), restart one 5-minute block and complete it → record 2 with 1 block, 5 min; record 1 unchanged; that day totals 2 sessions and 65 min. Likewise, adding a 10-minute block to a finished day and completing it → a new record with 1 block, 10 min. Repeated delivery of the same re-completion still records once.
- Q: What if the day becomes fully completed without a "Complete block" action (pending blocks removed from the plan)? → A: **Default** (a session is complete when all its blocks are completed). When the session is reopened and every remaining block is already completed but this day's session has no record yet, the session opens on the summary and the completion is recorded then, once, with the remaining completed blocks not yet counted in an earlier record (if all of them were already counted, nothing new is recorded). If removal leaves the day with no blocks, the rest-day notice shows and nothing is recorded.
- Q: Can another day's blocks be practiced when today has blocks, and what reopens on a rest day? → A: **Derived** (FR-9.3, J-5 1a: offered on a rest day) **+ Default**. The choice of another day is offered only when today has no blocks. On a rest day, after the user chooses a day, returning the same day reopens that chosen day's session where they stopped, with a "Choose another day" action that returns to the rest-day notice; each chosen day keeps its own state for that date.
- Q: What state is kept if the user leaves and returns? → A: **Derived** (FR-9.20, DM-9). The day's session state — each block's remaining time and whether it is completed, and which block was in focus — is saved as the user practices and kept for that date, one per user, date and practiced weekday (normally today's weekday; another weekday only via the rest-day choice). Returning the same day continues where they stopped; a timer that was running when they left is restored paused with the time that remained when they left (it does not keep counting while the screen is closed). From the next day the session starts from scratch and the previous day's state is discarded.
- Q: What if the session crosses midnight? → A: **Derived** (EC-4.9). The session stays the one for the day it started: its blocks, state and recorded date do not change at midnight.
- Q: What if the plan changes during the session? → A: **Derived** (FR-9.21, EC-4.12). The session reflects the plan when it is reopened (reloaded or visited again), not live: blocks added to the day appear as pending, blocks removed drop out (with their saved state), and edited exercise data (name, instructions, material) and block data (duration, notes) show their current values. A block whose duration changed keeps its completed state, and an unfinished one's remaining time is limited to the new duration.
- Q: What does a rest day show? → A: **Derived** (FR-9.3, A-8, EC-4.1). If today has no blocks the session says it is a rest day and offers the seven days of the week (days with blocks marked, empty ones unavailable) to practice another day's blocks. Choosing a day builds the session from that day's blocks; its state is kept separately per practiced day.
- Q: What does the block in focus show? → A: **Derived** (FR-9.5). Category (color plus name), duration, exercise name, exercise instructions (plain text, line breaks kept), and block notes if any. Exercise material (tablature, video, audio) is not part of this feature, so no material section appears.
- Q: What does the tools panel show? → A: **Derived** (EC-4.3) **+ Default**. A panel for the block in focus lists tools turned on for that block; this wave has no tool available to run, so the panel lists which are on by name and notes that they arrive later. When none is on, it says no tool is turned on and points to where to turn one on in the plan (link to the Plan screen).
- Q: What happens when the connection drops? → A: **Derived** (Principle I, EC-5.1, EC-5.3). Once the session has loaded, timer, instructions and notes keep working with no connection. Facts produced — block completed or restarted, session completed, state of the day — are kept on the device, marked "pending" (icon plus text) and announced, then sent automatically when the connection returns, in order, without duplicating or losing any. Closing the browser with pending facts triggers a warning first; pending facts stay on the device and are sent the next time the product opens. Messages say what happened and what to do, without error codes. Opening the product without a connection is out of scope (EC-5.4).
- Q: Two tabs on the same day? → A: **Derived** (EC-4.10). The most recent state wins when the session is reopened; a completion is never recorded twice.
- Q: How fast must it open? → A: **Derived** (breakdown). The session is usable (focus block shown, timer startable) within 2 seconds of opening on a typical connection for a day with up to 30 blocks.
- Q: Who can see or change a session? → A: **Derived** (Principle II). Only its owner; another user's data gets the same not-found outcome as missing data. Sign-in is required (002 behavior). Exercise text and notes are shown as plain text (Principle IV).
- Q: Languages and accessibility? → A: **Derived** (Principle V; only pt-BR texts ship until English is added). All strings, including state names, timer announcements, plurals and messages, come from the text catalog. Every control is keyboard-operable with visible focus and accessible names; the selected block, timer state and toggles are announced; touch targets at least 44 points; layout works from 320 to 1920 points; reduced motion disables transitions; contrast at least 4.5:1.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Practice today's blocks with a timer (Priority: P1)

A guitarist taps "Practice". The session is built from today's blocks in plan order. The header shows the day, number of blocks, total minutes and progress. The list shows each block with name, category, duration and state. The first pending block is in focus with category, duration, name, instructions and notes. They start the timer, practice, and complete the block; focus moves to the next pending block. When the last pending block is completed, the summary appears and the session is recorded.

**Why this priority**: This is the product's reason to exist: sitting down and practicing without deciding anything.

**Independent Test**: With a plan whose today has three blocks (10, 15 and 5 min), open Practice, start and pause the timer, complete block 1, skip block 2 by selecting block 3 and completing it, return to block 2 and complete it; verify the summary shows 3 blocks and 30 minutes and exactly one session record exists with today's date.

**Acceptance Scenarios**:

1. **Given** today has blocks, **When** the user opens Practice, **Then** the session lists them in plan order with name, category, duration and a text state, the header shows day, block count, total minutes and a progress bar at 0, and the first pending block is in focus; it is usable within 2 seconds.
2. **Given** a block in focus, **When** the user starts the timer, **Then** it counts down from the block's duration; pausing stops it and keeps the remaining time.
3. **Given** a running timer, **When** the user selects another block, **Then** the timer pauses and keeps its remaining time, and returning to the block shows that same time.
4. **Given** a block with time left, **When** the user chooses "Complete block", **Then** it is marked completed, progress rises by its duration, and focus moves to the next pending block.
5. **Given** a block in focus, **When** the user selects another block without completing it, **Then** the first stays pending and can be returned to.
6. **Given** the timer reaches zero, **When** this happens, **Then** a sound plays, a message announced to screen readers offers "Complete block" or "Restart timer", and the block is not completed until the user acts; if sound is blocked the message still appears.
7. **Given** a completed block or a partly elapsed one, **When** the user chooses "Restart timer", **Then** the remaining time returns to the full duration and the block is no longer completed.
8. **Given** the last pending block is completed, **When** that happens, **Then** the summary shows blocks and minutes with a link to the Plan, and one session is recorded with date, minutes and number of blocks.
9. **Given** the block in focus has instructions and notes, **When** it is shown, **Then** both appear as plain text; a block with no notes shows none.
10. **Given** the tab was in the background or the screen was locked for 3 minutes with the timer running, **When** the user returns, **Then** the timer shows the time remaining minus those 3 minutes.

---

### User Story 2 - Leave and come back, the plan changes, the connection drops (Priority: P2)

The guitarist may leave mid-session, return later the same day, edit the plan in between, or lose connection. The session keeps their progress and never blocks practice.

**Why this priority**: Real practice is interrupted; losing progress or stalling on a network drop would defeat the product (Principle I).

**Independent Test**: Complete one of three blocks, partly run another, close the page, reopen the same day and verify the state; add and remove blocks in the plan and reopen; go offline, complete a block, go online and verify it is saved once.

**Acceptance Scenarios**:

1. **Given** one block completed and another with 4 minutes left, **When** the user leaves and returns the same day, **Then** the completed block is completed, the other shows 4 minutes left (paused), and the earlier block in focus is again in focus.
2. **Given** saved state from yesterday, **When** the user opens Practice today, **Then** all blocks are pending with full durations.
3. **Given** a session started at 23:50 and still open at 00:10, **When** the user completes the last block, **Then** the session is recorded on the day it started.
4. **Given** a session in progress, **When** blocks are added and removed in the plan and the session is reopened, **Then** added blocks appear as pending and removed blocks are gone, keeping the others' state.
5. **Given** the connection drops after the session loaded, **When** the user continues, **Then** timer, instructions and notes keep working, and completions show as pending with a visible text marker and an announced message.
6. **Given** pending completions, **When** the connection returns, **Then** they are sent in order automatically, markers clear, and no completion or session is duplicated or lost.
7. **Given** pending facts, **When** the user tries to close the browser, **Then** they are warned first; unsent facts remain on the device and are sent on the next opening.
8. **Given** the session open in two tabs, **When** it is reopened, **Then** the most recent state is shown and the completion is recorded once.
9. **Given** the screen loaded at 23:50 and the connection drops and returns at 00:05, **When** the user completes the last block at 00:10, **Then** the session keeps its previous-day blocks and state and is recorded on the previous date.

---

### User Story 3 - Rest day, already finished, no tool (Priority: P3)

Special openings: today has no blocks, every block is already completed, or a block has no tool turned on.

**Why this priority**: These make the session understandable at the edges but do not block the main flow.

**Independent Test**: With an empty today, open Practice and practice another day's blocks; with all of today's blocks completed, open Practice and restart one; open a block with no tools and read the panel.

**Acceptance Scenarios**:

1. **Given** today has no blocks, **When** the user opens Practice, **Then** the session says it is a rest day and offers the week's days; choosing one with blocks starts a session with that day's blocks.
2. **Given** a plan with all seven days empty, **When** Practice opens, **Then** the rest-day notice shows and no day can be chosen to practice, with a link to the Plan.
3. **Given** no plan exists, **When** the user opens Practice, **Then** a message says so and links to the Plan screen.
4. **Given** another day's session is completed on a day that already has a completed session, **When** it is recorded, **Then** both are kept and that day's minutes add up.
5. **Given** all blocks are already completed, **When** the session opens, **Then** it shows the summary, and restarting a block returns to the in-progress view with that block pending.
6. **Given** the block in focus has no tool on, **When** the tools panel is shown, **Then** it says no tool is on and links to where to turn one on in the plan.
7. **Given** a day with two blocks, one completed, and the other removed from the plan, **When** the session is reopened, **Then** it opens on the summary and one session is recorded with the remaining block.
8. **Given** a rest day on which the user chose Wednesday's blocks and left, **When** they return the same day, **Then** Wednesday's session reopens where they stopped, with an action to choose another day.
9. **Given** a finished 60-minute day already recorded, **When** the user restarts one 5-minute block from the summary and completes it again, **Then** a second record is stored with 1 block and 5 minutes, the first record is unchanged, and the day totals 2 sessions and 65 minutes.

---

### Edge Cases

- A block's duration changes in the plan after part of it was timed: remaining time is capped to the new duration; completed stays completed.
- The user restarts a completed block after the summary: the session returns to in-progress and the earlier record is kept; completing it again adds a new record with only the re-completed blocks (count and full planned minutes).
- The connection drops and returns across midnight while the session is open: the session's date does not change.
- A block left at 0:00 without acting and selected again: shows the complete/restart choice, no repeated sound.
- Completing a block twice (double tap, resend): counts once.
- The browser blocks sound: the visible, announced message still appears.
- A day with 30 blocks: list scrolls and stays usable within 2 seconds.
- The exercise of a block was edited in another tab: updated text shows when the session is reopened.
- Exercise instructions or notes contain markup: shown as plain text.
- Another user's plan or session is requested: not found, same as missing.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: "Practice" MUST build the session from the current day's blocks in the user's plan, in plan order, with no setup; with no plan it MUST say so and link to the Plan.
- **FR-002**: The header MUST show the day, number of blocks, total minutes and a progress bar (completed minutes over total) with a text equivalent.
- **FR-003**: The block list MUST show each block's name, category, duration and state (pending, in progress, completed) as text as well as color, and the user MUST be able to select any block. Only the block in focus, if not completed, is in progress; a block left with elapsed time is pending and shows its remaining time.
- **FR-004**: The block in focus MUST show category, duration, name, exercise instructions and block notes (if any), as plain text.
- **FR-005**: Each block MUST have a countdown timer starting at its duration that the user can start and pause; switching blocks MUST pause it and keep the remaining time.
- **FR-006**: "Restart timer" MUST reset the block's time to its duration and clear its completed state.
- **FR-007**: At zero the system MUST play a sound and show a message, announced to screen readers, offering to complete the block or restart the timer; it MUST NOT complete the block by itself, and the message MUST appear even if the sound cannot play.
- **FR-008**: "Complete block" MUST mark the block completed, allowed before time runs out, and move focus to the next pending block; the user MUST be able to skip a block by selecting another without completing it.
- **FR-009**: The timer MUST show correct time after the tab was in the background or the screen locked, and MUST work with no connection once loaded.
- **FR-010**: When the last pending block is completed, the system MUST show a summary (blocks, minutes, link to the Plan) and store one completed session with date, minutes (full planned durations of the completed blocks) and number of blocks, exactly once per completion. When the day is fully completed again after a restart or after blocks were added, the system MUST store a new record counting only the blocks completed since the previous record, and MUST NOT modify earlier records. A day found fully completed on reopening with completed blocks not yet counted MUST be recorded once at that moment, counting only those blocks.
- **FR-011**: The system MUST preserve the day's session state (completed blocks, remaining time, block in focus) when the user leaves and returns the same day, and MUST start from scratch the next day.
- **FR-012**: The session's date MUST be today in the user's time zone when the Practice screen loads, MUST NOT change while the screen stays open (including on reconnection), and a session crossing midnight MUST be recorded on that date.
- **FR-022**: The day's state MUST be saved on every start, pause, selection, completion, restart, reaching zero and page hide/close; a timer running when the user left MUST be restored paused with no more time than it actually had.
- **FR-023**: A completed block MUST offer "Restart timer" and MUST NOT be startable until restarted; a pending block at 0:00 MUST show the complete/restart choice when selected again, without replaying the sound.
- **FR-024**: Choosing another day's blocks MUST be offered only when today has no blocks; returning the same day MUST reopen the chosen day's session, with an action to choose another day.
- **FR-013**: On reopening, the session MUST add blocks added to the plan as pending and drop removed ones, and show current exercise and block data.
- **FR-014**: When the current day has no blocks the session MUST say it is a rest day and offer to practice another day's blocks; such a session MUST be recorded on the day it was practiced, and several completed sessions per day MUST be allowed, with minutes adding up.
- **FR-015**: When all blocks are already completed on opening, the session MUST open on the summary and allow restarting blocks.
- **FR-016**: The tools panel MUST list tools on for the block in focus; when none is on it MUST say so and point to where to turn one on in the plan.
- **FR-017**: Facts produced during the session (block completed or restarted, session completed, day's state) MUST be kept on the device when not confirmed, shown as pending in text, and resent automatically and in order on reconnection, never duplicated or lost; the user MUST be warned before closing the browser with pending facts.
- **FR-018**: Messages about failures MUST say what happened and what to do, with no error codes.
- **FR-019**: Only the owner MUST be able to read or change a session; others get the same not-found outcome as missing data.
- **FR-020**: All text MUST come from the text catalog; the session MUST meet the accessibility rules of the constitution (keyboard operation, visible focus, accessible names, announced state and messages, 44-point targets, 320–1920 points, reduced motion, no color-only information).
- **FR-021**: The session MUST be usable within 2 seconds of opening.

### Key Entities *(include if feature involves data)*

- **Day's session state**: One per user, date and practiced weekday; refers to the plan; for each block, remaining time, whether it is completed and whether that completion has already been counted in a completed-session record; which block is in focus. Discarded when the day ends.
- **Completed session**: A durable record per completion with user, the session's date (user's time zone, fixed at screen load), minutes (sum of the full planned durations of the blocks it counts), number of blocks and a reference to the plan (which may later no longer exist). Several per day are allowed; a re-completion record counts only blocks completed since the previous record, and records are never modified once written.
- **Pending fact**: A change produced during practice not yet confirmed as stored, kept on the device with a unique identity so resending never duplicates it.
- **Block (existing)**: Plan block with exercise, duration, notes and tools, as defined by the weekly plan.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: From tapping "Practice", a user with a plan sees the focus block with a startable timer in under 2 seconds in 95% of openings.
- **SC-002**: A user can start practicing today's first block with at most 2 actions after opening the product (open Practice, start timer).
- **SC-003**: After a timer runs for 10 minutes, including with the tab in the background or the screen locked for part of it, the displayed time differs from real elapsed time by at most 1 second.
- **SC-004**: 100% of block completions and finished sessions made offline are stored exactly once after reconnection, with no duplicates and none lost.
- **SC-005**: Leaving and returning the same day restores 100% of completed blocks and remaining times; opening the next day shows all blocks pending.
- **SC-006**: Every state, message and control in the session can be understood and operated with keyboard and screen reader alone, with no information given by color only.
- **SC-007**: A session that finishes after midnight is recorded on its start date in 100% of cases.

## Assumptions

- Users have a plan from 005-weekly-plan; "today" uses the browser's time zone, defaulting to America/Sao_Paulo.
- Only pt-BR texts ship in this feature; adding English requires only new texts.
- Video player, metronome, tempo logging and other tools (007, 008 and later waves), the Progress screen and exercise material are out of scope; the summary therefore omits the tempo line and the Progress link.
- Q-17 is resolved provisionally (from EC-7.7): a session counts on the day it is practiced and several per day are allowed; the product owner may revisit it. Re-completion after a restart creates a new record counting only the newly completed blocks (product owner, clarify round 1).
- A running timer is saved and restored paused when the user leaves; it does not keep counting while the screen is closed.
- Offline support covers a session already loaded; opening the product offline is out of scope.
- Sessions are for a single plan per user, as delivered by 005.
