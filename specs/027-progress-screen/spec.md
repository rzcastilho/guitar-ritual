# Feature Specification: Weekly Progress Screen

**Feature Branch**: `feature/027-progress-screen`

**Created**: 2026-12-11

**Status**: Clarified

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/004-progress/001-progress-screen.md (id 001, progress-screen)."

## Clarifications

### Session 2026-12-11

Sources cited: constitution (C-§), breakdown prompt (BD), product specification `specs/autonomous/guitar-ritual/` (FR-14.x, EC-7.x, DM-x, DR-8, A-17, Q-x), design system `docs/system-design/` incl. the screen source `screens/source/Progresso.dc.html` (DS), existing code and earlier specs (CODE).

- Q: Which time zone decides "this week", "today" and the day of an entry? → A: **Derived** (DR-8, A-17, CODE: the practice screen already uses the device's time zone with the fallback America/Sao_Paulo; the user profile stores no time zone). The **device's time zone** is used; if it is missing or not recognized, **America/Sao_Paulo** is used. The server's own time zone never matters. The week runs from Monday 00:00 to Sunday 23:59:59.999 in that zone. The totals and chart are never computed in another zone: until the device's zone is known, they show a loading placeholder instead of numbers.
- Q: Which day does a completed session count on? → A: **Derived** (DM-10 "Date — in the user's time zone", EC-7.7, Q-17). Each completed session counts on its recorded date, which is the day it was practiced in the user's zone at that time. This holds even when the blocks practiced belonged to another day of the plan. More than one completed session per day is allowed, and their minutes add up on that day. A session's minutes are the whole number of minutes recorded on it (the sum of its completed blocks' durations, DM-10), so no rounding is applied.
- Q: Which day does a tempo entry count on? → A: **Derived** (FR-14.1, DM-11). An entry counts on the calendar day of its logged date-and-time, converted to the device's zone. Entries the user deleted (FR-14.3) never count anywhere on the screen.
- Q: What does "tempos logged" count? → A: **Default.** It counts the user's non-deleted tempo entries logged this week, for every exercise, including exercises deleted since.
- Q: Does the per-exercise section cover only this week or all history? → A: **Derived** (DS: the screen source builds the rows from all log entries and filters only the totals by week; FR-14.8 "for each exercise with log entries"). It covers **all history**. "First tempo" is the oldest non-deleted entry ever logged for the exercise, and "last" is the newest. Order is by logged date-and-time; entries logged at the same instant are ordered by when the server received them. An exercise appears if it has at least one non-deleted entry, whenever that entry was logged.
- Q: How are exercises grouped and named? → A: **Default** (CODE: entries keep the name they had when their exercise is deleted, R-03). An existing exercise groups its entries and shows its **current** name, so a renamed exercise appears once, under the new name. Entries of deleted exercises are grouped by the name they had, and the row is marked "deleted". Two deleted exercises that had the same name share one row.
- Q: In what order are the exercise rows listed? → A: **Derived** (DS: rows appear in the order of each exercise's first entry). Rows are ordered by the date-and-time of each exercise's **first** entry, oldest first. Ties are broken by name, alphabetically. All rows are listed, with no limit and no paging.
- Q: What is the "most recent block in the active plan" when the exercise appears in several blocks? → A: **Derived** (DS: the screen source walks the plan Monday→Sunday and block by block, and the last block wins; FR-14.11). It is the exercise's block that comes **last** in the active plan's week order: latest day from Monday to Sunday, then last position within that day. That block's target is used. If the user has no active plan, or the exercise has no block in it, the exercise's default target is used.
- Q: What target does a deleted exercise's row show? → A: **Default** (CODE: a deleted exercise's blocks are removed with it, and entries do not store a target). A deleted exercise has no target. Its row shows the last tempo, the first tempo, the number of entries and the "deleted" mark. It shows no target, no amount left and no bar, and claims nothing it cannot know. This replaces the earlier "last known target" edge case.
- Q: What exact text does a row show? → A: **Derived** (DS row layout; BD scenario values). The row has the exercise name, the headline "**<last> bpm** of <target>", the bar, and the note "Started at <first> bpm · <n entries> · <remaining> bpm to go". The note ends in "· target reached" instead when the target is reached. The breakdown string "104 · target 120 · 16 to go" fixes the **information** shown (last 104, target 120, 16 left), not literal copy. All wording comes from the PT/EN catalogs as whole sentences with ICU plurals, never concatenated fragments (DS 04 §6.1).
- Q: How is the bar fill computed and exposed? → A: **Derived** (EC-7.2–7.4, DS formula, DS 04 "progress bars expose minimum, maximum and value"). When target > first, fill = (last − first) / (target − first), clamped to 0–100% and rounded to the nearest whole percent (halves round up). When target ≤ first, fill is 100% if last ≥ target and 0% otherwise. When last ≥ target, the fill is always 100% and the note says "target reached". The bar is a progress bar with minimum 0, maximum 100 and the fill as its value. Its accessible name contains the exercise name, last, first and target tempos, and either the remaining amount or "target reached".
- Q: What happens to "remaining" when the last entry is below the first? → A: **Derived** (EC-7.4). Remaining = target − last, as usual. The bar is empty. The note uses the same neutral wording as any other row, with no warning text, no warning or error color and no icon.
- Q: What does the screen show with no data at all? → A: **Derived** (DS screen source: when the user has no completed session **and** no tempo entry, ever, the screen shows sample data with a "Sample data · complete a session to see yours" tag; EC-7.1, FR-14.9). The page shows a clearly tagged **sample week** with fixed sample values: 45, 50 and 40 minutes on Monday, Tuesday and Wednesday, 3 sessions, 7 tempos, and three sample exercise rows. All sample texts, including the exercise names, come from the catalogs. The tag "Sample data · complete a session to see yours" explains how real data appears and is part of the page text read by assistive technology. The tiles' notes say the numbers are sample values. As soon as the user has any completed session or any non-deleted tempo entry, the sample data disappears for good and only real data is shown.
- Q: Which action leads to practice? → A: **Derived** (DS: "Practice today" primary button in the page header). A "Practice today" primary action leading to the Practice screen is always present in the page header. With no data, it is the one action that leads to practice.
- Q: What does the exercise section show when there are sessions but no tempo entries? → A: **Derived** (DS empty text). It shows: "No tempo logged yet. During practice, use 'Log clean tempo' in each block." The wording comes from the catalogs and names the existing control's label.
- Q: How are per-day values made available on hover, on focus and to screen readers? → A: **Derived** (DS chart; C-§V). Each of the seven days can be reached with the keyboard and shows "<day>: <n> min" on hover and on focus. The chart also has a text alternative listing all seven days with their minutes. Only the day with the most minutes and today have a value shown above the bar at rest. Today is marked by a bold day label and by the caption "Today is <weekday>", so the mark never depends on color alone. Days with zero minutes show no bar and are announced as "0 min".
- Q: Where does Progress sit in the main menu? → A: **Derived** (DS picture: Plan, Practice, Exercises, Gallery, Progress). It is the last destination, after Gallery. The route is `/progress`, as recorded in `06-screens.md`.
- Q: Does the screen update live, or across midnight or a week change while open? → A: **Default.** Values are computed when the screen loads. They are not pushed live, and they refresh on the next load or navigation. Facts still pending on the device (offline queue, C-§I) appear once the server has them.
- Q: Does the end-of-session summary link work offline? → A: **Default.** The link is always shown in the summary. Following it needs a connection, like any other menu destination.
- Q: Study streaks (Q-16)? → A: **Derived** (BD scope boundary). Out of scope.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - See this week's study totals (Priority: P1)

At the end of the week, the guitarist opens **Progress** from the main menu to see how much they studied. The screen shows three numbers for the current week (Monday to Sunday, in the device's time zone, falling back to America/Sao_Paulo): minutes in completed sessions, completed sessions, and tempos logged. Below them, a per-day chart shows minutes for each day of the week, with today highlighted. Each day's exact value is available on hover and on keyboard focus, and is also exposed as text for assistive technology, not only visually.

**Why this priority**: it is the core motivation loop: "how much did I study?" It delivers value on its own, even without the per-exercise section.

**Independent Test**: complete sessions on different days of the week, open Progress, and check the three totals and the per-day values.

**Acceptance Scenarios**:

1. **Given** completed sessions this week totalling 95 minutes across 4 sessions and 6 non-deleted tempo entries logged this week, **When** the user opens Progress, **Then** the three numbers read 95 minutes, 4 sessions and 6 tempos.
2. **Given** sessions completed on Monday and Wednesday, **When** the user views the per-day chart, **Then** seven days appear Monday to Sunday, each with its minutes, days without study show zero, and today is marked by a bold label and the caption "Today is <weekday>" (not by color alone).
3. **Given** the per-day chart, **When** the user hovers or keyboard-focuses a day, **Then** "<day>: <n> min" is shown, and the chart's text alternative lists all seven days with their minutes.
4. **Given** a session completed last week, **When** the user opens Progress, **Then** it does not count toward this week's numbers.
5. **Given** a device whose time zone places a late-evening tempo entry on a different calendar day than UTC, **When** the week and days are computed, **Then** the device's time zone decides which day and week the entry belongs to. Sessions count on their recorded date.
6. **Given** a session that was started but not completed, **When** the totals are computed, **Then** it contributes no minutes and no completed session.
7. **Given** two completed sessions with the same date (today's blocks and another day's blocks practiced today), **When** totals are computed, **Then** both count as sessions and their minutes add up on that date.
8. **Given** a tempo entry the user deleted, **When** totals are computed, **Then** it is not counted.
9. **Given** the device reports no or an unknown time zone, **When** the week is computed, **Then** America/Sao_Paulo is used.

---

### User Story 2 - See per-exercise improvement (Priority: P1)

For each exercise that has at least one non-deleted tempo entry (all history), the screen shows the last clean tempo, the target, the first tempo, the number of entries, how far is left to the target, and a bar representing the path from the first entry to the target. A reached target is stated in text. The target used is the one in the exercise's last block, in week order, of the active plan; with no such block, the exercise's default target.

**Why this priority**: it answers "what improved?", the second half of the feature's purpose.

**Independent Test**: log tempo entries for an exercise and check the row's numbers and bar for each scenario below.

**Acceptance Scenarios**:

1. **Given** an exercise whose entries went from 80 to 104 bpm with target 120, **When** the user views its row, **Then** it shows last 104, target 120, first 80 and "16 bpm to go", and the bar's value is 60 (24 of the 40-bpm path).
2. **Given** the last entry exceeds or equals the target, **When** the row is shown, **Then** the bar's value is 100 and the note states "target reached" with no "to go" amount.
3. **Given** the last entry is lower than the first, **When** the row is shown, **Then** the bar's value is 0 and the numbers show the drop in the same neutral wording and styling as any other row (no warning text, color or icon).
4. **Given** a single entry of 80 with target 120, **When** the row is shown, **Then** it shows the value 80, the target 120, "1 entry" and "40 bpm to go", and the bar's value is 0.
5. **Given** an exercise deleted after entries were logged, **When** the screen is shown, **Then** it appears under the name it had, marked "deleted", with last, first and entry count, and with no target, remaining amount or bar.
6. **Given** an exercise in two blocks of the active plan (Tuesday target 100, Friday target 110), **When** its target is determined, **Then** 110 is used. **Given** it has no block in the active plan, or there is no active plan, **Then** the exercise's default target is used.
7. **Given** the bar and the note, **When** read by assistive technology, **Then** the bar exposes minimum 0, maximum 100 and its value. Its accessible name and the note give the values and either the remaining distance or the reached state as text.
8. **Given** target 100 and first entry 110 (target ≤ first), **When** the last entry is 105, **Then** the bar's value is 100 and "target reached" is stated. **When** the target is 120 and both first and last are 120, **Then** the same applies with no division by zero.
9. **Given** three exercises whose first entries were logged on different dates, **When** the section is shown, **Then** rows are ordered by first-entry date, oldest first.
10. **Given** an exercise renamed after entries were logged, **When** the row is shown, **Then** all its entries appear in one row under the current name.

---

### User Story 3 - Reach Progress and get guidance when empty (Priority: P2)

The main menu gains a **Progress** destination, after Gallery. The end-of-session summary gains a link to the screen. When the user has no completed session and no tempo entry at all, the screen shows a clearly tagged sample week that explains how real data appears, and a "Practice today" action leads to practice.

**Why this priority**: navigation and empty state make the screen discoverable and safe for new users, but the data views carry the value.

**Independent Test**: open the main menu and the end-of-session summary, follow the links; open Progress with a brand-new account.

**Acceptance Scenarios**:

1. **Given** any signed-in screen, **When** the user opens the main menu, **Then** a Progress destination is present after Gallery and leads to `/progress`, and it is marked as current (selected state and `aria-current="page"`) while on that screen.
2. **Given** a session was just completed, **When** the summary is shown, **Then** it contains a link to Progress.
3. **Given** a user with no completed session and no non-deleted tempo entry ever, **When** they open Progress, **Then** the sample week is shown with the tag "Sample data · complete a session to see yours", and the "Practice today" action leads to the Practice screen.
4. **Given** sessions exist but no tempo entries, **When** the screen is shown, **Then** real totals and chart appear (no sample data), and the exercise section says no tempo has been logged yet and that "Log clean tempo" in each block makes exercises appear.
5. **Given** the user has a single completed session or a single tempo entry (of any week), **When** they open Progress, **Then** no sample data or sample tag is shown.
6. **Given** any state, **When** the screen is shown, **Then** the "Practice today" primary action is present in the page header.

---

### Edge Cases

- Week boundary: a session recorded on Sunday belongs to the ending week. At Monday 00:00 in the device's zone a new week starts with zeros. A tempo entry logged Sunday 23:59 local counts in the ending week.
- If the device's time zone is unknown, America/Sao_Paulo is used. Until the device's zone is known, the totals and chart show a loading placeholder.
- Target equal to the first tempo (zero-length path): the bar is full if the last entry reaches the target and empty otherwise. There is no division by zero and no misleading percentage.
- Target lower than the first tempo: treated like a zero-length path, and reached if the last entry meets or exceeds the target.
- Last entry equal to the first, with a higher target: the bar is empty and the note shows "<target − last> bpm to go".
- Exercise with entries but no block in the active plan, or no active plan: the default target is used.
- Deleted exercise: shown by the name it had and marked deleted, with no target, no remaining amount and no bar. Two deleted exercises with the same former name share one row.
- Renamed exercise: one row, under its current name.
- Deleted tempo entries are ignored everywhere. If deleting entries leaves an exercise with none, its row disappears. If it leaves the user with no session and no entry, the sample week returns.
- Long exercise names and many exercises: rows wrap and remain usable from 320 to 1920 points wide. Columns stack according to DS 04 §1.2 (minutes per day 420, tempo per exercise 520, growth ratio 1:2).
- Texts and numbers are available in Portuguese and English with correct plurals (e.g. "1 entry" / "2 entries"), including the sample data.
- Another user's sessions, entries or exercises never appear.
- Pending (not yet synced) offline facts are not included until the server has them. Values refresh on the next load. The screen does not update live.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The main menu MUST include a Progress destination, placed after Gallery, that opens `/progress` and is shown as current (selected state and `aria-current="page"`) while on it.
- **FR-002**: The screen MUST show, for the current week (Monday 00:00 to Sunday 23:59:59.999 in the device's time zone, falling back to America/Sao_Paulo), minutes in completed sessions, number of completed sessions, and number of non-deleted tempo entries logged. Until the zone is known, these values MUST show a loading placeholder instead of numbers computed in another zone.
- **FR-003**: Only completed sessions MUST count toward minutes and session totals, each on its recorded date, with several sessions on one date adding up. Tempo entries MUST count on the calendar day of their logged date-and-time in the device's zone. Deleted tempo entries MUST never count.
- **FR-004**: The screen MUST show minutes per day for the seven days of the week, Monday to Sunday, with zero for days without study. Today MUST be marked by a bold day label and the caption "Today is <weekday>", not by color alone.
- **FR-005**: Each day MUST be reachable by keyboard and MUST show "<day>: <n> min" on hover and on focus. The chart MUST have a text alternative listing all seven days with their minutes.
- **FR-006**: For each exercise with at least one non-deleted tempo entry, over all history, the screen MUST show the last tempo (newest entry), the target, the first tempo (oldest entry), the number of entries, the amount left to the target (target − last), and a bar for the path from the first entry to the target. Rows MUST be ordered by first-entry date-and-time, oldest first, with ties broken by name. All rows MUST be listed.
- **FR-007**: While the target is not reached, the row MUST convey last, target and remaining: the headline "<last> bpm of <target>" and the note "Started at <first> bpm · <n entries> · <remaining> bpm to go", both from catalog sentences. When target > first, the bar fill MUST be (last − first) / (target − first), clamped to 0–100% and rounded to the nearest whole percent.
- **FR-008**: When the last entry meets or exceeds the target, the bar MUST be full (100) and the note MUST state "target reached" in text, with no "to go" amount. When target ≤ first, the bar MUST be full if last ≥ target and empty otherwise.
- **FR-009**: When the last entry is lower than the first, the bar MUST be empty and the numbers MUST show the drop in the same neutral wording and styling as other rows (no warning text, color or icon).
- **FR-010**: With a single entry, the row MUST show the value, the target and "1 entry", with correct singular and plural for any count.
- **FR-011**: The target MUST be the one in the exercise's block that comes last in the active plan's week order (latest day Monday→Sunday, then last position in the day). With no such block, or no active plan, the exercise's default target MUST be used.
- **FR-012**: Entries of deleted exercises MUST still appear in a row under the name the exercise had, marked "deleted", showing last, first and entry count and no target, remaining amount or bar. Entries of an existing exercise MUST appear in one row under its current name.
- **FR-013**: When the user has no completed session and no non-deleted tempo entry, ever, the screen MUST show the fixed, catalog-translated sample week (45/50/40 minutes on Monday–Wednesday, 3 sessions, 7 tempos, three sample exercise rows) with the tag "Sample data · complete a session to see yours". As soon as any real session or entry exists, sample data MUST NOT be shown. When sessions exist but no entries, the exercise section MUST say that "Log clean tempo" in each block makes exercises appear.
- **FR-013a**: The page header MUST always show a "Practice today" primary action that leads to the Practice screen.
- **FR-014**: The end-of-session summary MUST contain a link to the Progress screen.
- **FR-015**: A user MUST see only their own data on the screen.
- **FR-016**: Bar and status information MUST not depend on color alone and MUST be understandable as text. Each bar MUST expose minimum 0, maximum 100 and its value, with an accessible name giving the exercise, the tempos and either the remaining amount or "target reached".
- **FR-017**: The screen MUST be fully keyboard operable with visible focus, meet WCAG 2.x AA, work from 320 to 1920 points wide, respect reduced motion, and have all texts in the Portuguese and English catalogs with correct plurals, as whole sentences rather than concatenated fragments.
- **FR-018**: The screen MUST follow the design system in `docs/system-design/` (picture `progress.png`, source `Progresso.dc.html`) and be documented there (route `/progress` and its states in `06-screens.md`: loading, sample data, no tempo entries, populated, deleted exercise row, reached target).
- **FR-019**: Values MUST be computed when the screen loads and MUST NOT be pushed live. Pending offline facts MUST appear only once the server has them.

### Key Entities

- **Completed session**: a finished practice session with its recorded date (the day practiced, in the user's zone) and whole minutes studied; belongs to one user. Several may share a date.
- **Tempo log entry**: a clean tempo recorded for an exercise at a date and time. It belongs to one user and one exercise, or keeps the name of an exercise since deleted. Deleted entries are ignored.
- **Exercise**: has a name and default target; may be deleted while its entries remain visible by former name.
- **Plan block**: places an exercise on a day and position of a plan, with its own target. The last block of the exercise in the active plan's week order determines the target shown.
- **Week summary**: derived view of totals and per-day minutes for the current week.
- **Exercise progress**: derived view of first, last, entries, target, remaining and bar fraction per exercise. Target, remaining and bar are absent for deleted exercises.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user can read this week's minutes, sessions and tempos within 5 seconds of opening the screen, in one view without scrolling on a 1440-point-wide display.
- **SC-002**: 100% of the scenarios in User Stories 1 to 3 pass as automated acceptance checks, including the 80→104 of 120 example (bar value 60, "16 bpm to go").
- **SC-003**: Every per-day value and every exercise status is available as text to assistive technology (0 values conveyed only visually).
- **SC-004**: The screen shows no horizontal overflow at 320 points and all interactive targets are at least 44 points.
- **SC-005**: A user with no data can reach practice from the Progress screen in one action ("Practice today").
- **SC-006**: Week and day totals are identical for the same data regardless of the server's own time zone, verified for at least two device time zones (e.g. America/Sao_Paulo and Asia/Tokyo) with a tempo entry near midnight.

## Assumptions

- Study streaks (Q-16) and previous weeks (004-progress/002) are out of scope.
- Q-17 (blocks of other days practiced today) follows EC-7.7. Each completed session counts on its recorded date, and minutes of several sessions on that date add up.
- Session minutes are the whole number recorded on each completed session; no rounding applies.
- The user's time zone is the device's, with America/Sao_Paulo as the fallback, the same rule the Practice screen uses. No time zone is stored on the user.
- Progress is computed from data the server already holds (completed sessions, tempo log, plans, exercises). Prerequisites 001-mvp/006-daily-session, 001-mvp/008-metronome-and-clean-tempo and 002-ready-made-plans/001-multiple-plans are delivered.
- Tempo log entries and sessions are never part of publications (constitution Principle IV); this screen is private to the owner.
