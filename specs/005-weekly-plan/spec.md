# Feature Specification: Weekly plan in blocks

**Feature Branch**: `feature/005-weekly-plan`

**Created**: 2026-12-08

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/001-mvp/005-weekly-plan.md (id 005, weekly-plan)."

## Clarifications

### Session 2026-12-08 (clarify reviewer)

Sources: constitution v1.2.0, breakdown `001-mvp/005-weekly-plan.md`, product spec (FR-8, DM-7, DM-8, DR-1–DR-3, DR-8, EC-3, EC-5), and the delivered specs 001–003. **Derived** = settled by a source; **Default** = conventional choice made by the reviewer.

- Q: What does "create an empty plan" create, and can it happen twice? → A: **Derived** (breakdown, DR-1, DM-7) **+ Default** (name). One action, "Create empty plan", creates the user's single plan with origin "own", seven rest days, and the fixed name "My plan" taken from the catalog at creation. The name is not shown as editable (renaming is out of scope). Creating is idempotent: a second create request (double click, second tab) leaves the user with exactly one plan and shows that plan. Testable: trigger create twice → one plan.
- Q: How is "today" determined? → A: **Derived** (FR-8.6, DR-8: week starts Monday, "today" in the user's time zone) **+ Default** (source of the zone). The user's time zone is the one reported by their browser when the Plan screen loads; if the browser reports none or an unknown zone, America/Sao_Paulo is used (the product's default locale is pt-BR). The zone is not stored on the account in this feature. "Today" is computed when the screen loads and again on reconnection; it does not move while the screen stays open across midnight. Testable: browser zone UTC−3 at 2026-12-08 01:00 UTC → Monday 2026-12-07 is marked today.
- Q: Which day is selected on load, and how does selecting a block relate to the selected day? → A: **Default.** On load, today's day is selected and no block is selected. Selecting a block also makes that block's day the selected day. Selecting another day clears the block selection. Selection is not stored.
- Q: Which duration values are valid for a block? → A: **Derived** (FR-8.11, DM-8, 003 FR-008 for the same field on the exercise). Whole minutes in {5, 10, …, 120}, the same set as the exercise default it starts from. 0, 3, 7 and 125 are refused.
- Q: Which tempo values are valid, and must start ≤ target? → A: **Derived** (FR-8.11) **+ Default** (independence, following 003's decision for the same pair). Whole numbers from 40 to 240 bpm inclusive, validated independently; starting tempo higher than or equal to target is accepted. 39, 241 and 60.5 are refused.
- Q: What happens to an invalid value? → A: **Default.** It is refused with a message next to the field naming the allowed range (catalog text). Nothing is stored for that field, the block keeps its last valid value, and totals use the last valid value. A refused value is a validation error, not an "unsaved" change, and is never resent.
- Q: What are a block's tools in this wave, and what are they on a new block? → A: **Derived** (breakdown: "in this wave, the metronome"; DM-8; EC-4.3) **+ Default** (initial state). The stored tool set accepts the four DM-8 values (metronome, tuner, fretboard & scales, recorder), but only the metronome toggle is shown and accepted from the screen in this feature; other values sent to the server are refused. A new block starts with no tool on. Duplicating copies the tool set.
- Q: What are the limits on notes? → A: **Default** (Q-4 still open). Notes are optional free text up to 2,000 characters, stored as typed (line breaks kept), shown as plain text. Longer input is refused with a message by the field. Notes are saved automatically after the user stops typing for 1 second or leaves the field, with no save action.
- Q: Is there a limit on blocks? → A: **Default** (Q-4 still open; bound abuse at the target scale). At most 30 blocks per day. Adding or duplicating into a full day is refused with a message saying the day is full; moving a block into a full day is unavailable (disabled and announced). No other limit.
- Q: What do the selected block's category and name show when the exercise changes? → A: **Derived** (DM-8 references the exercise; FR-8.12). Category and name always come from the referenced exercise, so renaming or recategorizing the exercise shows on every block that uses it. Duration, tempos, notes and tools belong to the block and never change when the exercise's defaults change.
- Q: How are moves and duplication defined exactly? → A: **Derived** (FR-8.15–FR-8.17, EC-3.3, EC-3.4). "Move up"/"Move down" swap the block with its neighbor in the same day. "Previous day"/"Next day" put the block at the end of the adjacent day; the block stays selected and its day becomes the selected day. Unavailable: "Previous day" for any block on Monday; "Next day" for any block on Sunday; "Move up" for the first block of a day; "Move down" for the last block of a day; so a day's only block has both up and down unavailable. The week does not wrap around (Sunday does not lead to Monday). Duplicate inserts a copy (same exercise, duration, tempos, notes, tools) directly below the original and selects the copy.
- Q: Does removing a block ask for confirmation? → A: **Derived** (FR-8.18 names no confirmation, while FR-8.3 does for plans) **+ Default** (aftermath). Removal is immediate, with no confirmation and no undo. Afterwards no block is selected, the block's day stays selected, and keyboard focus moves to that day.
- Q: How are totals shown? → A: **Derived** (FR-8.7, EC-3.5) **+ Default** (format, threshold). Each day's total and the week total are the sums of block durations, shown as "Y min" below 60 and "X h Y min" from 60 on (catalog text with plurals). "Days with study" counts days with at least one block (0–7). A day whose total is strictly greater than 240 minutes gets a highlighted total with an icon and a visible text such as "over 4 h" (never color alone); exactly 240 is not highlighted. Nothing is blocked.
- Q: How does the library panel behave? → A: **Derived** (FR-8.10, 003 clarifications on search and filter). Same matching as the Exercises screen: name-only substring search ignoring case, accents and surrounding whitespace; a single-choice category filter with "All categories" as initial value; both combine; alphabetical order. Each item shows name, category (color plus name) and default duration, and is activated by click, tap or keyboard (Enter/Space) with an accessible name stating the exercise and the target day (e.g., "Add Major scales to Wednesday"). With no exercises, the panel invites the user to create one. With no matches, it says so and offers "Clear filters". On wide screens the panel sits beside the week; below about 1024 points it sits below the week.
- Q: Where does the "create exercise" shortcut lead? → A: **Default.** It opens the existing "New exercise" editor. After saving or cancelling, the user returns to the Plan screen, where the new exercise is listed in the library. No block is created automatically.
- Q: How does saving work, and what does "unsaved" mean? → A: **Derived** (FR-8.21, EC-3.8, EC-5.2, Principle I) **+ Default** (mechanism). Every change is shown on screen immediately and sent in the background. A change is "unsaved" when it has not been confirmed by the server because the connection is down or the server failed (not because it was invalid). Unsaved changes stay on screen, each affected block and day shows a visible "not saved" marker (icon plus text), and a status message (announced) says what happened and that the change will be resent. Unsaved changes are resent automatically in the order they were made: as soon as the connection returns and, while connected after a server failure, at increasing intervals of at most 30 seconds. Each change carries a unique identifier so the server applies it at most once, so a resend never duplicates a block. When all are confirmed, the markers and message clear.
- Q: Are unsaved plan changes kept on the device after the page is closed? → A: **Derived** (constitution Technology Stack: the device queue covers practice facts — block completed, tempo logged, session completed, day's state — and plans have the server as source of truth; breakdown: "the user is warned if they try to leave") **+ Default.** No. Unsaved plan changes live only in the open Plan screen. Leaving the screen (in-product navigation, including "Practice today" and the library shortcut) or closing/reloading the browser while any change is unsaved triggers a warning first; if the user leaves anyway, those changes are lost. Without unsaved changes, no warning appears.
- Q: What if the plan was changed elsewhere (another tab or device) or a resent change targets a block that no longer exists? → A: **Default.** Edits to the same block field: last write wins. Positional changes (move, duplicate, add) apply to the order stored at the time they reach the server. A change whose block or exercise no longer exists is discarded with a notice that the item was removed elsewhere; it is not retried. The screen shows the stored state of other tabs' changes on the next load or reconnection.
- Q: What does "Practice today" do in this wave? → A: **Derived** (FR-8.22, breakdown 006-daily-session builds the session). It navigates to the Practice destination (the existing Practice address). The session content, including the rest-day notice (FR-9.3, EC-3.2), is delivered by 006; this feature does not change the Practice screen. It is always available when a plan exists, even if today is a rest day.
- Q: How does exercise deletion behave with blocks? → A: **Derived** (FR-2.9, DR-3, breakdown scenario, 003 FR-015). The existing delete confirmation in the exercise editor gains, when the exercise is used in N ≥ 1 blocks of the user's plan, the sentence "used in N blocks" (catalog plurals: "used in 1 block"). Confirming deletes the exercise and exactly those N blocks together (all or nothing). With N = 0 the confirmation is unchanged. The count is computed when the confirmation opens; if it changed by the time the user confirms, all blocks using the exercise at that moment are removed.
- Q: Who can see and change a plan and its blocks? → A: **Derived** (Principle II, NFR-3.3, DR-2). Only its owner. Every read and change checks that the plan belongs to the signed-in user and that a block's exercise belongs to the same user; another user's or a missing plan, block or exercise gives the same not-found outcome. The Plan screen requires sign-in (002 behavior).
- Q: Which languages and accessibility rules apply? → A: **Derived** (001 clarification: only pt-BR ships until 005-account-and-languages/001-english-interface; Principle V). Every string, including accessible names, totals, plurals, markers and messages, comes from the text catalog; only pt-BR texts ship in this feature, and adding English requires only texts. Every control is keyboard-operable with visible focus and an accessible name; the selected day and block, today marker, toggles and unavailable actions are announced; status and error messages are announced; touch targets are at least 44 points; layout works from 320 to 1920 points wide; reduced motion disables transitions.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Create a plan and build the week from the library (Priority: P1)

A guitarist with no plan opens the Plan screen and is offered to create an empty plan. Once created, the screen shows the week, Monday to Sunday, with today marked in the user's time zone. The exercise library sits alongside, with search by name, a category filter and a shortcut to create a new exercise. The user selects a day and activates an exercise; a block is created at the end of that day and becomes the selected block. The screen shows the total minutes for the week, the number of days with study, and each day's total, all updated on every change. A day with no blocks shows as a rest day.

**Why this priority**: Without a plan and blocks there is no routine; this is the core of the feature and the entry point for practice sessions.

**Independent Test**: Sign in with an exercise in the library and no plan, create an empty plan, select Wednesday, activate the exercise twice, and verify two blocks at the end of Wednesday, updated totals, and six rest days.

**Acceptance Scenarios**:

1. **Given** a user with no plan, **When** they open the Plan screen, **Then** they see an empty state offering to create an empty plan, and creating it shows seven rest days with today selected; repeating the create request still leaves exactly one plan.
2. **Given** a plan, **When** the screen loads, **Then** the week runs Monday to Sunday and the current day, in the time zone reported by the browser (America/Sao_Paulo if none), is marked as today and is the selected day.
3. **Given** a selected day with blocks, **When** the user activates an exercise from the library, **Then** a new block appears at the end of that day and is selected.
4. **Given** the same exercise already in a block, **When** the user activates it again (same or another day), **Then** another block is created; the same exercise may appear in several blocks.
5. **Given** the library alongside the week, **When** the user searches by name or filters by category, **Then** only matching exercises are listed (same matching as the Exercises screen); a shortcut opens the New exercise editor, which returns to the Plan screen after saving or cancelling.
6. **Given** any change to blocks, **When** it is applied, **Then** the week total minutes, the count of days with study and each day's total update immediately.
7. **Given** a day with no blocks, **When** the week is shown, **Then** that day appears as a rest day and does not count as a day with study.

---

### User Story 2 - Adjust a block, notes and tools (Priority: P1)

The selected block shows its category, day and exercise name. The user adjusts duration (5 to 120 minutes), starting tempo and target tempo (40 to 240). These start equal to the exercise defaults, and changing them affects only that block, not the exercise or other blocks; the screen explains this rule. The user also writes personal notes on the block and turns on the tools to show during practice (in this wave, the metronome). Everything is saved with no save button and appears on screen immediately.

**Why this priority**: Per-block tuning is what makes a block a practice prescription rather than a link to an exercise.

**Independent Test**: Add a block, change its duration and tempos, write notes, turn on the metronome, reload, and verify values persist while the exercise in the library is unchanged.

**Acceptance Scenarios**:

1. **Given** a newly created block, **When** it is selected, **Then** its duration, starting tempo and target tempo equal the exercise defaults and the explanation of the per-block rule is visible.
2. **Given** a selected block, **When** the user changes duration to a value in {5, 10, …, 120}, **Then** the block and the day/week totals reflect it; other values (e.g., 0, 7, 125) are rejected with a message saying the allowed values and the previous value stays.
3. **Given** a selected block, **When** the user sets starting or target tempo outside 40 to 240 or not a whole number, **Then** the value is rejected with a message saying the allowed range and the previous value stays.
4. **Given** two blocks of the same exercise, **When** the user changes one block's values, **Then** the other block and the library exercise are unchanged.
5. **Given** a selected block, **When** the user writes notes (up to 2,000 characters) or toggles the metronome, **Then** they are stored for that block only, with no save action; a new block starts with the metronome off.

---

### User Story 3 - Reorder, move, duplicate and remove blocks (Priority: P2)

The user moves blocks up and down within a day, moves a block to the previous or next day (landing at the end of the destination day), duplicates a block (the copy goes right below and becomes selected) and removes a block. Actions that cannot apply are unavailable: the first block on Monday cannot move to the previous day or up; a block on Sunday cannot move to the next day; the first block of a day cannot move up and the last cannot move down.

**Why this priority**: Needed to shape the routine, but the plan is useful with add-only first.

**Independent Test**: With three blocks on Monday, exercise each action and verify resulting order, day, selection and totals.

**Acceptance Scenarios**:

1. **Given** the first block on Monday, **When** it is selected, **Then** "move to previous day" and "move up" are unavailable (disabled and announced as unavailable).
2. **Given** the last block on Sunday, **When** it is selected, **Then** "move to next day" and "move down" are unavailable.
3. **Given** a middle block, **When** the user moves it up or down, **Then** it swaps position with its neighbor within the day.
4. **Given** a block on Tuesday, **When** the user moves it to the next day, **Then** it lands at the end of Wednesday and totals of both days update.
5. **Given** a block, **When** the user duplicates it, **Then** a copy with the same values, notes and tools appears right below and becomes the selected block.
6. **Given** a block, **When** the user removes it, **Then** it disappears immediately with no confirmation, totals update, no block is selected and focus moves to its day.

---

### User Story 4 - Reliable saving and warnings (Priority: P2)

Every change appears on screen immediately and is saved in the background. When a save fails or the connection drops, the change stays on screen marked as unsaved, is resent automatically, and the user is warned if they try to leave the page or close the browser while changes are unsaved. A day exceeding 4 hours has its total highlighted without blocking anything.

**Why this priority**: Constitution Principle I and the spec's save-failure scenario; trust in "no save button" depends on it.

**Independent Test**: Simulate a dropped connection, edit a block, verify unsaved marking, leave warning, then restore the connection and verify the change is saved and the marking clears.

**Acceptance Scenarios**:

1. **Given** the connection drops, **When** the user changes a block, **Then** the change stays visible, marked as unsaved, with a message saying what happened and what will occur.
2. **Given** unsaved changes, **When** the connection returns, **Then** the changes are resent without duplicating or losing any, and the marking clears.
3. **Given** unsaved changes, **When** the user tries to leave the screen, reload or close the browser, **Then** they are warned first; if they leave anyway, the unsaved changes are lost.
4. **Given** a day whose blocks total more than 240 minutes, **When** the week is shown, **Then** that day's total is highlighted (not by color alone) and no action is blocked.

---

### User Story 5 - Practice today and exercise deletion impact (Priority: P3)

"Practice today" goes to today's session. When the user deletes an exercise that is used in blocks, the confirmation states how many blocks use it (for example, "used in 3 blocks") and, once confirmed, removes the exercise and those blocks.

**Why this priority**: Connects the plan to the rest of the product and keeps the plan consistent with the library.

**Independent Test**: Place one exercise in 3 blocks, delete it from the library, verify the confirmation text and that the 3 blocks are gone.

**Acceptance Scenarios**:

1. **Given** a plan, **When** the user activates "Practice today", **Then** they are taken to the Practice destination (the session itself is delivered by 006-daily-session), even when today is a rest day.
2. **Given** an exercise used in 3 blocks, **When** the user starts deleting it, **Then** the confirmation says it is used in 3 blocks (and "used in 1 block" for a single block).
3. **Given** that confirmation, **When** the user confirms, **Then** the exercise and its 3 blocks are removed and week totals update; cancelling changes nothing.
4. **Given** an exercise used in no block, **When** the user deletes it, **Then** the confirmation does not mention blocks.

---

### Edge Cases

- Plan with all days empty: seven rest days are shown and totals are zero.
- No exercises in the library: the library panel invites the user to create one via the shortcut.
- Day with no selection: never happens — today is selected on load and a day always stays selected.
- A day with 30 blocks: adding or duplicating into it is refused with a message; moving a block into it is unavailable.
- A day's only block: both "move up" and "move down" are unavailable.
- A day totalling exactly 240 minutes is not highlighted; 245 is.
- A resent change targeting a block or exercise removed elsewhere is discarded with a notice and not retried.
- Midnight passes while the screen is open: the today marker updates on the next load or reconnection.
- Two quick successive changes while offline: both are kept in order and resent without duplicates.
- Another device or tab changed the plan: the screen reflects the saved state on next load or reconnection; last write wins for the same field; positional changes apply to the order stored when they arrive.
- Notes and exercise names are untrusted text and shown as plain text.
- A user can only see and change their own plan and blocks.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: When the user has no plan, the system MUST offer to create an empty plan named "My plan" (catalog text) with seven rest days; the user has exactly one plan in this wave, which is the active one, and repeated create requests MUST NOT create a second plan.
- **FR-002**: The plan MUST be a seven-day week, Monday to Sunday, that repeats, with the current day marked as today in the time zone reported by the browser at load or reconnection (America/Sao_Paulo when none or unknown).
- **FR-003**: The system MUST show the week's total minutes, the number of days with study, and each day's total, updated on every change.
- **FR-004**: The user MUST be able to select a day; the selected day is where new blocks go. Today is selected on load; selecting a block also selects its day; selecting another day clears the block selection.
- **FR-005**: Activating a library exercise MUST create a block at the end of the selected day and select it.
- **FR-006**: The library next to the week MUST offer search by name and a single-choice category filter with the same matching and order as the Exercises screen, an empty-library invitation, a no-match message with "Clear filters", and a shortcut that opens the New exercise editor and returns to the Plan screen.
- **FR-007**: The selected block MUST show category, day and exercise name, and allow adjusting duration (whole minutes in {5, 10, …, 120}), starting tempo and target tempo (whole numbers 40 to 240, independent of each other). Category and name always reflect the current exercise.
- **FR-008**: A block's duration and tempos MUST start equal to the exercise defaults; changing them MUST affect only that block, and the screen MUST explain this rule.
- **FR-009**: Each block MUST have its own personal notes (optional, up to 2,000 characters, saved 1 second after typing stops or on leaving the field) and a set of tools to show during practice; in this wave only the metronome can be turned on, and a new block starts with no tool on.
- **FR-010**: The user MUST be able to move a block up or down within its day, and to the previous or next day (landing at the end of the destination day); unavailable moves (previous day on Monday, next day on Sunday, up for a day's first block, down for its last, into a full day) MUST be disabled and announced as unavailable. The week does not wrap.
- **FR-011**: The user MUST be able to duplicate a block (copy of exercise, duration, tempos, notes and tools goes right below and becomes selected) and remove a block immediately, without confirmation; after removal no block is selected and focus moves to the block's day.
- **FR-012**: The same exercise MUST be allowed in several blocks, on the same or different days.
- **FR-013**: A day with no blocks MUST appear as a rest day.
- **FR-014**: Every change MUST be saved without a save action and appear on screen immediately.
- **FR-015**: When saving fails or the connection drops, the change MUST stay on screen with a visible, announced "not saved" marker, be resent automatically in order (on reconnection, and at increasing intervals of at most 30 seconds after a server failure) and applied at most once, and the user MUST be warned when leaving the screen, reloading or closing the browser with unsaved changes. Unsaved plan changes are kept only in the open screen, not on the device.
- **FR-016**: A day whose total is greater than 240 minutes MUST have its total highlighted with an icon and visible text without blocking any action; exactly 240 minutes is not highlighted. Totals are shown as "Y min" below 60 and "X h Y min" from 60 on.
- **FR-017**: "Practice today" MUST navigate to the Practice destination whenever a plan exists; the session content is delivered by 006-daily-session.
- **FR-018**: Deleting an exercise used in blocks MUST show a confirmation stating the number of blocks using it, ("used in N blocks", with plurals), and on confirmation MUST remove the exercise and all blocks using it together, all or nothing; with no blocks the confirmation is unchanged.
- **FR-019**: A user MUST only read and change their own plan and blocks, and a block MUST reference an exercise owned by the same user; another user's or a missing plan, block or exercise MUST yield the same not-found outcome.
- **FR-020**: All interface text MUST come from the text catalog with correct plurals and interpolation (only pt-BR texts ship in this feature; English arrives in 005-account-and-languages); all controls MUST be keyboard operable with visible focus and accessible names, selection/today/toggle/unavailable states and messages MUST be announced, touch targets MUST be at least 44 points, and the screen MUST work from 320 to 1920 points wide.
- **FR-021**: Block values, notes and tool choices MUST be validated server-side; invalid values are rejected with a message next to the field naming the allowed range, nothing is stored for that field, and the block keeps its last valid value.
- **FR-022**: A day MUST hold at most 30 blocks; adding or duplicating into a full day MUST be refused with a message.
- **FR-023**: Concurrent edits from several tabs or devices MUST resolve as last write wins per block field; a change whose block or exercise no longer exists MUST be discarded with a notice and not retried.

### Key Entities

- **Plan**: The user's single weekly routine (this wave), owned by the user, with a name, origin ("own" in this feature) and creation/update times.
- **Block**: One practice item in a plan: day (Monday to Sunday), position within the day, the referenced exercise, duration, starting tempo, target tempo, enabled tools (a set over metronome, tuner, fretboard & scales, recorder; only metronome settable in this feature), and personal notes. Values start from the exercise defaults and then belong to the block.
- **Exercise** (existing): Library item whose defaults seed new blocks; removing it removes its blocks.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user can create a plan and add their first block in under 1 minute from opening the Plan screen.
- **SC-002**: Totals (week, study days, each day) are correct after 100% of add, edit, move, duplicate and remove actions, and are visible within 1 second of the action.
- **SC-003**: After a connection drop, 100% of changes made offline are saved once the connection returns, with no duplicates or losses.
- **SC-004**: Every unsaved change is visibly marked, and leaving with unsaved changes always triggers a warning.
- **SC-005**: Changing a block's duration or tempos never alters the exercise or any other block (0 observed leaks in acceptance tests).
- **SC-006**: All plan screen actions are completable by keyboard alone, and every control has an accessible name from the catalog (pt-BR shipped in this feature).
- **SC-007**: Deleting an exercise used in N blocks always states N in the confirmation and removes exactly N blocks.

## Assumptions

- The user's time zone comes from the browser at screen load; if none or unknown, America/Sao_Paulo is used. It is not stored on the account in this feature.
- "Today's session" (including the rest-day notice) is delivered by 006-daily-session; in this feature "Practice today" only navigates to the existing Practice destination, whose screen is not changed here.
- Only the metronome tool is selectable in this wave; tuner, fretboard & scales and recorder arrive with later features.
- Multiple plans, switching the active plan and ready-made plans are out of scope (feature 002-ready-made-plans); deleting or renaming the plan is out of scope.
- The 4-hour highlight threshold is strictly more than 240 minutes per day.
- Per-user limits (Q-4) are still open; this feature caps a day at 30 blocks and notes at 2,000 characters.
- Concurrent edits from several devices use last-write-wins per field.
- Depends on 003-exercise-library (exercises, defaults, categories, deletion flow).
