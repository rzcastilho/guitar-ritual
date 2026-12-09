# Feature Specification: Plan Screen

**Feature Branch**: `feature/015-plan-screen`

**Created**: 2026-12-09

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/008-design-system/006-plan-screen.md (id 006, plan-screen)."

## Clarifications

### Session 2026-12-09

Sources: constitution v1.3.0; breakdown `008-design-system/006-plan-screen.md`; design docs `docs/system-design/02-components.md` (§2 Selection, §3 Text field, §4 Stepper, §7 Page header, §10 Stat), `03-domain-components.md` (§1–4), `04-patterns.md` (§1 Layout, §3 States, §4 Accessibility, §5.3 Formats), `06-screens.md` (§2–3, §5), the picture `screens/plan.png` and the catalogs `strings.pt-BR.json` / `strings.en-US.json`; earlier specs 005 (weekly plan), 009 (template exercises), 012 (system states), 013 (sign-in screen), 014 (exercise screens); and the existing Plan screen code. **Derived** = settled by a source; **Default** = conventional choice made by the reviewer. Nothing was escalated: this feature restyles an existing screen whose behavior was settled by 005, and every remaining gap has a design-system or precedent default.

- Q: Does this feature change any plan behavior settled in 005? → A: **Derived** (breakdown: "rebuilds the plan screen on the design system"; 005 clarifications). No. All 005 behaviors stay: what is stored and validated, the 30-block-per-day limit, autosave without a save button, last-write-wins, the leave warning for unsaved changes, the discarded-elsewhere notice, and the deletion impact on exercises. This feature changes layout, styling, copy and the interactions listed below only. Testable: every 005 acceptance scenario still passes.
- Q: Which day is selected on load, and how do selections interact? → A: **Derived** (005 FR-004, FR-005). On load, today is the selected day and no block is selected. Selecting a block also makes its day the selected day. Selecting another day (by its header button) clears the block selection. Adding an exercise from the library creates the block at the end of the selected day and selects the new block. A day is always selected. Selection is not stored.
- Q: How is "today" determined? → A: **Derived** (005 FR-002). Today is the current weekday in the time zone the browser reports when the screen loads or reconnects, America/Sao_Paulo when none or unknown; it does not move while the screen stays open across midnight.
- Q: Where exactly does "· today" appear? → A: **Derived** (03 §1 "the current day appends '· today' to the total"; catalog `plan.week.todayNote` = "{total} · today"; picture). The day header is a frameless button (minimum height 52) with the day name on the first line and the day total on the second; on the current day the second line reads "{total} · today" (pt-BR "{total} · hoje"), e.g. "1h · today". The day name itself never changes. Only one day carries the marker.
- Q: What does an empty day show? → A: **Derived** (03 §1; picture). Its body shows "Rest" ("Descanso", catalog `plan.week.rest`) in 13 `text.tertiary`. **Default** (picture shows "Livre" as the total of an empty day, but the catalog has no key): the total line of an empty day reads "0 min", following the duration format, so "today" on an empty day reads "0 min · today". No new total wording is introduced.
- Q: How are totals and stats formatted? → A: **Derived** (04 §5.3; 02 §10 inline stat; catalog `plan.weekTotal`, `plan.studyDays`, `plan.studyDaysValue`). Block and day totals below 60 minutes show "Y min"; from 60 minutes on they show hours, "h" and two-digit minutes ("1h 05", "4h 05"; exactly 60 → "1h 00"). This replaces 005's "X h Y min" wording. The header shows two inline stats with no card, each a 13 label above a display-600 24 value: "Week total" with the week total, and "Practice days" with "{count} of 7" ("5 of 7"), where count is the number of days with at least one block (0–7). The 005 over-240-minute day highlight (icon plus visible text, never colour alone; exactly 240 not highlighted) is kept on the day total line.
- Q: What does the page header contain? → A: **Derived** (02 §7; breakdown; picture; catalog `plan.intro`, `plan.practiceToday`). Left: the plan's stored name as the `h1` (the default plan is named from `plan.default_name`) and, below it, the subtitle `plan.intro` in `text.secondary`. Right, baseline-aligned: the two inline stats followed by "Practice today" as the page's primary button. The two sides stack when width runs out. The "My plans" link shown in the picture is NOT added (scope boundary). "Practice today" keeps 005's behavior: it navigates to the Practice destination whenever a plan exists, even on a rest day, subject to the existing leave warning.
- Q: Where does the saving indicator live and what does it show? → A: **Derived** (04 §3.1; 012 system states) **+ Default** (placement). The 012 save indicator (Saving…, Saved for 3 seconds, Not saved with "Try again") sits in the page header aside, before the stats, and is announced politely ("Not saved" immediately). Every change made on this screen (add, stepper step, typed value, notes, tool toggle, move, duplicate, remove) drives it. A block changed while offline or not yet confirmed takes the 04 §3.2 pending appearance: a 2-point dashed border and "not saved yet" appended to its metadata line. Nothing the user typed is discarded on a failed save.
- Q: How are the columns laid out and in which order do they stack? → A: **Derived** (04 §1.2 Plan row; 04 §1.3; picture). Library column (base 260) first in source order, on the left; main column (base 560, much higher growth) on the right, holding the week card and, below it, the selected block editor card; spaced 24. The columns stack on their own when they no longer fit, in source order (library above the week), with no fixed breakpoint. The library does not stick while scrolling. The week grid has a minimum width of 920 and scrolls horizontally inside its card when the card is narrower; the page never scrolls sideways at any width from 320 to 1920. At 320 the page side margin may drop to 16. This replaces 005's "library below the week" placement.
- Q: What do the week, day and block look like exactly? → A: **Derived** (03 §1–2). Week card padding 20; seven equal columns spaced 10. Day column: padding 8, `radius.lg`, 1-point border; selected day = `accent.default` border plus `bg.day-selected` background; others = `border.subtle`, no background. Block: a button with `bg.raised`, `radius.md`, padding 10, minimum height 64, a 2-point border that is transparent when unselected and `accent.default` when selected (so selection shifts nothing); three lines: category dot (8) and category name (12 `text.secondary`); exercise name (14, weight 500, line height 1.3); metadata (12 `text.tertiary`) "{duration} min · {start}→{target} bpm". Selection is also announced (not colour alone): the selected day header and selected block expose a pressed/current state to assistive technology.
- Q: How is the long-name clamp done? → A: **Derived** (breakdown proposal for the 06 §5 known defect) **+ Default** (mechanics). In a day column, the exercise name is visually limited to two lines with a trailing ellipsis at every width (not only 1440). The block button's accessible name contains the full, unclamped exercise name plus category, duration and tempos, so screen readers never hear a truncated name. The full name is also visible in the editor heading when the block is selected. Names are not clamped in the library or the editor. Testable: a 60-character name renders at most two line boxes in a day column at 1440, and the block's accessible name contains all 60 characters.
- Q: What does the library show and how does it behave? → A: **Derived** (03 §3; 02 §2.1 minimum chip; 005 library clarification; 009 FR-004; picture; catalog `plan.library.*`). Card with title "Library", then "Tap to add to **{day}**" (`plan.library.addTo`, day name in weight 600), updated whenever the selected day changes; then "Create new exercise" (`plan.library.create`) as an outline button to the existing new-exercise address; then the search field ("Search exercises", placeholder "Exercise name") and the category filter as single-choice minimum toggle chips ("All" first and initially selected, then each category with its dot), visually 36 high with a 44-point hit area. Each item is a button (`bg.page`, `border.subtle`, `radius.md`, padding 8 × 12, minimum height 56): category dot (10), name (weight 500) with "{category} · {duration} min" below (13 `text.tertiary`), and a plus icon on the right. Its accessible name states the exercise and the target day ("Add Major scales to Friday"). Templates and own exercises appear in one list exactly as 009 FR-004 requires; the origin is not shown on library items (the design shows none). Search, filter, order, invitation and no-results behavior are unchanged from 005/009; the no-results text is `plan.library.empty` ("No exercises match this filter.") with "Clear filters".
- Q: What is in the selected block editor and in which order? → A: **Derived** (03 §4; picture; catalog `plan.block.*`, `common.duplicate`). Card below the week. Header: "{category} · {day}" in 13 `text.tertiary`, then the exercise name as `h2-large`. Action group (secondary buttons, text 14), in this order: "Move up", "Move down", "Previous day", "Next day", "Duplicate", then "Remove block" as an outline button, last. Then the tempo-rule text `plan.block.defaultsNote` in 14 `text.tertiary`, unchanged catalog copy. Then three steppers side by side (basis 200–240, spaced 16, wrapping): "Duration" (min), "Starting tempo" (bpm), "Target tempo" (bpm). Then two columns: "Tools while practicing" chips and "Notes for this block" text area (placeholder `plan.block.notesPlaceholder`, three rows, vertical resize only). With no block selected, the card shows only the sentence `plan.block.none` ("Select a block in the week to adjust its duration, tempo and tools.").
- Q: What are the stepper limits and steps? → A: **Derived** (005 FR-007; 014 stepper clarifications; 02 §4). Duration 5–120 min, step 5. Starting and target tempo 40–240 bpm, step 1, **independent of each other** (starting tempo above target is accepted, per 005). At a limit the value stops and that button is disabled (e.g. starting tempo 240 → "+" disabled; duration 5 → "−" disabled). Each −/+ button is a 44-point circle labelled "Decrease {label}" / "Increase {label}" (`common.decrease` / `common.increase`). As in 014, the value is also a numeric field that accepts typed digits and Up/Down arrows (one step); a typed out-of-range or off-step value shows the existing validation message below the stepper and is not stored, the block keeping its last valid value. This replaces the earlier assumption that target tempo is never below starting tempo.
- Q: Which tool chips are shown? → A: **Derived** (005 clarification: only the metronome is settable in this wave and other values are refused) **+ Default** (the picture shows four chips). Only the "Metronome" toggle chip is shown, following the single selection rule (02 §2) and announcing its on/off state; tuner, fretboard & scales and recorder chips are added by the features that deliver those tools. A new block starts with it off; duplicating copies it.
- Q: How do the actions behave and when are they unavailable? → A: **Derived** (005 FR-010, FR-011). Move up/down swap with the neighbour in the same day. Previous/next day put the block at the end of the adjacent day; the block stays selected and its day becomes the selected day. The week does not wrap. Unavailable actions are disabled and announced: "Move up" on a day's first block, "Move down" on its last (both for a day's only block), "Previous day" on Monday, "Next day" on Sunday, and "Previous day"/"Next day" when the destination day already has 30 blocks. Duplicate puts a copy right below the original and selects it; duplicating into a full day is refused with the day-full message. "Remove block" removes immediately with no confirmation or undo; afterwards no block is selected, the day stays selected, and focus moves to that day's header.
- Q: Which languages ship? → A: **Derived** (013 and 014 precedent; 04 §6). Portuguese is shown on screen in this wave. Every string comes from the catalog, and the English text is kept in step under the same keys, so switching language needs no new copy. Strings the screen needs that are missing from the catalog are added in both languages in the same change, with plurals and no concatenation from fragments. No exclamation marks.
- Q: Which themes and states apply? → A: **Derived** (011, 012; Principle V). The screen works in dark and light themes with 4.5:1 text contrast. While the plan loads, the week and editor show the 012 card skeleton after 300 ms; a load failure shows the 012 load-failure block with "Try again"; the 012 offline banner applies. Reduced motion disables transitions.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - See the week at a glance (Priority: P1)

