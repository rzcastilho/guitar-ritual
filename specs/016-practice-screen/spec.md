# Feature Specification: Practice Session Screen

**Feature Branch**: `feature/016-practice-screen`

**Created**: 2026-12-09

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/008-design-system/007-practice-screen.md (id 007, practice-screen)."

## Clarifications

### Session 2026-12-09

Sources: constitution v1.3.0 (C), breakdown prompt `008-design-system/007-practice-screen.md` (BP), design system docs `docs/system-design/02-components.md` (DS-02), `03-domain-components.md` (DS-03), `04-patterns.md` (DS-04), and the earlier session specs `specs/006-daily-session`, `007-clip-player`, `008-metronome-and-clean-tempo`.

- Q: Which column holds the clip player and the tempo log, and which tools get tabs? → A: **Derived** (DS-04 § 1.2 "current block and material"; DS-03 § 7 "Tempo log: a card below the material"; DS-03 § 9 "the tools column" holds tool panels such as the tuner; BP "tools not yet built do not appear"). The middle column holds, top to bottom: the timer card, the block's clip player (the material), then the tempo log card. The tools column holds only tool panels; in this wave the only built tool is the **metronome**, so it is the only possible tab. The clip player and tempo log are NOT tabs. Earlier text listing "clip player, metronome and tempo log" as tabs is replaced.
- Q: Which blocks show the metronome tab and the tempo log card? → A: **Derived** (existing rule from 008: the metronome area is shown when the block has the metronome tool and both a starting and a target tempo). Such a block shows a "Metronome" tab in the tools column and the tempo log card in the middle column. Any other block — no tools, only unbuilt tools (tuner, recorder, scales on the fretboard), or the metronome tool without both tempos — counts as "no tools": no tabs, no metronome, no tempo log card. The old "coming soon" tool list is removed.
- Q: Is the tab strip shown when only one tool exists? → A: **Default** (BP "the tools column uses full-width tabs"; keeps the column stable when later waves add tools). Yes: whenever a block has at least one built tool, a full-width tab strip (DS-02 § 2.3 rectangular segmented control, exposed as a tab set) is shown, even with a single tab. Tab order follows the fixed tool order metronome, tuner, recorder, scales on the fretboard (only built ones appear). On focusing a block, the first tab is selected. Left/Right arrow keys move between tabs (wrapping), Home/End go to first/last; the selected tab is announced as selected.
- Q: What exactly is the "no tools" sentence? → A: **Derived** (DS-02 § 8 empty state: a paragraph in `text.secondary` saying what is missing and how to resolve it). One sentence that says the block has no tools and points to the plan, with "the plan" as an inline link to `/plan` (EN e.g. "This block has no tools — link them in the plan."; PT equivalent in the catalog). No heading list, no tabs.
- Q: What does "In progress" mean? → A: **Derived** (006 clarification "What is the state of a block?"). "In progress" is the block in focus when it is not completed; "Pending" is any other non-completed block (one left with elapsed time also shows its remaining time, as before); "Completed". At most one block is in progress. The earlier assumption "whose timer has started" is replaced.
- Q: Where does focus go after "Complete block"? → A: **Derived** (006 FR-008 and clarification). The block in focus becomes the next pending block after it in plan order, wrapping to the first earlier pending block; keyboard focus moves to the timer card's block name heading. If no pending block remains, the summary appears and keyboard focus moves to its heading.
- Q: What do previous/next block do? → A: **Default** (BP gives the controls, not their rules; this matches selecting a block in the list). Previous/next move focus to the adjacent block in plan order regardless of its state, without wrapping; previous is disabled (and announced as unavailable) on the first block, next on the last. Leaving a block pauses its running timer and keeps its remaining time, exactly as selecting another block in the list. Each is a 48-point circular icon button with an accessible name ("Previous block", "Next block").
- Q: What time format is used for durations of 100 minutes or more? → A: **Default** (blocks last 5 to 120 minutes; BP shows "07:42"). Minutes are shown with at least two digits and seconds with two: "07:42", "15:00", "00:09", "120:00". Seconds round up so "00:00" appears only at true zero (existing rule).
- Q: What does the end-of-time notice look like and contain? → A: **Derived** (DS-02 § 8 informational notice; DS-03 § 6 item 7; 006 FR-007). An informational notice (accent border, no icon, `role=status`, polite) appears inside the timer card below the transport, starting with a short bold phrase naming the situation ("Time's up.") followed by what to do; it contains "Complete block" and "Restart timer" actions. It is announced once. The zero sound from 006 still plays. The timer output has `aria-live="off"`.
- Q: What does the "Log N bpm clean" button text look like, and is the existing wording replaced? → A: **Derived** (BP, DS-03 § 7). The existing "Log clean tempo {bpm} bpm" text is replaced by "Log {bpm} bpm clean" (secondary button), with a matching PT text in the catalog; the value always equals the metronome's current tempo.
- Q: Does the tempo log keep its delete action and pending marker? → A: **Derived** (008 deletion clarification; FR-008 preserve behavior). Each token (DS-03 § 7: `bg.page`, `border.subtle`, `radius.md`, date in 13 `text.tertiary`, value in display 600 with "bpm") keeps a delete control with the existing accessible name ("Delete {bpm} bpm entry from {date}") and the existing focus rule after deletion. Unconfirmed entries carry the existing pending text ("not saved yet"). Entries stay oldest to newest. With no entries, a sentence in `text.secondary` replaces the tokens.
- Q: Where do the metronome's other existing controls go (mute while video plays, sound-blocked message, beat text)? → A: **Default** (preserve 008 behavior inside the restyled panel). They stay inside the metronome panel below the time-signature control, in the existing order; their behavior is unchanged.
- Q: What does the progress bar's text say? → A: **Derived** (existing header text, DS-02 § 9). An 8-point progress bar exposes its value to assistive technology and has the text "{done} of {total} min" beside it (completed minutes of total minutes).
- Q: What does the summary contain? → A: **Derived** (006, 008 summary rules; DS-02 § 5 emphasis card). The emphasis card (accent border) keeps all existing content: blocks completed, minutes practiced, the clean tempos logged that day (with the existing count and empty text), and the "Back to the plan" link. It replaces the middle column's current-block area; the block list stays visible and any block can be selected and restarted.
- Q: Is "only all-caps text in the product" in scope beyond this screen? → A: **Default**. This feature guarantees it for the practice screen: the overline is the only element rendered uppercase there. Other screens are not changed by this feature.
- Q: What is the narrow-screen behavior? → A: **Derived** (DS-04 § 1.2, § 1.4). Columns have base widths 260 / 440 / 340 with the middle column growing; they stack on their own when they no longer fit (no fixed breakpoint), in source order list → current block → tools. At 320 points the page side margin may drop to 16. No horizontal page scroll from 320 to 1920 points.
- Q: Block list item markup and selection semantics? → A: **Derived** (DS-03 § 5). Each item is a button: `bg.surface` (focused: lighter `bg.day-selected`), `radius.lg`, padding 10 × 14, minimum height 68, a 2-point border that is always present (`border.subtle`, focused `accent.default`) so focus marking never shifts layout. The focused item exposes its selection to assistive technology (as today). Order number at 28; completed swaps the number for a check mark on the accent background and the state word "Completed".

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Practice a block with everything in view (Priority: P1)

