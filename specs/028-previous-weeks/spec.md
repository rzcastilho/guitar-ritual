# Feature Specification: Previous Weeks on the Progress Screen

**Feature Branch**: `feature/028-previous-weeks`

**Created**: 2026-12-11

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/004-progress/002-previous-weeks.md (id 002, previous-weeks)."

## Clarifications

### Session 2026-12-11

Sources cited: constitution (C-§), breakdown prompt (BD), product specification `specs/autonomous/guitar-ritual/` (FR-14.x, NFR-2.2, A-13, A-17), design system `docs/system-design/` incl. `screens/source/Progresso.dc.html` and `06-screens.md` (DS), the 027-progress-screen spec and its code (CODE).

- Q: Which time zone and week rules apply to past weeks? → A: **Derived** (A-17, 027 clarifications, CODE `Progress.resolve_week/3`). The same as the current week: device time zone, falling back to America/Sao_Paulo; Monday 00:00 to Sunday 23:59:59.999; sessions on their recorded date; tempo entries on the day of their logged time in that zone; deleted entries never count. "Today" and the current week come from the device's date in that zone. Until the zone is known, no week is shown (the existing loading placeholder), so no week is ever computed in another zone.
- Q: What is the "sign-up week" and the earliest reachable week? → A: **Derived** (BD "when they go back to a week before sign-up, navigation stops there"; CODE: the account's creation timestamp). The sign-up week is the Monday-to-Sunday week, in the device's zone, that contains the account's creation instant. The earliest reachable week is the earlier of the sign-up week and the week of the user's earliest completed session or earliest non-deleted tempo entry. If the earliest reachable week is the current week, both controls are unavailable.
- Q: How is the selected week carried in the address? → A: **Default** (convention for bookmarkable state in a list screen; FR-013). The address is `/progress` for the current week and `/progress?week=YYYY-MM-DD` for any other, where the value is that week's Monday. A valid date that is not a Monday selects the week that contains it, and the address is rewritten to its Monday. A future date selects the current week, a date before the earliest week selects the earliest week, and an unparseable value selects the current week; in all three cases the address is rewritten to the week shown, with no error message. Choosing "next week" into the current week drops the parameter. Each "previous"/"next" choice adds one browser history entry.
- Q: What exactly does the week label say? → A: **Default** (BD example "Nov 24 – 30"; C-§V catalogs). The label is the Monday-to-Sunday range with an en dash and spaces, using abbreviated month names from the catalogs, never from the operating system: same month: EN "Nov 24 – 30", PT "24 – 30 de nov."; across months: EN "Sep 29 – Oct 5", PT "29 de set. – 5 de out."; when either day falls in a year other than today's year in the device's zone, both ends carry their year: EN "Dec 29, 2025 – Jan 4, 2026", PT "29 de dez. de 2025 – 4 de jan. de 2026"; a same-month week in another year: EN "Nov 24 – 30, 2025", PT "24 – 30 de nov. de 2025". The label is shown on every real-data week, including the current one. Its accessible text spells the full range in the user's language (for example "Week of November 24 to 30"), and its region is a polite live region so a change is announced.
- Q: Where do the controls sit and how do they look? → A: **Default** (DS has no week navigation; A-13 notes the design shows only the current week; C-§VIII). A week bar sits directly above the three stat tiles: a "previous week" icon button (chevron left), the label, and a "next week" icon button (chevron right), in that DOM and tab order. The buttons are secondary icon buttons of at least 44 points, with accessible names "Previous week" / "Next week" from the catalogs. An unavailable control stays in place, does nothing when activated, and is announced as unavailable (disabled) to assistive technology; its dimmed style is not the only cue. No "back to this week" shortcut is added. The bar and its states (current week, past week, empty week, earliest week, loading, error) are recorded in `06-screens.md` as a documented deviation from the Progress picture.
- Q: What do the texts that say "this week" read on a past week? → A: **Default** (CODE strings "Minutes this week", "this week", "Sessions completed this week, Monday to Sunday"). On the current week they are unchanged. On a past week, the minutes tile label reads "Minutes" ("Minutos"), the sessions and tempos notes read "in the week shown" ("na semana exibida"), and the chart subtitle reads "Sessions completed in the week shown, Monday to Sunday". The page intro is unchanged on every week.
- Q: When is a week "empty", and what does the neutral message say? → A: **Default** (BD "when a past week has no sessions, the numbers show zero with a neutral message, without pointing to practice"). A week is empty when it has no completed session and no non-deleted tempo entry. The message reads "Nothing was recorded this week." / "Nada foi registrado nesta semana." on the current week and "Nothing was recorded that week." / "Nada foi registrado naquela semana." on a past week — plain text below the week bar, no icon, no warning or accent color, no link. It is shown for empty past weeks and for an empty current week when the user has history. A week with tempo entries but no session shows zero minutes and sessions, its tempo count, and no message.
- Q: Does the "Today is <weekday>" caption have a replacement on past weeks? → A: **Default.** On past weeks the caption is replaced by "Hover or focus a day to see its minutes." with no weekday, and no day label is bold. Per-day hover/focus values, the max-day value above its bar, and the text alternative behave as on the current week.
- Q: What does the screen show while a new week loads, and if loading fails? → A: **Default** (C-§I "say what happened and what to do"; CODE load-failed state). The label, totals, chart and empty message change together, in one update, only when the new week's data is ready. Presses are applied in order, each one step from the week last requested, and the screen always ends showing the last requested week with its own numbers; one week's numbers never appear under another week's label. If the week cannot be loaded, the existing load-failed message is shown with its retry link pointing to the same week's address, the totals and chart are not shown (never zeros), and the week bar keeps the requested week's label with working controls. The exercise section is not affected by a failed week load when it has already been loaded.
- Q: Does the sample week or week navigation apply when the user has no data ever? → A: **Derived** (027 clarification "sample week"; spec US2-4). With no completed session and no tempo entry ever, the sample week is shown and the week bar is not rendered; a `?week=` parameter is ignored in that state.
- Q: What does "keeps at least five years of tempo history" require? → A: **Derived** (NFR-2.2). The product has no job, rule or query limit that deletes, archives, expires or hides completed sessions or tempo entries younger than five years; this feature adds none and must not add a lower bound on browsing other than the earliest week. Older data is not removed by this feature either.
- Q: How is the 2-second budget verified? → A: **Default** (NFR-2; C-§VI scale). An automated server test seeds one user with five years of daily completed sessions and five tempo entries per day across at least 20 exercises, then loads the current week, a week ~2.5 years back and the earliest week; each load of week totals plus exercise rows must complete in under 2 seconds on the test database. Week totals must be computed for one week's range only, never by loading the user's full history into memory.
- Q: Does the "Practice today" header action stay on past weeks? → A: **Derived** (027 clarification: always present in the header). Yes, unchanged on every week; it is not part of the empty-week message.
- Q: Long-term charts, cross-exercise comparisons, date pickers, streaks? → A: **Derived** (BD scope boundary). Out of scope. Navigation is one week per step only.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Browse earlier weeks (Priority: P1)

A guitarist who has studied for months wants to know whether their consistency holds. On the Progress screen they move to the previous week, and again, and see that week's numbers: minutes in completed sessions, completed sessions, tempos logged, and minutes per day from Monday to Sunday. They can move forward again, never past the current week. The screen states clearly which week it shows (for example "Nov 24 – 30"), with dates formatted for the user's language.

**Why this priority**: it is the whole point of the feature. Without it, the user can only see the current week.

**Independent Test**: with sessions and tempo entries in three different weeks, open Progress, go back one week at a time, and check the label and the numbers of each week against the data. Then go forward to the current week.

**Acceptance Scenarios**:

1. **Given** the user is on the current week, **When** they choose "previous week", **Then** the screen shows the week before, with its label, its three totals and its seven per-day values, computed with the same rules as the current week.
2. **Given** the user is viewing a past week, **When** they look at the per-day chart, **Then** no day is highlighted as today and the "Today is <weekday>" caption is not shown.
3. **Given** the user is viewing a past week, **When** they choose "next week" until they reach the current week, **Then** today is highlighted again and the "next week" control is unavailable.
4. **Given** the user is on the current week, **When** they look at the week navigation, **Then** the "next week" control is unavailable (disabled and announced as such), never hidden in a way that moves the other controls.
5. **Given** a week from Nov 24 to Nov 30, **When** the label is shown in Portuguese and in English, **Then** it reads as a date range formatted for that language. A week that crosses a month shows both months. A week outside the current calendar year shows its year.
6. **Given** a past week with sessions on Monday and Thursday, **When** the user views it, **Then** each day's minutes appear, the other days show zero, and each day is reachable by keyboard and shows "<day>: <n> min" on hover and focus, as on the current week.
7. **Given** a tempo entry logged on Sunday 23:30 in the device's zone, **When** the user views that week and the following one, **Then** the entry counts only in the week it was logged in, as decided by the device's zone.

---

### User Story 2 - Honest empty and boundary weeks (Priority: P2)

Some weeks have no study, and weeks before the user joined have no data at all. The screen must say so plainly: zeros for an empty week with a neutral message that does not push the user toward practice, and navigation that stops at the week the account was created.

**Why this priority**: browsing is only trustworthy if the edges behave. It is secondary to browsing itself.

**Independent Test**: go back to a week without sessions and check the zeros and message. Keep going back until navigation stops at the sign-up week.

**Acceptance Scenarios**:

1. **Given** a past week with no completed session and no tempo entry, **When** the user views it, **Then** all three totals show zero, every day shows zero, and a neutral message states that nothing was recorded that week. The message does not tell the user to practice and does not mention a missing habit.
2. **Given** the user's account was created in some week, **When** they go back to that week, **Then** the "previous week" control is unavailable and no earlier week can be reached.
3. **Given** the sign-up week itself, **When** it is shown, **Then** it displays real data for the days from sign-up on and zeros for earlier days, like any other week.
4. **Given** a user with no completed session and no tempo entry ever, **When** they open Progress, **Then** the sample week of the Progress screen is shown as before, and week navigation is not offered, because there is no real history to browse.
5. **Given** the user is on the current week and has no data yet this week but has history, **When** the screen is shown, **Then** it shows zeros, the neutral message, and the user can still go back to earlier weeks.

---

### User Story 3 - Per-exercise progress stays all-time (Priority: P2)

While browsing weeks, the user keeps seeing the per-exercise progress they already know: first and last tempo of all time, the target and the remaining distance. Changing the week changes only the week's totals and chart.

**Why this priority**: it protects existing behaviour from being accidentally narrowed to the selected week.

**Independent Test**: log tempo entries for an exercise in an old week and none in the current one. View the current week and a past week and check that the exercise rows are identical.

**Acceptance Scenarios**:

1. **Given** an exercise with its first entry eight weeks ago and its last entry two weeks ago, **When** the user views any week, **Then** its row shows the same first tempo, last tempo, entry count and remaining distance.
2. **Given** an exercise with entries only in weeks other than the one shown, **When** the user views that week, **Then** the exercise row still appears, and the week's "tempos logged" total does not count those entries.
3. **Given** the user changes week, **When** the exercise section is shown, **Then** its rows keep the same order and content as in the previous screen.

---

### User Story 4 - Years of history stay fast (Priority: P3)

A user with years of practice can browse to any week in their history without the screen slowing down. The product keeps at least five years of tempo history per user.

**Why this priority**: it is a quality guarantee that the other stories must meet, with no visible feature of its own.

**Independent Test**: with an account holding five years of daily sessions and several tempo entries per day, open Progress and change weeks, timing each result.

**Acceptance Scenarios**:

1. **Given** an account with five years of history, **When** the user opens Progress or changes week, **Then** the week's numbers and the exercise rows are shown within 2 seconds.
2. **Given** tempo entries older than five years are not required to be kept, **When** a user's entries from within the last five years are looked up, **Then** none of them has been removed, expired or hidden by the product.

---

### Edge Cases

- The week is the one containing "today" in the device's time zone (falling back to America/Sao_Paulo). It is the newest week that can be shown. If midnight on Monday passes while the screen is open, the screen keeps showing what it loaded until the next load or navigation, as on the current screen.
- A user who changes the device's time zone sees weeks computed in the new zone from the next load. Entries and sessions are not moved.
- The sign-up week is found in the device's time zone too. If the zone changes and that moves the sign-up date into the previous week, navigation may stop one week earlier or later. This is acceptable.
- A completed session or entry dated before the account's creation week (for example, data imported or dated incorrectly) is still reachable: navigation stops at the earliest week that holds any data or the sign-up week, whichever is earlier.
- Deleted tempo entries never count in any week. Weeks that become empty by deletion show zeros and the neutral message.
- Navigating very quickly back and forth must always leave the screen showing the week named in its label, never the numbers of another week.
- When a week's numbers cannot be loaded, the screen says what happened and what to do, shows the requested week's label with the controls usable and a retry link to that week, and does not show totals, chart or zeros as if they were real.
- Keyboard users reach the previous and next controls in a logical order, and the label is announced when it changes.
- The screen works from 320 to 1920 points wide, in Portuguese and English, respecting reduced motion.
- Another user's data never appears in any week.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The Progress screen MUST let the user move to the previous week and to the next week, one at a time, with visible controls that have text labels available to assistive technology.
- **FR-002**: The screen MUST NOT allow navigating past the current week. On the current week the "next week" control MUST be unavailable and announced as such.
- **FR-003**: The screen MUST NOT allow navigating before the earliest week that can hold the user's data: the week (in the device's zone) containing the account's creation instant, or the week of the user's earliest completed session or non-deleted tempo entry, whichever is earlier. At that week the "previous week" control MUST be unavailable and announced as such.
- **FR-004**: For the selected week (Monday 00:00 to Sunday 23:59:59.999 in the device's time zone, falling back to America/Sao_Paulo), the screen MUST show minutes in completed sessions, number of completed sessions, number of non-deleted tempo entries logged, and minutes per day from Monday to Sunday. These MUST follow the same counting rules as the current week.
- **FR-005**: The screen MUST state which week it shows as a date range, in the user's language (Portuguese or English), for example "Nov 24 – 30". Ranges crossing a month MUST show both months, and when either day is outside today's year both ends MUST show their year, in the exact formats listed in Clarifications. Month names MUST come from the catalogs. The label MUST be real text, shown on every real-data week including the current one, in a week bar above the stat tiles between the "previous week" and "next week" controls, and its change MUST be announced to assistive technology (polite live region).
- **FR-006**: Only the current week MUST highlight today and show the "Today is <weekday>" caption. Past weeks MUST NOT highlight any day, and their caption MUST read "Hover or focus a day to see its minutes." with no weekday. On past weeks, texts that say "this week" MUST use the past-week wording listed in Clarifications (minutes tile "Minutes", notes "in the week shown", chart subtitle "Sessions completed in the week shown, Monday to Sunday").
- **FR-007**: Each day of a past week MUST be reachable by keyboard and MUST show "<day>: <n> min" on hover and focus. The chart MUST have a text alternative listing all seven days with their minutes.
- **FR-008**: A week without completed sessions and without tempo entries MUST show zero for every number and a neutral message saying nothing was recorded that week ("Nothing was recorded that week." on past weeks, "Nothing was recorded this week." on the current week when the user has history). The message MUST NOT direct the user to practice, MUST NOT contain a link, icon, warning or accent styling and MUST NOT judge the user. A week with tempo entries but no completed session is not empty and shows no message.
- **FR-009**: The per-exercise section MUST keep showing all-time progress (first and last entry ever, target, remaining) and MUST be identical whichever week is selected.
- **FR-010**: The sample week MUST remain the only content for users with no completed session and no tempo entry ever, and week navigation MUST NOT be offered in that state.
- **FR-011**: The product MUST keep at least five years of tempo history per user and MUST NOT remove, hide or stop counting entries or sessions within that period.
- **FR-012**: The screen MUST show the numbers of any week in the user's history within 2 seconds, including for accounts with five years of daily sessions and several tempo entries per day, verified by an automated test seeding five years of daily sessions and five tempo entries per day across at least 20 exercises. Week totals MUST be computed over the selected week's range only.
- **FR-013**: The selected week MUST be part of the screen's address, so the browser's back and forward buttons, reloading and sharing the address with oneself return to the same week. The current week's address is `/progress`; any other week's is `/progress?week=YYYY-MM-DD` with that week's Monday. A non-Monday date selects the week containing it; a future date selects the current week; a date before the earliest week selects the earliest week; an unparseable value selects the current week. In each of those cases the address is rewritten to the week shown, with no error. With no data ever, the parameter is ignored.
- **FR-014**: The screen MUST always show the numbers that belong to the week named in its label. Label, totals, chart and empty message MUST change together once the new week's data is ready. A failure to load a week MUST be reported in plain words, with a retry link to the same week's address, MUST keep the requested week's label and working controls, and MUST NOT show totals, chart or zeros as data.
- **FR-015**: A user MUST see only their own data in every week.
- **FR-016**: The week navigation MUST be fully keyboard operable with visible focus, meet WCAG 2.x AA, not depend on color alone to convey state, work from 320 to 1920 points wide, respect reduced motion, and have all texts, including the label, controls and neutral message, in the Portuguese and English catalogs as whole sentences.
- **FR-017**: The design MUST follow the design system in `docs/system-design/` and the Progress screen's documentation there MUST be updated with the week navigation and its states: current week, past week, empty week, earliest week, loading and error.

### Key Entities

- **Week**: seven days Monday to Sunday in the user's zone, identified by its Monday. Has a label shown to the user, and is "current", "past" or, never reachable, "future".
- **Weekly totals**: minutes in completed sessions, completed sessions and non-deleted tempo entries for one week, plus minutes per day.
- **Earliest week**: the lower bound of navigation for a user, derived from account creation and the earliest data.
- **Tempo history**: all of a user's non-deleted tempo entries over at least five years, used for both week totals and all-time exercise progress.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user can reach any week of the last five years of their history and see its numbers in no more than 2 seconds after choosing it.
- **SC-002**: For test accounts with known data in at least three different weeks, 100% of the displayed minutes, session counts, tempo counts and per-day values match the expected values for each week.
- **SC-003**: On the current week, the "next week" control is unavailable in 100% of cases, and at the earliest week the "previous week" control is unavailable in 100% of cases.
- **SC-004**: In 100% of past-week views, no day is marked as today.
- **SC-005**: In 100% of empty past weeks, the screen shows zeros and a neutral message with no text urging the user to practice.
- **SC-006**: The exercise section is identical across at least three different selected weeks in every automated check.
- **SC-007**: A user can move one week back and forth using only the keyboard, and the new week label is announced each time.
- **SC-008**: The week label is correct in both supported languages for weeks within one month, across months and across years.

## Assumptions

- The Progress screen, its totals, chart, sample week and exercise section from the earlier weekly Progress feature exist and are reused. This feature adds navigation and does not change their rules.
- Week, day and entry placement rules are those of the current week: device time zone with fallback to America/Sao_Paulo, sessions counted on their recorded date, entries on their logged day, deleted entries never counted.
- "Sign-up" means the account's creation date. The user's own earliest data can also bound navigation, so no real data is ever unreachable.
- Navigation is one week at a time. Jumping to a date, month or year, long-term charts, cross-exercise comparisons and study streaks are out of scope.
- The product's existing data already holds the history needed. This feature must not delete or archive it, and it sets the minimum retention at five years. Nothing else about retention changes.
- Past weeks are computed on load of each week and not pushed live. Facts still pending on the device appear once the server has them.
- Showing the "Practice today" header action on every week, as on the current screen, is not considered pointing to practice from the empty-week message.
- Week navigation applies to the totals and chart only. Its controls sit with the week label near the totals, per the design system.