A guitarist opens their plan and immediately sees the whole week: a header with the plan title and subtitle, inline stats for the week's total time and practice days, and a "Practice today" action. Below, an exercise library sits on the side and the week fills the main column as seven equal day columns, Monday to Sunday, inside a card. Each day header shows the day name and day total; today's total line adds "· today". The selected day is framed with an accent border and slightly lighter background. An empty day says "Rest". Each block is a compact button with three lines: category dot and category name, exercise name, and "15 min · 96→120 bpm".

**Why this priority**: Seeing what each day holds is the purpose of the screen; every other action builds on it.

**Independent Test**: Open a plan with blocks on several days and verify the header, stats, seven day columns, today marker, selection frame, "Rest" on empty days and block content.

**Acceptance Scenarios**:

1. **Given** a plan with 245 minutes over 5 days, **When** the screen opens, **Then** the header shows the plan name, the subtitle, "Week total" "4h 05", "Practice days" "5 of 7" and the "Practice today" primary button.
2. **Given** the current day is Wednesday and Wednesday totals 40 minutes, **When** the week renders, **Then** Wednesday's header shows "Wednesday" with "40 min · today" below it, and no other day carries "· today".
3. **Given** a day with no blocks, **When** the week renders, **Then** that day shows "Rest" and its total reads "0 min".
4. **Given** the screen just loaded, **When** the week renders, **Then** today is the selected day (accent frame and lighter background, announced as selected) and no block is selected.
5. **Given** a selected day and a selected block, **When** the week renders, **Then** the block has an accent border and selecting or deselecting it changes the position of no other element (the 2-point border is always reserved).
6. **Given** a viewport narrower than the week's 920-point minimum, **When** the week renders, **Then** the week scrolls sideways inside its card and the page itself does not scroll sideways, at every width from 320 to 1920.
7. **Given** an exercise name that would wrap to three lines in a day column at 1440 points, **When** it renders, **Then** it is clamped to two lines with an ellipsis and the block's accessible name contains the full name.
8. **Given** a day whose total exceeds 240 minutes, **When** the week renders, **Then** its total is highlighted with an icon and visible text; a day of exactly 240 minutes is not highlighted.