A guitarist opens the practice session. The screen shows three areas at once: on the left a list of the day's blocks, in the middle the current block with its material and timer, and on the right the tools. Nothing requires leaving the screen. In the middle, the timer card shows an uppercase overline with the block's category and duration, the block name, the exercise instructions, the user's block notes in a recessed well, the remaining time in very large figures ("07:42"), and the transport: previous block, a large primary "Start"/"Pause", next block. "Restart timer" and "Complete block" sit below. When time runs out, an informational notice appears and is announced politely; the running time itself is never announced.

**Why this priority**: Timer, material and tools visible together is the point of the screen; every other story builds on it.

**Independent Test**: Open a session with several blocks and verify the three areas, the timer card content, start/pause, previous/next, restart and complete, and the notice at zero.

**Acceptance Scenarios**:

1. **Given** a session with a "Technique" block of 15 minutes, **When** the screen opens on that block, **Then** the timer card shows the overline with category and duration, the block name, the instructions, the block notes in a well (only when notes exist), the time "15:00" and the "Start" button.
2. **Given** a stopped timer, **When** the user presses "Start", **Then** the time counts down in "MM:SS" format (minutes at least two digits, e.g. "07:42", "120:00") and the primary button reads "Pause"; pressing it pauses the timer and keeps the remaining time.
3. **Given** a running timer, **When** the time passes, **Then** no screen reader announcement is made for the changing time.
4. **Given** a running timer, **When** it reaches zero, **Then** an informational notice appears inside the timer card, announced politely once, starting with "Time's up." and offering "Complete block" and "Restart timer"; the zero sound plays as before; the block is not completed by itself.
5. **Given** the user presses "Restart timer", **When** the action completes, **Then** the time returns to the block's full duration and the block's completed state is cleared.
6. **Given** a block in focus, **When** the user presses previous or next block, **Then** the running timer pauses with its remaining time kept and the adjacent block in plan order (whatever its state) takes focus; previous is disabled on the first block and next on the last, with no wrapping.
7. **Given** the overline, **When** the screen renders, **Then** it is the only text rendered uppercase on the practice screen.

