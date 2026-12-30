# Feature Specification: Practice week streak

**Feature Branch**: `feature/062-week-streak`

**Created**: 2026-12-28

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/011-practice-habit/001-week-streak.md (id 001, week-streak)."

## Clarifications

### Session 2026-12-28

Sources: the breakdown brief `011-practice-habit/001-week-streak.md`, `docs/feature-map-and-pro-split.md` (the daily loop stays free; Progress this week is free), specs 027 (progress screen) and 028 (previous weeks) for the week, time-zone and "completed session" rules, spec 057 (account tiers: Free keeps 4 weeks of history), the constitution 1.9.0 (principles I practice never stalls, IV privacy, V accessible and bilingual, VI agnostic specs, IX free practice). The session is non-interactive, so no question was put to a person; every item below is **derived** from a source or an **assumed default**.

- Q: Weeks or days (brief Q-16)? → A (derived from the brief, which proposes weeks because plans have rest days): **weeks.** The open question is closed in favor of weeks; consecutive days are not offered, alone or beside weeks.
- Q: When does a week "count"? → A (derived from the brief): a week, Monday to Sunday in the user's time zone, counts when it has at least one completed session. Minutes, number of blocks and tempo entries do not matter. "Completed session" and "the week a session belongs to" are exactly what the Progress screen already uses (spec 027): the session's recorded practice date, in the zone the Progress screen uses (the device's zone, falling back to the product's default zone).
- Q: What are the current streak and the longest streak? → A (derived from the brief, with the exact rule made explicit): the **current streak** is the number of counted weeks in an unbroken run that ends at the current week when the current week counts, or ends at the previous week when the current week does not count yet. The current week is still running, so it never breaks a streak; it only extends it. If the current week does not count and the previous week does not count either, the current streak is 0. The **longest streak** is the longest unbroken run of counted weeks in the user's whole history, including the current run, and never decreases.
- Q: When does the current streak "go to zero"? → A (derived from the brief, "when a full week passes with no session"): at the start of the week after the empty one. A week W with no session ends on Sunday; on the Monday that starts week W+1, W is behind the user and W+1 has no session yet, so the current streak shows 0. During W itself the streak from the weeks before W still shows. The longest streak keeps its value.
- Q: Which days of the current week are shown, and how? → A (derived from the brief): seven days, Monday to Sunday, each marked "practiced" when it has at least one completed session. Today is identified. A day that is not marked is neutral, whether past or future: no day is ever shown as missed, failed or empty-handed, because rest days are part of a plan.
- Q: Where does it appear? → A (derived from the brief): on the Progress screen and in the summary shown at the end of a session. Nowhere else (not in the plan, the practice screen while a session is running, the gallery, a public page, a notification or an email).
- Q: Does it follow the week selected on the Progress screen? → A (assumed default): no. The streak block always describes now (this week and the streak that ends now), whichever week the user is browsing with the previous and next week controls, and says so with a heading that does not change. The per-week numbers below it keep following the selected week.
- Q: What does the end-of-session summary show, and does it count the session just finished? → A (derived from the brief, scenario "practices today … shows a five-week streak"): the summary shows the current streak, the longest streak and the days of this week, with the session just finished already counted. If this session is the first of the week, the current streak has grown by one at that moment.
- Q: What if the summary appears while offline, or before the finished session reaches the server? → A (derived from principle I and the brief's offline scenario): the session is finished and queued as usual; the summary still appears and counts it. The streak shown is built from the last streak the device received plus the session just finished; it is not marked as an error. When the device has never received a streak (first use on this device, no connection), the summary says only that the session is saved and that the streak appears when the connection returns. Once the session is sent, the Progress screen shows the same figures the summary showed.
- Q: Which week does a session finished offline and sent later count for? → A (derived from the brief and the date window the product already applies to practice facts): the week of the day it was practiced, not the day it arrives. A session finished on Sunday and sent on Monday counts for the week ending that Sunday. The existing rule that decides which practice dates the server accepts is unchanged by this feature.
- Q: Does the user's tier or history limit change the streak? → A (derived from the brief, "free for everyone", and principle IX): no. The streak is the same on Free and Pro. Free's 4-week limit on browsing past weeks never shortens a streak or hides the longest streak: both are computed from every completed session the account has, whatever the weeks it can browse.
- Q: Do existing users have to do anything? → A (derived from the brief, "existing users start with the streak they have earned"): no. The streak is computed from the sessions already recorded, so the first time an existing user sees it, it reflects their past weeks. Nothing is backfilled, migrated or asked.
- Q: What does a user with no completed session ever see? → A (derived from the brief): no zero, no empty counters, no days grid. One sentence invites them to finish their first session. Once they finish one, the block appears normally.
- Q: What does a user with history but a current streak of 0 see? → A (assumed default, from the brief's "stated plainly, never as a loss or a reproach"): a plain statement of the previous streak and an invitation, for example "Your last streak was 5 weeks. A session this week starts a new one." The longest streak stays visible. No zero is shown as a failure: the current streak line is replaced by the statement rather than "0 weeks".
- Q: What does a user who has not yet practiced this week, with a running streak, see? → A (derived from the brief): the streak that ends last week still shows, with a note that one session this week keeps it. The note is information, not a warning: it names no deadline, no countdown and no loss.
- Q: What is the tone, exactly? → A (derived from the brief): encouraging and plain. The words "lost", "broken", "failed", "reset", "behind" and "risk", and their Portuguese equivalents, are not used; no danger color; no exclamation about a missed week; no comparison with other people or with a goal. A streak that ended is stated as a fact ("Your last streak was 5 weeks") and always followed by what starts a new one.
- Q: What about points, badges, rankings, comparison with other users and streak repair? → A (derived from the brief's scope boundary): none. Nothing is awarded, nothing is shared, no ranking or other user's streak is visible, and a streak cannot be repaired, frozen or bought back.
- Q: Is anything new stored, measured or exposed? → A (derived from principle IV): no new data is kept; the streak is derived from completed sessions the account already has, shown only to its owner, not part of publications, plan copies or public pages, and not sent as a usage measurement event.
- Q: Language, accessibility and formats? → A (derived from principle V and spec 028): every text exists in Portuguese and English with correct plurals ("1 week", "5 weeks"); the days of the week use the names from the catalogs; the practiced state of a day is conveyed by text or shape and is announced to assistive technology, never by color alone; the block works from 320 to 1920 points wide.

### Clarify review 2026-12-28

Second pass by the clarify reviewer (non-interactive). No item met the materiality test for escalation; each one below is **derived** from a source or an **assumed default**, and the requirements were realigned to match.

- Q: Is Q-16 (weeks or days) still open for a human? → A (derived from the brief): no. The brief's prompt states the rule as weeks in every sentence and every scenario; its open question only asks to confirm what the prompt already specifies. Weeks stand; FR-001 is the rule.
- Q: When are two counted weeks "consecutive" (year boundaries, 53-week years, daylight saving)? → A (assumed default, the calendar convention): two weeks are consecutive when their Mondays are exactly 7 calendar days apart. Week numbers and years play no part, so a run through the turn of a year, or through a year with 53 weeks, is unbroken. Covered by FR-024.
- Q: Which "last streak" does the ended-streak statement name? → A (assumed default): the length of the most recent run of counted weeks, the one that ended latest, even when an older run was longer. The longest streak is shown beside it, so both facts stay visible. Example: runs of 7 weeks then 3 weeks, last session three weeks ago → "Your last streak was 3 weeks", longest streak 7 weeks. Covered by FR-007.
- Q: Are the longest streak and the current streak both shown when they are equal? → A (assumed default, simplest): yes, both are always shown with their labels whenever the account has at least one completed session; no special "new record" message, badge or celebration is added (consistent with FR-017).
- Q: Which sessions count: one plan or all? one device or all? → A (derived from FR-014/FR-015 and spec 027): every completed session of the account, across all its plans (active, inactive or deleted) and all its devices, each placed by the practice date it was recorded with.
- Q: What does the device show offline when its last received streak is old? → A (assumed default, conventional "use what you know, never guess"): the device keeps the last streak it received together with the week it was computed for and the days of that week that were marked. With the session just finished:
  - if that week is the current week, the summary shows the stored figures with today marked and, when the current week did not count yet, the current streak grown by one (longest streak raised to match if needed);
  - if that week is the previous week, the stored run becomes the run ending last week (it counts only if the previous week was marked); the current streak is that run plus one, or 1 when last week did not count, and the days of this week show only today's session and any other sessions this device finished this week;
  - if that week is older than the previous week, or nothing was ever received, the summary shows no number and says the session is saved and the streak appears when the connection returns.
  Sessions finished on another device and not yet known to this one are not guessed; the figures are corrected on the next server answer. Covered by FR-012.
- Q: When must the summary and Progress agree (FR-023)? → A (assumed default): whenever the device is online and every finished session of the account has reached the server, the summary and the Progress screen show identical current streak, longest streak and days of the week for the same account at the same moment. An offline summary built under FR-012 may differ until its queued session is sent; after that, Progress shows the server figures and the next summary uses them.
- Q: What does the streak block show to a user who sees the Progress screen's sample week (no completed session and no tempo entry ever) or who has tempo entries but no completed session? → A (derived from spec 027's sample rule and FR-008): the streak never uses sample data. In both cases the streak block shows only the invitation sentence of FR-008, whatever the rest of the Progress screen shows. Tempo entries never count toward a streak.
- Q: What about a completed session dated after today in the user's zone (device clock ahead, accepted by the existing date window)? → A (assumed default): it counts for the week of its recorded date. If that week is later than the current week, it does not count yet: it is ignored by the current streak, the longest streak and the days grid until its week becomes the current week. Covered by FR-025.
- Q: Does the data export or account deletion change? → A (derived from FR-020 and specs 035/036): no. The streak is derived and not stored, so it is not a new export field and nothing extra is deleted.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - See the streak when a session ends (Priority: P1)

A guitarist finishes a session. The summary shows how many weeks in a row they have practiced, their longest streak and which days of this week they have practiced, with the session they just finished already counted. It reads as encouragement to come back, nothing more.

**Why this priority**: the end of a session is when the guitarist is most likely to feel the value of the habit, and the summary is the only place the streak reaches someone who never opens Progress. It is the smallest slice that delivers the feature.

**Independent Test**: With completed sessions in each of the last four weeks and none yet this week, finish a session today and check that the summary shows a five-week current streak, the longest streak, and today marked among the days of this week.

**Acceptance Scenarios**:

1. **Given** the user completed sessions in each of the last four weeks and has none yet this week, **When** they finish a session today, **Then** the summary shows a current streak of 5 weeks.
2. **Given** the user already completed a session earlier this week, **When** they finish another, **Then** the current streak is unchanged and today is marked among the days of this week.
3. **Given** the user's longest streak is 9 weeks and the current one is 5, **When** the summary appears, **Then** both are shown, each labeled, and the longest is not replaced by the current.
4. **Given** the user finishes a session while offline, **When** the summary appears, **Then** it shows the streak counting that session, with no error message, and the session is queued as before.
5. **Given** the user is on a device that has never received a streak and is offline, **When** the summary appears, **Then** it says the session is saved and that the streak appears when the connection returns, and shows no number.
6. **Given** this is the first session the user has ever completed, **When** the summary appears, **Then** it shows a streak of 1 week and today marked.

---

### User Story 2 - Read the streak on the Progress screen, in any state (Priority: P1)

A guitarist opens Progress. A streak block shows the current streak, the longest streak and the seven days of the current week. The block says the right thing in each situation: a running streak, a week not yet started, a streak that ended, and no session ever.

**Why this priority**: this is where people go to look at their habit on purpose, and it must handle the states that make a streak either motivating or discouraging. It shares P1 with the summary because the rule for the number is the same and the Progress screen is where an existing user first meets their earned streak.

**Independent Test**: Seed four accounts (a running streak with a session this week, a running streak with none yet this week on a Wednesday, a streak that ended two weeks ago, no sessions ever) and open Progress for each; check the block against the scenarios below.

**Acceptance Scenarios**:

1. **Given** it is Wednesday, the user completed sessions in each of the last 4 weeks and has none this week, **When** they open Progress, **Then** the current streak shows 4 weeks with a note that one session this week keeps it.
2. **Given** the same user completes a session on Wednesday, **When** they open Progress again, **Then** the current streak shows 5 weeks and the note is gone.
3. **Given** the user's last session was in the week before last and none since, **When** they open Progress, **Then** the current streak is not shown as a number; the block states their last streak plainly and says a session this week starts a new one, and the longest streak is still shown.
4. **Given** the user has never completed a session, **When** they open Progress, **Then** no number, no zero and no days grid appears in the streak block; a sentence invites them to finish their first session.
5. **Given** the user completed sessions on Monday and Thursday of the current week, **When** they open Progress on Friday, **Then** Monday and Thursday are marked practiced, Friday is identified as today, and the other days are neutral, not marked as missed.
6. **Given** the user browses to a previous week with the week controls, **When** the week changes, **Then** the streak block does not change and the per-week numbers below it do.
7. **Given** a Free account with 40 weeks of history and a 12-week streak older than the 4 weeks it can browse, **When** it opens Progress, **Then** the longest streak shows 12 weeks and the current streak is computed from the whole history.
8. **Given** an existing account with sessions recorded before this feature shipped, **When** it opens Progress for the first time after the release, **Then** the streak already reflects its past weeks, with no action from the user.

---

### User Story 3 - Weeks, not days, and time zones, handled correctly (Priority: P2)

A guitarist who practices only on weekends, or whose plan has rest days, keeps a streak by practicing at least once a week. A session finished offline late on Sunday and sent on Monday counts for the week it was practiced in. A streak ends only after a whole week passes with no session.

**Why this priority**: these rules make the number trustworthy. They are secondary to showing the number at all, but a wrong count destroys trust in the feature.

**Independent Test**: With seeded sessions, check the number after: a Saturday-only history, a session practiced Sunday and received Monday, a full empty week, and a change of week at midnight in the user's time zone.

**Acceptance Scenarios**:

1. **Given** the user has completed exactly one session every Saturday for 6 weeks, **When** they open Progress on a Sunday after the 6th, **Then** the current streak is 6 weeks.
2. **Given** the user's last session was practiced on Sunday offline and sent on Monday, **When** the server receives it, **Then** it counts for the week that ended on that Sunday, and a streak running through that week is not interrupted.
3. **Given** the user practiced in each of the last 6 weeks and then no session happened during a whole week, **When** the next Monday starts, **Then** the current streak shows no number and the statement of the last streak (6 weeks), while the longest streak stays at its value.
4. **Given** the user has no session on Monday or Tuesday of a new week, **When** they open Progress, **Then** the streak from previous weeks is unchanged and the note says one session this week keeps it.
5. **Given** a session completed at 23:30 on Sunday in the user's time zone, **When** the week boundary is computed, **Then** the session belongs to the week that ended that Sunday, whatever the server's time at that moment.
6. **Given** the user has two separate runs of weeks (7 weeks, then a gap, then 3 weeks ending now), **When** they open Progress, **Then** the current streak is 3 and the longest is 7.
7. **Given** a streak that ended, **When** any text in the block is read, **Then** it states the ended streak as a fact and never uses a word of loss, reproach or urgency.

---

### Edge Cases

- **A long streak ends:** the block states the last streak plainly and invites a new one; the longest streak stays; there is no repair, restore or "save" action.
- **Many weeks:** a streak of 100 or more weeks is shown fully and plurals are correct.
- **A week crossing a year boundary:** the run is continuous; the year change breaks nothing.
- **A week with a daylight-saving change in the user's time zone:** the week still runs Monday to Sunday by calendar date; no day is lost or duplicated.
- **The user changes device time zone:** sessions keep the practice date they were recorded with; only the boundary of the running week uses the zone in force now.
- **Two sessions on one day, or many in a week:** the week counts once; the streak does not grow with the number of sessions.
- **A session with very few minutes:** it counts like any completed session; the streak does not look at minutes.
- **A session deleted by deleting an exercise or plan:** completed sessions stay, so the streak does not change when an exercise or a plan is removed.
- **A session that was started but not completed:** it never counts, as for the Progress screen's completed sessions.
- **Sunday night versus Monday morning on the summary:** a session finished at 23:59 on Sunday counts for that week; one finished at 00:01 on Monday counts for the new week.
- **A session received long after it was practiced, outside the dates the product accepts:** it follows the existing rule for such facts and is not counted by this feature in any other way.
- **A streak block that cannot load:** a short message says what happened and what to do; the rest of the Progress screen and the session summary keep working, and a practice session is never interrupted or delayed by the streak.
- **An older run was longer than the last one:** runs of 7 weeks then 3 weeks, last session three weeks ago: the block says the last streak was 3 weeks and shows the longest streak as 7 weeks (FR-007).
- **Offline with an old cached streak:** the device last received a streak three weeks ago and finishes a session offline: the summary shows no number and says the streak appears when the connection returns (FR-012).
- **Tempo entries but no completed session:** the streak block shows only the first-session invitation (FR-026).
- **A session dated tomorrow by a device clock that runs ahead, landing in next week:** it does not count until that week becomes current (FR-025).
- **The account has sessions but the first one was last week:** the current streak is 1 or 2 weeks according to the rule; "1 week" and "2 weeks" read correctly.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The product MUST define a practice week as Monday to Sunday in the same time zone, and with the same week boundaries, that the Progress screen uses, and a week MUST count when it has at least one completed session whose practice date falls in it.
- **FR-002**: The product MUST compute the current streak as the length of the unbroken run of counted weeks that ends at the current week when the current week counts, or at the previous week when the current week does not count; and as zero when neither the current nor the previous week counts.
- **FR-003**: The current week MUST NOT break a streak while it is running: a streak that ends at the previous week stays visible, unchanged, until the week ends.
- **FR-004**: The product MUST compute the longest streak as the longest unbroken run of counted weeks in the account's whole history, including the current run; it MUST NOT decrease while the account exists.
- **FR-005**: When the current week does not yet count and the current streak is above zero, the product MUST show that streak with a note that one session this week keeps it. The note MUST name no deadline or countdown.
- **FR-006**: When a full week passes with no completed session, the current streak MUST stop being shown as a number from the start of the following week, and the longest streak MUST keep its value.
- **FR-007**: When the current streak is zero and the account has completed at least one session, the product MUST state the length of the most recent run of counted weeks (the one that ended latest, even if an older run was longer) as a plain fact, say what starts a new one, keep showing the longest streak, and MUST NOT display "0 weeks" as the current streak.
- **FR-008**: When the account has never completed a session, the product MUST NOT display any streak number, zero or days grid; it MUST show one sentence that invites the user to finish their first session.
- **FR-009**: The product MUST show, for the current week, the seven days Monday to Sunday, marking each day that has at least one completed session and identifying today. Days with no session, past or future, MUST be neutral and MUST NOT be shown as missed.
- **FR-010**: The Progress screen MUST show the streak block (current streak, longest streak, days of this week) and the block MUST describe now, not the week selected with the previous and next week controls.
- **FR-011**: The summary at the end of a session MUST show the current streak, the longest streak and the days of the current week, with the session just finished already counted.
- **FR-012**: A session finished while offline MUST count in the summary using the last streak the device received plus that session. The device MUST keep, with that streak, the week it was computed for and that week's marked days. When that week is the current week, the summary MUST show the stored figures with today marked and, if the current week did not count yet, the current streak grown by one (the longest streak raised to match when needed). When that week is the previous week, the current streak MUST be the stored run plus one if the previous week counted, or 1 if it did not. When that week is older than the previous week, or the device has never received a streak, the summary MUST say the session is saved and the streak appears on reconnection, and MUST NOT show a number or an error. The device MUST NOT guess sessions it does not know about (for example from another device).
- **FR-013**: A session finished on one day and sent later MUST count for the week of the day it was practiced, not the day it was received, within the practice dates the product already accepts; this feature MUST NOT change which dates are accepted.
- **FR-014**: The streak MUST be computed from the completed sessions already recorded, so that an existing account shows the streak it has earned the first time it sees the block, with no action, migration prompt or backfill by the user.
- **FR-015**: The streak and the longest streak MUST be the same on Free and Pro and MUST be computed from the account's whole history, regardless of the number of past weeks the account may browse.
- **FR-016**: Every text of the streak block and of the summary MUST be encouraging and plain: it MUST NOT frame an ended streak as a loss, failure, reset or reproach, MUST NOT use urgency, a danger color or a comparison, and MUST state an ended streak as a fact followed by what starts a new one.
- **FR-017**: The product MUST NOT offer points, badges, rankings, comparison with other users, sharing of the streak, or any way to repair, freeze or buy back a streak.
- **FR-018**: Every streak text MUST exist in Portuguese and English with correct plurals and interpolation; no streak text may be hard-coded.
- **FR-019**: The streak block and the summary MUST meet the accessibility rules of the product: each day's practiced state and today MUST be available as text to assistive technology and not by color alone; the streak figures MUST be readable by a screen reader in order; targets and contrast meet the product's rules; the block works from 320 to 1920 points wide and respects reduced motion.
- **FR-020**: The streak MUST be visible only to its owner, MUST NOT be part of any publication, plan copy, public page, data sent to other users or usage measurement event, and this feature MUST NOT store new facts about the user beyond the completed sessions that already exist.
- **FR-021**: The streak MUST NOT delay, block or interrupt a practice session: a failure to compute or load it MUST leave the session, the summary and the rest of the Progress screen working, with a short message that says what happened and what to do.
- **FR-022**: The streak MUST NOT change when an exercise, block or plan is deleted, and MUST NOT depend on the minutes, blocks or tempo entries of a session beyond the session being completed.
- **FR-023**: When the device is online and every finished session of the account has reached the server, the current streak, longest streak and days of the week shown on the Progress screen and in the summary for the same account at the same moment MUST be equal. An offline summary built under FR-012 MAY differ only until its queued session is sent.
- **FR-024**: Two counted weeks MUST be consecutive exactly when their Mondays are 7 calendar days apart; year changes, 53-week years and daylight-saving changes MUST NOT break a run.
- **FR-025**: The streak MUST count every completed session of the account, across all its plans and devices, by the practice date recorded with it. A completed session whose week is later than the current week MUST NOT count toward the current streak, the longest streak or the days grid until its week becomes the current week.
- **FR-026**: The streak MUST NOT use sample data or tempo entries: an account with no completed session MUST see only the invitation of FR-008 in the streak block, even when the Progress screen shows its sample week or real tempo entries.

### Key Entities

- **Practice week**: one Monday-to-Sunday week in the user's time zone, identified by its Monday. It counts when it has at least one completed session. It is derived, not stored.
- **Completed session**: an existing fact (a session the user finished, with the date it was practiced). It is the only input of the streak.
- **Current streak**: the length, in weeks, of the unbroken run of counted weeks that ends now (see FR-002). Derived, not stored.
- **Longest streak**: the length, in weeks, of the longest unbroken run of counted weeks in the account's history. Derived, not stored.
- **Week days**: the seven days of the current week, each with a practiced mark and a "today" identification. Derived, not stored.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Given an account with sessions in each of the last four weeks and a session today, the summary and the Progress screen both show a five-week streak in 100% of runs of that scenario.
- **SC-002**: On a Wednesday with no session yet this week, a user with a running streak sees that streak and the note that one session this week keeps it, with no zero and no wording of loss, in 100% of runs.
- **SC-003**: Over a set of at least 12 seeded histories covering weekends-only practice, gaps, year boundaries, offline Sunday-to-Monday arrival and runs of 100 or more weeks, the displayed current and longest streaks equal the hand-computed values for every history.
- **SC-004**: An existing account with years of sessions sees its earned streak on first view after release without any action, and the streak block loads together with the Progress screen within 2 seconds for an account with five years of daily sessions.
- **SC-005**: A user with no completed session sees a sentence inviting a first session and no number, zero or days grid in 100% of runs.
- **SC-006**: A reader comparing the texts of the block and the summary in both languages finds no word of loss, failure, reproach or urgency; a check of the catalog against the list in the clarifications finds none of those words.
- **SC-007**: Every streak figure and every day state can be read by keyboard focus order and by a screen reader, and the block has no horizontal overflow from 320 to 1920 points wide, in both themes.
- **SC-008**: A Free account with a streak longer than the 4 weeks it can browse sees the same current and longest streaks as a Pro account with the same sessions.

## Assumptions

- Users are signed in; the streak belongs to an account. Visitors never see a streak.
- "Completed session", the practice date of a session and the time zone used to place it in a week are exactly what the Progress screen already uses (specs 027 and 028); this feature adds no new notion of session, date or zone.
- The streak counts weeks that have at least one completed session; it does not use a weekly target or the plan's planned days, because a plan can be edited at any time and a streak must not change when it is.
- The streak block always describes now. Browsing a previous week changes only the per-week numbers.
- The summary at the end of a session already exists and gains the streak; it is not redesigned.
- Offline behavior follows principle I: the session is queued and sent later, and the summary uses what the device knows without showing an error.
- Free and Pro are treated alike. The tier module of spec 057 gains nothing, and no limit on the streak is introduced.
- Visual layout, components and screen registry entries are decided in the plan, from the design system, and are not specified here.
- No new usage measurement event is added; the existing measurement of completed sessions is untouched.