---

### User Story 2 - Add exercises from the library (Priority: P1)

The side library lists the user's exercises and templates; each item shows category dot, name, category and duration, and a plus icon. The library header says where a tap goes ("Tap to add to Friday"). Tapping an item appends a block to the end of the selected day, selects it, and the saving indicator confirms it.

**Why this priority**: Building the plan is the primary editing action.

**Independent Test**: Select Friday, tap a library item, verify a block appears at the end of Friday, is selected, and the saving indicator confirms.

**Acceptance Scenarios**:

1. **Given** Friday is selected, **When** the library header renders, **Then** it reads "Tap to add to Friday" and each item's accessible name reads "Add {exercise} to Friday".
2. **Given** Friday is selected, **When** the user taps a library item, **Then** a block for that exercise appears at the end of Friday and becomes the selected block, the day and week totals and practice-day count update, and the saving indicator shows "Saving…" then "Saved".
3. **Given** the user selects another day by its header, **When** the library header re-renders, **Then** it names that day and any block selection is cleared.
4. **Given** the selected day already has 30 blocks, **When** the user taps a library item, **Then** no block is added and the day-full message is shown.
5. **Given** a search or category chip that matches nothing, **When** the library renders, **Then** it says "No exercises match this filter." and offers "Clear filters".

---