---

### User Story 2 - Follow progress through the block list (Priority: P1)

The block list shows one button per block with its order number, name and a line such as "Technique · 15 min · Pending". The state is always a word, never only a color or icon. A completed block replaces its number with a check mark on the accent color and reads "Completed". The block in focus has an accent border and a lighter background. A session progress bar above the list exposes its value to assistive technology and carries the numbers in text.

**Why this priority**: The list is how the user sees where they are and moves between blocks.

**Independent Test**: Open a session with pending, in-progress and completed blocks and verify list content, focus marking, state words and the progress bar's value and text.

**Acceptance Scenarios**:

1. **Given** three blocks, **When** the list renders, **Then** there is one button per block showing order number, name, category, duration and state as words.
2. **Given** a block is completed, **When** the list renders, **Then** its number is replaced by a check mark on the accent color and its state reads "Completed".
3. **Given** the block in focus, **When** the list renders, **Then** it has an accent border and lighter background, and the marking does not shift the position of any other element.
4. **Given** 2 of 4 blocks completed, **When** the progress bar renders, **Then** it exposes its current value and shows the numbers in text as "{done} of {total} min".
5. **Given** the user selects another block in the list, **When** the selection happens, **Then** the timer of the block previously in focus pauses with its time kept and the selected block takes focus.
6. **Given** the user completes a block, **When** the action finishes, **Then** its list item reads "Completed" with a check mark, the next pending block after it in plan order (wrapping to an earlier pending block) takes focus, and keyboard focus moves to that block's name in the timer card.
7. **Given** the block in focus is not completed, **When** the list renders, **Then** its state reads "In progress"; every other non-completed block reads "Pending".

---

### User Story 3 - Metronome and tempo log beside the exercise (Priority: P1)

In the tools column, a metronome panel shows one beat circle per beat of the bar, the tempo in large figures, adjustments of −5, −1, +1 and +5, a "Start metronome" primary button taking two thirds of the row beside a "Tap" button taking one third, and the time-signature pill control. The beat circle for the current beat fills at the exact instant of its click, with no transition, so the indicator and the click coincide. In the middle column, below the clip player, a tempo log card says where the metronome tempo came from and the target, offers "Log 96 bpm clean" with the current value inside the button, and lists earlier entries as tokens with date and value.

**Why this priority**: Metronome and tempo log are the main practice tools; the behavior already exists and must be preserved while being restyled.

**Independent Test**: Start the metronome, change tempo and time signature, log a clean tempo, and verify indicator, controls, button labels and entry list.

**Acceptance Scenarios**:

1. **Given** a 4/4 time signature, **When** the panel renders, **Then** four beat circles are shown; changing the time signature changes the count.
2. **Given** the metronome is on, **When** each click sounds, **Then** the circle for that beat becomes filled at the same instant, with no transition, and the previous circle empties.
3. **Given** a tempo of 96 bpm, **When** the user presses "+5", **Then** the tempo reads 101 and the log button reads "Log 101 bpm clean".
4. **Given** earlier clean entries exist, **When** the tempo log card renders, **Then** each entry appears, oldest to newest, as a token with its date and value and a delete control, and the card states the source of the starting tempo and the target tempo; with no entries a single sentence replaces the tokens.
5. **Given** the user presses "Log 96 bpm clean", **When** the fact is recorded, **Then** a token for it appears in the list, and while unconfirmed it is shown as pending in text.
6. **Given** the metronome's behavior from earlier features, **When** this screen is used, **Then** click timing accuracy, tempo bounds, tap tempo, offline operation and muting while a video plays behave exactly as before.
7. **Given** a block without the metronome tool or without both tempos, **When** the screen renders, **Then** neither the metronome panel nor the tempo log card appears.

---

### User Story 4 - Watch the clip and use tool tabs (Priority: P2)

The video clip player sits in the middle column below the timer card as the block's material and follows the design system's player (DS-03 § 14): clip selector, frame, position bar and controls, with loop, speed, restart and "open on YouTube" behavior unchanged. The tools column uses full-width tabs, one per built tool the block has; in this wave that is only the metronome. Tools not yet built (tuner, recorder, scales on the fretboard) do not appear. When a block has no built tool, the tools column says so in one sentence.

**Why this priority**: Completes the material and tools columns; depends on the layout from stories 1 and 2.

**Independent Test**: Open blocks with a clip, with the metronome, with only unbuilt tools and with no tools, and verify player placement, tabs, absence of unbuilt tools and the single-sentence empty message.

**Acceptance Scenarios**:

1. **Given** a block with the metronome tool and both tempos, **When** the tools column renders, **Then** a full-width tab strip exposed as a tab set shows a "Metronome" tab, selected, following the single selection rule and announced as selected, with the metronome panel below it.
2. **Given** a block with no tools, only unbuilt tools, or the metronome without both tempos, **When** the tools column renders, **Then** it shows one sentence saying the block has no tools with an inline link to the plan, and no tabs.
3. **Given** the clip cannot load, **When** the player renders, **Then** the failure message says what happened and what to do, and the timer and metronome keep working.
4. **Given** keyboard focus on a tab, **When** the user presses Left/Right (wrapping), Home or End, **Then** focus and selection move between tabs, the selected tab is announced and focus stays visible (with one tab, the keys keep it selected).
5. **Given** a block with clips, **When** the screen renders at 1440 points, **Then** the clip player appears in the middle column below the timer card and above the tempo log card, not in the tools column.

---

### User Story 5 - Finish the session and see the summary (Priority: P2)

When the last pending block is completed, or when the session opens with all blocks already completed, a summary replaces the current-block area in an emphasis card with an accent border, showing blocks completed, minutes practiced, the clean tempos logged that day and a link to the plan. Blocks can still be restarted from the list.

**Why this priority**: Closes the session; an existing flow that needs the new styling.

**Independent Test**: Complete every block and verify the summary card, its figures and the link; reopen a fully completed day and verify the same.

**Acceptance Scenarios**:

1. **Given** one pending block remains, **When** the user completes it, **Then** the summary appears in an emphasis card with an accent border, with the count of blocks, the minutes, the clean tempos logged that day and a link to the plan, and keyboard focus moves to the summary heading.
2. **Given** all blocks completed on opening, **When** the screen loads, **Then** it opens on the summary.
3. **Given** the summary is shown, **When** the user selects a completed block and restarts it, **Then** the block returns to pending and the current-block area is shown again.

---

### User Story 6 - Rest day, no plan, and narrow screens (Priority: P3)

On a day with no blocks the screen says it is a rest day and offers to practice another day's blocks; with no plan it says so and links to the plan. When the three columns no longer fit (no fixed breakpoint), they stack in this reading order: block list, then current block with material, then tools. From 320 to 1920 points wide the page never scrolls sideways; at 320 the page side margin may drop to 16.

**Why this priority**: Edge states and responsiveness of the same screen.

**Independent Test**: Open the screen on a rest day, with no plan, and at several widths.

**Acceptance Scenarios**:

1. **Given** no blocks today, **When** the screen opens, **Then** it says it is a rest day and offers other days' blocks.
2. **Given** no plan exists, **When** the screen opens, **Then** it says so and links to the plan.
3. **Given** a viewport of 320 points, **When** the screen renders, **Then** the areas stack as block list, current block, tools, and the page has no horizontal scroll.
4. **Given** a viewport of 1440 points, **When** the screen renders, **Then** the three areas sit side by side with the list and tools at fixed widths and the current block taking the remaining width.

---

### Edge Cases

- A block with very long name, instructions or notes wraps or clamps without breaking the layout; text is always shown as plain text.
- A timer reaching zero while the tab is in the background shows the correct time and the notice on return.
- Connection drops mid-session: facts remain pending in text and resend on reconnection; timer, metronome and the rest of the screen keep working (offline banner and saving states follow the system states).
- Light and dark themes both meet contrast requirements; the focused-block border, selected tab and completed check never depend on color alone.
- Reduced-motion preference disables transitions; the beat indicator never uses a transition regardless.
- A session of one block: previous and next are unavailable and completing it opens the summary.
- Plan changes while the screen is open or between visits: added blocks appear pending, removed ones disappear, as before.
- Portuguese and English: all text comes from the catalog; time-signature, "bpm" and number formats follow the language.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The screen MUST present three areas — block list (base width 260 points), current block with its material (base width 440, growing to take the remaining width) and tools (base width 340) — side by side while they fit and stacked in that source/reading order when they do not (no fixed breakpoint), with no horizontal page scroll from 320 to 1920 points. The middle column MUST hold, in order: the timer card (or the summary), the clip player when the block has clips, and the tempo log card when the block shows the metronome.
- **FR-002**: The block list MUST show one button per block with order number, name and a line "category · duration · state", where state is always a word: "In progress" for the non-completed block in focus, "Pending" for other non-completed blocks (with remaining time shown as before for partially practiced ones), "Completed".
- **FR-003**: A completed block MUST replace its order number with a check mark on the accent color and read "Completed"; the block in focus MUST have an accent border and lighter background, and neither marking MAY shift surrounding content.
- **FR-004**: The session progress bar MUST expose its current value to assistive technology and carry the numbers in text as "{done} of {total} min".
- **FR-005**: The timer card MUST show an uppercase overline with category and duration (the only uppercase text on the practice screen), the block name, instructions, the block notes in a well labeled "Your notes for this block" when present, the remaining time in 96-point display figures in "MM:SS" format (minutes at least two digits, e.g. "07:42", "120:00"), and the transport: previous block (48-point circular), large primary "Start"/"Pause", next block (48-point circular), with "Restart timer" (outline) and "Complete block" (secondary) below. Previous/next MUST move to the adjacent block in plan order without wrapping, be disabled at the ends, and pause the running timer keeping its remaining time.
- **FR-006**: When the time reaches zero, an informational notice (starting with "Time's up.", offering "Complete block" and "Restart timer") MUST appear in the timer card and be announced politely once; the zero sound MUST still play; the running time MUST NOT be announced to screen readers; the block MUST NOT be completed automatically.
- **FR-007**: Completing a block MUST show it as "Completed" with a check mark and move the block in focus to the next pending block after it in plan order (wrapping to an earlier pending block), with keyboard focus on that block's name; with no pending block left, the summary appears with keyboard focus on its heading. The user MUST still be able to select any block.
- **FR-008**: All existing session behavior MUST be preserved: timer correctness after background or locked screen, saving and restoring the day's state, restart rules, rest-day and no-plan handling, choosing another day, reconciliation with plan changes, summary and recorded session, offline queue of facts shown as pending and resent without duplicates or losses.
- **FR-009**: The tempo log card, shown in the middle column below the material only for blocks that show the metronome, MUST state where the metronome tempo came from and the target, offer a secondary button "Log N bpm clean" (replacing the earlier "Log clean tempo N bpm" text) with the current tempo value inside the button, and list earlier entries oldest to newest as tokens with date and value, each keeping its delete control and pending text as before; with no entries, one sentence replaces the tokens.
- **FR-010**: The metronome panel MUST show one beat circle per beat, the tempo at 72 points, −5/−1/+1/+5 adjustments, a "Start metronome"/"Stop metronome" primary button (two thirds of the row) beside "Tap" (one third), and a time-signature pill control (2/4, 3/4, 4/4, 6/8); the existing mute-while-video-plays switch, beat text and sound-blocked message MUST stay in the panel with unchanged behavior.
- **FR-011**: The current beat's circle MUST fill at the exact instant of the click with no transition, so indicator and click coincide; all metronome timing limits of earlier features MUST be unchanged.
- **FR-012**: The video clip player MUST sit in the middle column as the block's material and follow the design system's player styling with its behavior unchanged, including failure messages that do not stall the session.
- **FR-013**: The tools column MUST show a full-width tab strip, exposed as a tab set, with one tab per built tool the block has, in the fixed order metronome, tuner, recorder, scales on the fretboard — in this wave only "Metronome", shown when the block has the metronome tool and both tempos; the strip MUST be shown even with a single tab; tools not yet built MUST NOT appear; the first tab MUST be selected when a block takes focus; the selected tab MUST follow the single selection rule and be announced; Left/Right (wrapping), Home and End MUST move between tabs.
- **FR-014**: When a block has no built tool (no tools, only unbuilt tools, or the metronome without both tempos), the tools column MUST show one sentence saying the block has no tools with an inline link to the plan, and no tabs.
- **FR-015**: The completed-session summary MUST use the emphasis card with an accent border, replace the current-block area while the block list stays visible, and keep its content: blocks completed, minutes practiced, the clean tempos logged that day and a link to the plan.
- **FR-016**: Every control MUST have an accessible name, visible keyboard focus, state announced for toggles and selection, 44-point minimum touch targets, and meet 4.5:1 text contrast in dark and light themes; no information MUST depend on color alone; reduced motion MUST be respected.
- **FR-017**: All text MUST come from the text catalog in Portuguese and English with correct plurals and interpolation, and all user-supplied text MUST be displayed as plain text; new strings MUST be added in both languages.
- **FR-018**: Loading, failure and offline states MUST follow the system states already in the product.
- **FR-019**: The screen MUST NOT add tuner, recorder or fretboard panels.