### User Story 3 - Edit the selected block (Priority: P2)

Selecting a block opens the selected block editor card: category and day, the block name, the tempo rule explanation, three steppers (duration, starting tempo, target tempo) that stop and disable at their limits, the metronome tool chip and a block notes field. Actions — move up, move down, previous day, next day, duplicate — are secondary buttons; "Remove block" is an outline button, last. With no block selected, the card asks the user to select one.

**Why this priority**: Fine-tuning blocks is essential but secondary to seeing and building the week.

**Independent Test**: Select a block, change each stepper, use each action, and confirm results in the week; remove the block and verify the prompt.

**Acceptance Scenarios**:

1. **Given** no block is selected, **When** the card renders, **Then** it shows only "Select a block in the week to adjust its duration, tempo and tools."
2. **Given** a selected block, **When** the card renders, **Then** it shows "{category} · {day}", the exercise name, the actions in the order Move up, Move down, Previous day, Next day, Duplicate, Remove block (last, outline), the tempo-rule text, the Duration, Starting tempo and Target tempo steppers, the Metronome chip and the notes field.
3. **Given** starting tempo is 240, **When** the user views its stepper, **Then** "Increase Starting tempo" is disabled and the value stays 240; likewise "−" at 40, duration "+" at 120 and "−" at 5, and target tempo at 40 and 240.
4. **Given** starting tempo 130 and target tempo 120, **When** the user steps either value, **Then** both values are accepted independently.
5. **Given** a selected block, **When** the user steps duration from 15 to 20, **Then** the block's metadata line, the day total and the week total update and the saving indicator confirms.
6. **Given** a selected block, **When** the user moves it up, down, to the previous day or next day, or duplicates it, **Then** the week reflects the change, the moved block or the copy is selected (its day becoming the selected day), and the saving indicator confirms.
7. **Given** a selected block, **When** the user removes it, **Then** it disappears immediately with no confirmation, totals update, the editor returns to its empty prompt, the day stays selected and focus moves to that day's header.
8. **Given** a day's only block on Monday, **When** it is selected, **Then** Move up, Move down and Previous day are disabled and announced as unavailable; **Given** a block on Sunday, Next day is disabled; **Given** a destination day with 30 blocks, the move toward it is disabled.

---

### Edge Cases

- A plan with no blocks at all: all seven days read "Rest" with "0 min", the week total is "0 min", practice days "0 of 7", "Practice today" remains available.
- An empty library (no own exercises and no visible templates): the library shows the existing empty-library invitation to create an exercise instead of an empty box.
- Removing the selected block clears the block selection and keeps its day selected; moving it across days keeps it selected and selects its new day.
- Saving fails or the device is offline: the save indicator shows "Not saved. Your changes are still on screen." with "Try again", pending blocks get the dashed border and "not saved yet", and the user's edit is not lost.
- Very long notes or names are shown as plain text, never interpreted; names are clamped to two lines only inside day columns.
- Today falls on a day with no blocks: its total line reads "0 min · today" and its body "Rest".
- Widths from 320 to 1920 points remain usable; the library and main columns stack (library first) when they no longer fit side by side.
- The user has no plan yet: the existing empty state offering to create one is shown, restyled on the design system.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The screen MUST show a page header with the plan name as title, the subtitle `plan.intro`, inline stats "Week total" and "Practice days" ("{count} of 7"), and "Practice today" as the primary button; "Practice today" navigates to the Practice destination whenever a plan exists.
- **FR-002**: The screen MUST lay out the library column (base 260, first in source order) and a growing main column (base 560) holding the week card and, below it, the selected block editor card; the columns stack in source order when they no longer fit.
- **FR-003**: The week MUST be seven equal day columns, Monday to Sunday, inside a card, with a 920-point minimum grid width; when narrower it MUST scroll sideways inside the card, never the page, at every width from 320 to 1920.
- **FR-004**: Each day header MUST be a button showing the day name and, below it, the day total; on the current day (browser time zone at load or reconnection, America/Sao_Paulo by default) the total line MUST read "{total} · today".
- **FR-005**: Today MUST be the selected day on load with no block selected. The selected day MUST be marked by an accent border and slightly lighter background and announced as selected; today MUST be marked only by the word. Selecting a block selects its day; selecting a day clears the block selection.
- **FR-006**: An empty day MUST show "Rest" and a total of "0 min".
- **FR-007**: Each block MUST be a compact button with three lines: category dot and category name; exercise name; metadata "{duration} min · {start}→{target} bpm".
- **FR-008**: The selected block MUST have an accent border whose 2-point space is reserved on unselected blocks so nothing shifts on selection; the selected block MUST be announced as selected.
- **FR-009**: Exercise names in day columns MUST be clamped to two lines with an ellipsis, and the block's accessible name MUST contain the full name.
- **FR-010**: Library items MUST be buttons showing category dot, name, "{category} · {duration} min" and a plus icon, with accessible name "Add {exercise} to {day}"; the library header MUST read "Tap to add to {selected day}"; the library MUST offer "Create new exercise", search and single-choice category chips with "All", keeping 005/009 search, filter, order, invitation and no-results behavior.
- **FR-011**: Tapping a library item MUST add a block at the end of the selected day and select it, and the saving indicator MUST confirm it; adding to a day with 30 blocks MUST be refused with the day-full message.
- **FR-012**: The selected block editor MUST show "{category} · {day}", the exercise name, the tempo-rule text `plan.block.defaultsNote`, steppers for duration (5–120, step 5), starting tempo and target tempo (40–240, step 1, independent of each other), the Metronome toggle chip (the only tool shown in this wave) and a block notes field (up to 2,000 characters).
- **FR-013**: Steppers MUST stop at their limits and disable the corresponding button; their −/+ buttons MUST be labelled "Decrease {label}" / "Increase {label}"; values MUST also accept typing and Up/Down arrows, with out-of-range or off-step typed values rejected by the existing message and not stored.
- **FR-014**: The editor MUST offer, in order, Move up, Move down, Previous day, Next day and Duplicate as secondary buttons and "Remove block" as an outline button placed last; unavailable actions (005 FR-010 rules, including a full destination day) MUST be disabled and announced.
- **FR-015**: With no block selected, the editor card MUST show only the sentence asking the user to select a block.
- **FR-016**: Edits MUST be saved to the user's own plan without a save button and survive reload; one user MUST NOT see or change another user's plan; all 005 plan behaviors remain unchanged.
- **FR-017**: All text MUST come from the catalog; Portuguese is shown in this wave and English MUST be kept in step under the same keys, with correct plurals and interpolation; missing strings are added in both languages; user-supplied text MUST be displayed as plain text.
- **FR-018**: Every control MUST have an accessible name, be fully keyboard operable with visible focus, meet 4.5:1 contrast and 44-point touch targets (including category chips with a 36-point look), and convey selection and today without relying on colour alone; animations MUST respect reduced motion.
- **FR-019**: The screen MUST use the established design system (tokens, shell, steppers, inline stats, skeleton, save indicator, pending appearance, offline banner, load failure) in both dark and light themes; totals MUST use "Y min" below 60 and "Xh MM" from 60 on; a day total over 240 minutes MUST be highlighted with an icon and visible text.
- **FR-020**: This feature MUST NOT add multiple plans, a "My plans" screen or a "My plans" link.