### Key Entities *(include if feature involves data)*

- **Session block**: a plan block of the day in the session, with order, exercise name, category, duration, notes, tools and state (pending, in progress, completed).
- **Block timer**: remaining time for a block, with running, paused and finished states.
- **Tempo log entry**: a clean tempo logged for an exercise, with date and value.
- **Completed session**: the summary record of blocks and minutes for a day.

No new data is stored by this feature; it restyles and reorganizes an existing screen.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: With the session open at 1440 points wide, the user sees the timer, the block material and the active tool at once, and can run a block from start to completion without leaving the screen.
- **SC-002**: At every width from 320 to 1920 points the page has no horizontal scroll and the areas appear in the order list, current block, tools.
- **SC-003**: Every acceptance scenario of the earlier session, clip player, metronome and clean tempo features still passes, except the deliberate changes of this feature: the log button text ("Log N bpm clean"), the removal of the "coming soon" tool list, the "MM:SS" time format and the new "no tools" sentence.
- **SC-004**: The beat indicator changes on the same click it represents, with no visible delay, and click spacing stays within the existing 5 ms limit.
- **SC-005**: A screen reader user hears no time updates while the timer runs, and hears the end-of-time notice once, politely.
- **SC-006**: Every block's state is readable as a word in the list, and no state, selection or completion is conveyed by color alone.
- **SC-007**: All text meets 4.5:1 contrast in both themes and every interactive element is at least 44 points tall.
- **SC-008**: The session is usable within 2 seconds of opening, as before.

## Assumptions

- The metronome, tempo log, timer, clip player and session persistence already exist from earlier features and keep their behavior; this feature changes layout, styling, copy and the interactions listed above only.
- The design system foundations, shell, theme preference and system states are already delivered and are reused.
- The statuses "Pending", "In progress" and "Completed" are the existing block states; "In progress" is the block in focus when it is not completed (006 rule).
- The tools column tabs list only the metronome in this wave, since tuner, recorder and fretboard arrive in later waves with the same design; the clip player and tempo log live in the middle column.
- The tempo log's source and target wording reuses the existing catalog texts where available; missing strings are added in both languages.
- Portuguese is the language shown in this wave; English text is kept in step under the same keys.