### Key Entities

- **Plan**: The user's weekly practice plan; has a name and seven days.
- **Day**: One of Monday–Sunday; holds an ordered list of up to 30 blocks and a total duration; may be selected or be today.
- **Block**: An exercise placed on a day, with duration, starting tempo, target tempo, tools, notes and position.
- **Library item**: One of the user's exercises or a visible template, with category and default duration, available to add as a block.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user can identify what is planned on any given day, and which day is today and which is selected, within 5 seconds of opening the screen.
- **SC-002**: A user can add an exercise to a chosen day in two interactions (select day, tap item) with the "Saved" confirmation shown within 1 second on a normal connection.
- **SC-003**: Selecting a block or day causes zero layout shift of surrounding content.
- **SC-004**: At every width from 320 to 1920 points the page has no sideways scrolling; only the week card scrolls when narrower than its 920-point grid.
- **SC-005**: 100% of controls on the screen pass keyboard-only operation and automated accessibility checks at WCAG 2.x AA, in both themes; 100% of the screen's strings exist in both Portuguese and English in the catalog.
- **SC-006**: Every stepper stops at its limit in 100% of cases, with the limiting button disabled.
- **SC-007**: No exercise name occupies more than two lines in a day column at 1440 points wide.

## Assumptions

- The plan data model, plan behavior (005), exercise library and templates (003, 009), and the shell, system states, theme and exercise screens (010–014) already exist; this feature rebuilds the plan screen on the design system without changing stored data.
- A single plan per user exists for now; multiple plans and "My plans" arrive with 002-ready-made-plans/001-multiple-plans.
- The week starts on Monday; "today" uses the browser time zone, as in 005.
- Tempo values are independent (starting above target is accepted), as in 005 and 014.
- The two-line clamp for long names is the breakdown's proposal for the known design defect and is adopted for every width.
- Only the metronome tool chip is shown until the tuner, fretboard and recorder features deliver their tools.
