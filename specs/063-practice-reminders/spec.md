# Feature Specification: Practice reminders

**Feature Branch**: `feature/063-practice-reminders`

**Created**: 2026-12-28

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/011-practice-habit/002-practice-reminders.md (id 002, practice-reminders)."

## Clarifications

### Session 2026-12-28

Sources: the breakdown brief `011-practice-habit/002-practice-reminders.md`, product specification `specs/autonomous/guitar-ritual/05-integrations.md` (INT-9 email sending), `06-non-functional-requirements.md` (NFR-4.1), `09-assumptions-and-open-questions.md` (A-28), `11-pro-tier.md` (PR-1), constitution 1.9.0 (principles I practice never stalls, IV privacy, V accessible and bilingual, VI agnostic specs, IX free practice), and the delivered specs 005 (weekly plan and "today"), 006 (daily session and completed sessions), 034 (English interface), 036 (delete account), 053 and 054 (several active plans), 057 (account tiers) and 062 (week streak). The session is non-interactive, so no question was put to a person; every item below is **derived** from a source or an **assumed default**.

- Q: Which channel? → A (derived from the brief and A-28): email, to the address the account already has. The brief's open question about push is closed in favor of email; notifications pushed to the device stay out of scope. Which sending service and which domain records are used is a decision for the plan and a deployment matter, not part of this specification.
- Q: What does "a day with at least one block in an active plan" mean when several plans are active (spec 053 allows up to three)? → A (derived from 053's combined session): the day is the user's current weekday. Its blocks are all the blocks of that weekday in every active plan, counted together. The email names every active plan that has at least one block that day (in the plan order the product already uses), gives the total number of blocks and the total minutes of those blocks across all of them. A plan with no block that weekday is not named. Inactive plans never count.
- Q: When is "that day's session already complete"? → A (derived from specs 006 and 053): when every block planned for today, in every active plan, is marked completed in today's session. A reminder is not sent when that holds at the moment of sending. Practicing a different weekday's blocks, or a completed session recorded earlier today that no longer covers every block now planned for today (for example blocks added after it), does not count as completing today. The check uses the state at the moment of sending, not the state when the user chose the time.
- Q: Which time zone decides "today" and the chosen time? → A (derived from the brief's travel scenario, assumed default for the details): reminders are sent while the product is closed, so the zone must be known without a device. When the user first turns reminders on, the zone in use is saved with the settings, taken from the device (falling back to America/Sao_Paulo when the device reports none or an unknown one, the rule specs 005, 006 and 027 already use). The zone never changes silently. When the settings screen opens on a device whose zone differs from the saved one, it shows the saved zone as the one in use and offers a single action to use this device's zone; accepting it saves the new zone and applies from the next reminder. The user can also keep the saved zone. Only the account's saved zone decides when a reminder is sent and which weekday counts.
- Q: Which times can be chosen, and what is the default? → A (assumed default): a time of day in 15-minute steps, from 00:00 to 23:45. Reminders are off by default. When the user turns them on, 19:00 is preselected, and nothing is sent until the user saves.
- Q: What if the user turns reminders on, or moves the time, after the chosen time already passed today? → A (assumed default): no email is sent for today. Reminders are never sent immediately because a setting was saved. If the new time is still ahead today, today's reminder goes at the new time.
- Q: What does "around 19:00, within 10 minutes" mean exactly? → A (derived from the brief): the reminder is handed to the sending service no earlier than the chosen time and no later than 10 minutes after it, in normal operation. Mailbox delivery time after hand-over is outside the product's control.
- Q: What is the lateness rule? → A (derived from the brief): when sending cannot succeed at once it is retried. A reminder that would be handed over more than 2 hours after the chosen time is dropped, not sent late and not carried to the next day. The next day's reminder is unaffected. A dropped reminder produces no message to the user.
- Q: How many reminders per day? → A (assumed default): at most one per account per calendar day in the saved zone, even with retries, with a time change, or when the clock changes. A local time that does not exist on a day the clock moves forward is sent at the first existing moment after it; a local time that happens twice on a day the clock moves back is sent once, the first time.
- Q: Which language does the email use? → A (derived from the brief and spec 034): the account's language at the moment of sending (Portuguese or English), for subject, body, button and unsubscribe text, with correct plurals for the block count ("1 block", "3 blocks"). Durations use the product's one duration format (04-patterns § 5.3: "45 min", "1h 05"), and times follow the language's format conventions already in the product.
- Q: What does the email contain? → A (derived from the brief and INT-9): a short subject, the name of each plan with blocks today, the number of blocks and total minutes, one button that opens today's practice, and a plain link that turns reminders off. It carries no exercise instructions, block notes, tempo history or streak. User-written text such as plan names is shown as plain text only. The email is plain and short; it is not marketing and carries no promotion.
- Q: What does the button do for someone not signed in on that device? → A (derived from spec 002's destination rule): it opens today's practice. A visitor who is not signed in is taken to sign-in and, after signing in, to today's practice, using the product's existing return-destination behavior. The link carries no credential.
- Q: How does the turn-off link work? → A (derived from the brief and Principle IV): the link is personal to the account and cannot be guessed or built from the address or any visible value. Opening it, signed in or not, turns reminders off at once, with no further confirmation click and no sign-in, and shows a page that says reminders are off and how to turn them on again. Opening it again, from the same or an older email, shows the same page with the same result and changes nothing else. The link stays valid for as long as the account exists, including links from emails sent before the user turned reminders off and on again. Opening it never signs anyone in or reveals the address or the name. A link that matches no account (for example, after the account was deleted, or a damaged link) shows a neutral page that says the link is no longer valid and offers to sign in; it does not say whether an account existed. The page appears in the account's language when the account is known, otherwise by the browser preference rule of spec 034.
- Q: Does the email also offer the mail program's own unsubscribe control? → A (derived from Principle IV, "a way to stop them in every message"): yes, where mail programs provide one, it does the same as the link. The visible link remains in every message.
- Q: What is "repeatedly rejects messages"? → A (assumed default): the sending service reports that the address permanently rejects a reminder (the address does not exist, or the mailbox refuses it), on 3 reminders in a row, with no accepted message in between. Temporary failures (mailbox full, service busy, network trouble) are retried under the lateness rule and do not count. A single permanent rejection followed by an accepted message resets the count. After the third, reminders are switched off for the account and the setting is marked as stopped for that reason.
- Q: What does the setting say when reminders were stopped for rejected messages? → A (assumed default): the Reminders screen shows, in place of the active state, a plain notice that reminders were stopped because the address kept rejecting messages, and what to do (check that the address can receive mail, then turn reminders on again). Turning them on again resets the count. The user cannot edit the address in this feature, because it comes from the sign-in provider; the notice says so.
- Q: Does the user's tier matter? → A (derived from the brief, "free for everyone", PR-1 and Principle IX): no. Free and Pro get the same reminders. No limit, price or upgrade prompt appears on the screen or in the email, and a lapsed or changed tier never stops reminders.
- Q: What happens on account deletion? → A (derived from the brief and spec 036): all reminder settings of the account are erased with it. A reminder that is queued or being retried for the account is not sent: the check at the moment of sending finds no account and ends silently. The turn-off link of that account shows the neutral page above.
- Q: What data is new? → A (derived from NFR-4.1, Principle IV): reminder settings only: on or off, time of day, saved zone, whether it was stopped for rejected messages and the count behind that rule, and the record that a reminder for a given day was already handled so it is not repeated. The address is the account's existing one and is shown to no other user. The settings are account preferences, are not part of publications or plan copies, and are not sent as usage measurement.
- Q: Is the setting in the data export? → A (derived from spec 035, which exports the account's stored preferences): yes, as account preferences with the same state, time and zone, so "everything the product holds about me" stays true. Nothing is added to what deletion covers beyond the settings themselves.
- Q: What if the sending service or the connection is down, or a reminder cannot be sent for any reason? → A (derived from Principle I and INT-9): practice is never affected. A session in progress, offline facts and every other screen behave as before. The failure is retried under the lateness rule and is otherwise silent for the user. The Reminders screen itself needs a connection to save; offline, it says a connection is needed and keeps the last known state visible.
- Q: Where does the setting live and what is its shape? → A (derived from the brief): an item "Reminders" in the account menu, after the language, theme and session-end animation controls and before "Export my data", opens its own screen with a switch (off by default), the time of day and the zone in use. The screen is documented in the design system with its route and states as the constitution requires for a new screen, and the unsubscribe confirmation page is a second new, signed-out screen documented the same way.
- Q: Are reminders also sent on days when the user has already practiced something else, or at the user's most recent activity time? → A (assumed default): only the "complete" rule applies. Smart timing, quiet hours, snooze, per-weekday times and several reminders per day are out of scope.

### Session 2026-12-28 (clarify review)

Reviewed against constitution 1.9.0 (Principles I, IV, IX; Technology Stack "Email" row: Swoosh sent from Oban jobs with retry), INT-9, and the code as delivered (account menu, practice day state of spec 006, data export of spec 035). No item met the materiality test for escalation; the items below are derived or assumed defaults.

- Q: Which stored practice state decides "today's session is complete"? → A (derived from spec 006 and the delivered day-state record): the server's day state of each active plan for the calendar date of today **in the saved zone** and today's weekday. Today is complete when every block planned today in every active plan has a day-state entry marked completed for that date. A block with no entry, or an entry not marked completed (pending or skipped), is not completed. A completed-session record alone does not count; the per-block state decides. Because the device records the session date in the device's zone, a user practicing on a device whose zone differs from the saved one may record a different date; that case is accepted and resolved only by accepting the device's zone (FR-011).
- Q: When reminders are turned off and later turned on again, which zone is used? → A (assumed default, from "the zone never changes silently"): the very first turn-on saves the device's zone (or America/Sao_Paulo). Later turn-ons keep the remembered zone; if the device's zone differs, the screen shows the offer of FR-011 as at any other time. Changing the time alone never changes the zone.
- Q: Can the user pick any zone from a list? → A (assumed default, simplest option satisfying the brief's "shows the zone in use and offers to change it"): no. The only zone change offered is "use this device's zone". No free zone picker in this feature.
- Q: How is the zone shown? → A (assumed default): as its standard zone identifier in plain text with underscores shown as spaces (for example "America/Sao Paulo", "Asia/Tokyo"), the same text in both languages.
- Q: How is the time shown? → A (assumed default, existing product convention): 24-hour "HH:MM" in both languages, on the screen and wherever the email mentions it.
- Q: Which "calendar day" does the one-per-day rule use when the zone changes? → A (assumed default): a day is identified by its calendar date in the zone saved at the moment the reminder is due. If a reminder for that date was already sent, skipped or dropped, none is sent for the same date after a zone change, even if the new zone's chosen time is still ahead.
- Q: How long are the "reminder of a day" records kept? → A (assumed default, Principle IV "only what a feature needs"): only as long as they can prevent a repeat; records older than 30 days are deleted. They are not shown to the user and not part of the export.
- Q: Exactly where is "Reminders" in the account menu? → A (derived from the delivered menu): after the language, theme and session-end animation controls and immediately before "Export my data", as a link styled like "Export my data" that opens the Reminders screen.
- Q: Does turning reminders on emit a feature-use signal (spec 058)? → A (assumed default, from FR-038): no. Reminder settings and sends are not usage measurement in this feature.
- Q: Does a link opened by a mail security scanner justify a confirmation click? → A (derived from the brief, "turns reminders off in one step", "they stop at once"): no. The link acts on opening; the visible confirmation page and the one-action turn-on on the Reminders screen are the recovery.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Get a reminder on a day with practice planned (Priority: P1)

A guitarist turns reminders on, picks 19:00, and on a day when their plan has blocks, an email arrives at about that time. It tells them what is planned today and has one button that opens today's practice.

**Why this priority**: this is the feature. Without the opt-in and the email itself nothing else has value. It brings users back to the daily plan, which is what the product exists for.

**Independent Test**: With a plan active that has 3 blocks of 45 minutes in total on Tuesday, open Reminders, turn them on, set 19:00 and save. Advance to Tuesday 19:00 in the saved zone and confirm one email, within 10 minutes, naming the plan with "3 blocks" and "45 min", and a button that opens today's practice.

**Acceptance Scenarios**:

1. **Given** a signed-in user with reminders off, **When** they open the account menu, **Then** they find "Reminders", which opens a screen showing the switch off, no time and no email promise. **When** they turn it on, choose 19:00 and save, **Then** the screen confirms it is on, at 19:00, in the zone in use.
2. **Given** reminders on at 19:00 and an active plan with 3 blocks, 45 minutes in total, on Tuesday, **When** it is Tuesday 19:00 in the saved zone, **Then** one email reaches the account's address within 10 minutes of 19:00, in the account's language, naming the plan, "3 blocks" and "45 min", with one button that opens today's practice.
3. **Given** two active plans with blocks on Tuesday (2 blocks and 3 blocks, 20 and 25 minutes in total), **When** the reminder is sent, **Then** the email names both plans and says "5 blocks" and "45 min", once.
4. **Given** the user is not signed in on the device where they tap the button, **When** they tap it, **Then** they sign in and land on today's practice.
5. **Given** a user who has never touched the setting, **When** days pass, **Then** no reminder is ever sent.
6. **Given** a user whose account language is English or Portuguese, **When** the reminder is sent, **Then** every text in the email is in that language, with correct plurals, and no text is hard-coded in the other.
7. **Given** the user turns reminders on at 19:30 with 19:00 as the time, **When** today has blocks, **Then** no email is sent today; the next one is sent on the next day with blocks.

---

### User Story 2 - No reminder when there is nothing to remind (Priority: P1)

A reminder is only worth sending when there is something left to do. On rest days, with no active plan, or when today's session is already finished, nothing is sent.

**Why this priority**: a reminder that arrives when there is nothing to do teaches users to ignore or switch off reminders. It is part of the core promise and cheap to verify.

**Independent Test**: With reminders on at 19:00, check four days: a rest day, a day with no active plan, a day with blocks where all of today's blocks were completed at 18:00, and a day with blocks and no practice. Only the last produces an email.

**Acceptance Scenarios**:

1. **Given** reminders on and a weekday with no blocks in any active plan (a rest day), **When** the time arrives, **Then** no email is sent.
2. **Given** reminders on and no active plan at all, **When** the time arrives, **Then** no email is sent.
3. **Given** reminders on at 19:00 and Tuesday with 3 blocks, **When** the user finishes Tuesday's session at 18:00, **Then** no reminder is sent that day.
4. **Given** the user completed 2 of 3 of today's blocks, **When** the time arrives, **Then** the reminder is sent and names 3 blocks and the total minutes of the whole day.
5. **Given** the user completed today's session at 18:00 and then added a block to today's plan, **When** the time arrives, **Then** the reminder is sent, because a block of today is not completed.
6. **Given** the user deactivated their only active plan at 17:00, **When** the time arrives, **Then** no email is sent.
7. **Given** the user practiced a different weekday's blocks today, **When** the time arrives, **Then** today's reminder is still sent if today's own blocks are not all completed.
8. **Given** the same reminder is retried after a temporary failure, **When** the retry sends, **Then** the user receives one email, never two for the same day.

---

### User Story 3 - Stop reminders in one step from any email (Priority: P1)

Every reminder has a link that turns reminders off without signing in. A person who does not want them stops them with one tap, and a page confirms it.

**Why this priority**: the constitution makes reminders opt-in with a way to stop in every message. It is a privacy and trust requirement and must ship with the first email.

**Independent Test**: Take the link from a sent reminder, open it in a browser with no session, and confirm that reminders are off and the page says so. Open it a second time and confirm the same page and no error.

**Acceptance Scenarios**:

1. **Given** a reminder email, **When** the user opens its turn-off link without signing in, **Then** reminders are off at once and a page confirms it, with the way to turn them on again.
2. **Given** the link was opened once, **When** it is opened again, **Then** the same confirmation appears and nothing else changes.
3. **Given** reminders were turned off and on again, **When** an older email's link is opened, **Then** reminders turn off again.
4. **Given** the user turned reminders off through the link, **When** they open the Reminders screen, **Then** it shows them off, and no further email is sent.
5. **Given** a damaged link or the link of a deleted account, **When** it is opened, **Then** a neutral page says the link is no longer valid and offers to sign in, with no hint whether an account existed.
6. **Given** the link page, **When** it is read, **Then** it exposes no address, name, plan or other account data.
7. **Given** a mail program that offers its own unsubscribe control, **When** the user uses it, **Then** it has the same effect as the link.
8. **Given** the page is opened on a 320-point-wide screen, **When** read with a keyboard or screen reader, **Then** the confirmation is announced, the heading is single, and every action has a visible label.

---

### User Story 4 - Choose the time and keep the right time zone (Priority: P2)

The user can change the time or switch reminders off from the settings screen. When they travel, the screen shows the zone currently used and offers to use the zone of the device they are on, never changing it silently.

**Why this priority**: it makes reminders useful for people whose day moves, but the feature delivers value without it as long as the zone saved at turn-on is right.

**Independent Test**: Save reminders at 19:00 with a device zone of America/Sao_Paulo. Open the screen from a device in Asia/Tokyo; confirm it shows America/Sao_Paulo as in use and offers Asia/Tokyo; accept; confirm the next reminder is at 19:00 Tokyo time.

**Acceptance Scenarios**:

1. **Given** reminders on, **When** the user opens the screen from a device whose zone matches the saved one, **Then** it shows the zone in use and offers no change.
2. **Given** the device's zone differs, **When** the screen opens, **Then** it shows the saved zone as in use and offers a single action to use the device's zone, naming it.
3. **Given** the user accepts, **When** the next reminder day arrives, **Then** it is sent at the chosen time in the new zone and the saved zone is shown as the new one.
4. **Given** the user keeps the saved zone, **When** reminders are sent, **Then** they follow the saved zone even though the device is elsewhere.
5. **Given** the device reports no or an unknown zone, **When** reminders are turned on, **Then** America/Sao_Paulo is saved and shown.
6. **Given** reminders on, **When** the user changes the time to 06:00 and saves, **Then** the new time applies from the next occurrence and no reminder is sent at the old time after that.
7. **Given** reminders on, **When** the user turns the switch off and saves, **Then** nothing is sent from then on, and the screen shows off with the time and zone still remembered for turning on again.
8. **Given** the screen is used with a keyboard only, **When** the switch, the time and the zone action are operated, **Then** each has an accessible name, a visible focus, a 44-point target, and the saved result is announced.

---

### User Story 5 - Stop sending to an address that rejects mail (Priority: P2)

When the address keeps rejecting reminders, the product stops trying and tells the user why next time they open the setting.

**Why this priority**: protects the sending reputation and the user's expectations; the feature works for most accounts without it.

**Independent Test**: Simulate three consecutive permanent rejections from the sending service for one account and confirm reminders are off for it and the screen explains why; simulate temporary failures and confirm reminders continue.

**Acceptance Scenarios**:

1. **Given** three reminders in a row are permanently rejected for the address, **When** the third is reported, **Then** reminders are switched off for the account and no further reminder is attempted.
2. **Given** reminders were stopped for that reason, **When** the user opens the screen, **Then** it states the reason in plain words and what to do, and offers to turn reminders on again.
3. **Given** a permanent rejection followed by an accepted message, **When** counted, **Then** the count restarts from zero.
4. **Given** temporary failures (the service is busy or unreachable), **When** they occur, **Then** the reminder is retried and the count of rejections does not change.
5. **Given** the user turns reminders on again after a stop, **When** the next reminder is sent, **Then** the rejection count starts from zero.

---

### User Story 6 - Reminders stay safe around failures and account deletion (Priority: P2)

A brief failure never loses the reminder, a stale one is never sent, and deleting the account ends the emails.

**Why this priority**: this is the difference between a trustworthy reminder and an annoying one. It is mostly invisible when it works.

**Independent Test**: Make sending fail for 30 minutes and confirm the reminder arrives once after recovery; make it fail for 3 hours and confirm nothing arrives for that day; delete an account with a reminder queued and confirm nothing is sent.

**Acceptance Scenarios**:

1. **Given** sending fails at 19:00 and recovers at 19:30, **When** the retry succeeds, **Then** one reminder is sent, and it names the state at the time of sending.
2. **Given** sending is unavailable until 21:05 (more than 2 hours late), **When** the service returns, **Then** that day's reminder is dropped and not sent late.
3. **Given** a dropped reminder, **When** the next day with blocks arrives, **Then** its reminder is sent normally.
4. **Given** a user deletes the account while a reminder is queued or retrying, **When** the time of sending comes, **Then** no email is sent.
5. **Given** the email service is down, **When** the user practices, **Then** the session is unaffected.
6. **Given** a Free account or an account whose paid tier ended, **When** the time arrives, **Then** reminders are sent exactly as for any other account.
7. **Given** a deleted account, **When** an old turn-off link is opened, **Then** the neutral page is shown.

### Edge Cases

- A clock change: a chosen time that does not exist that day is sent at the first existing moment after it; a time that happens twice is sent once.
- The chosen time is 23:45 and sending is late past midnight: the lateness rule drops it at 2 hours, and the reminder is never sent for a different day than the one it was planned for.
- A plan is edited between the moment the user saved the time and the moment of sending: the email reflects the plans as they are at sending.
- The reminder time is changed while a retry for today is pending: the pending one for the old time is dropped unless the new time still lies ahead, in which case the reminder follows the new time.
- Two reminders would apply for the same day (a retry plus a time change): only one is sent.
- The account has a very long plan name or a name with characters that look like markup: the name is shown as plain text and shortened with an ellipsis where needed.
- A plan with blocks but zero minutes in total is named with "0 min"; the day still counts as a day with blocks.
- The user has several active plans and one is deactivated before sending: only the active ones are named.
- The user turns reminders off while a reminder is being sent: either the reminder is not sent, or exactly the one already handed over is the last.
- Sign-in is by another method in a later wave: the reminder goes to the account's address, whichever method it signed in with.
- The turn-off link is opened by a mail security scanner before the user: reminders turn off, which is the same as the user having stopped them; turning on again is one action on the screen.
- The device has no connection when the Reminders screen opens: it shows the last known state and says a connection is needed to save.
- A signed-in user opens the turn-off link: it works the same, shows the confirmation, and the account menu still works afterwards.

## Requirements *(mandatory)*

### Functional Requirements

**Setting**

- **FR-001**: The account menu MUST contain a "Reminders" item, placed after the language, theme and session-end animation controls and immediately before "Export my data", that opens the Reminders screen.
- **FR-002**: Reminders MUST be off for every account until the user turns them on. Existing accounts and new accounts MUST start with reminders off.
- **FR-003**: The Reminders screen MUST show a switch for reminders, the time of day, and the time zone in use, and MUST save the settings only when the user saves.
- **FR-004**: The time of day MUST be chosen in 15-minute steps from 00:00 to 23:45, and 19:00 MUST be preselected when reminders are turned on.
- **FR-005**: Saving MUST NOT cause an immediate email; if the chosen time already passed today, no reminder is sent for today.
- **FR-006**: Turning the switch off and saving MUST stop all reminders for the account and MUST keep the chosen time and zone remembered.
- **FR-007**: The Reminders screen MUST work with the keyboard, name every control, announce the saved result, meet the 44-point target rule and work from 320 to 1920 points wide, in both languages.
- **FR-008**: The Reminders screen MUST say that a connection is needed to save when the device is offline and MUST keep the last known state visible.

**Time zone**

- **FR-009**: When reminders are turned on for the first time, the account MUST save the time zone reported by the device, or America/Sao_Paulo when none or an unrecognized one is reported. Later turn-ons and time changes MUST keep the saved zone. The zone MUST be shown as its identifier with underscores as spaces, and times MUST be shown as 24-hour HH:MM.
- **FR-010**: The saved zone MUST be the only zone that decides when a reminder is sent and which weekday counts as today. It MUST NOT change unless the user accepts the offer to use another zone.
- **FR-011**: When the Reminders screen opens on a device whose zone differs from the saved one, the screen MUST show the saved zone as the one in use and offer a single action to use the device's zone, naming it. Accepting MUST save it; the user can also keep the saved zone. No other way to choose a zone is offered.
- **FR-012**: A reminder on a day when the clock changes MUST follow the rule that a nonexistent time is sent at the first existing moment after it and a repeated time is sent once.

**Eligibility**

- **FR-013**: A reminder for a day MUST be sent only when, at the moment of sending, reminders are on and not stopped, the account exists, at least one active plan has at least one block on today's weekday in the saved zone, and not every block planned for today in every active plan is marked completed in the server's day state for today's date in the saved zone (a completed-session record alone, or a pending or skipped block, does not count as completed).
- **FR-014**: No reminder MUST be sent on a rest day, with no active plan, or when today's session is complete, with the state read at the moment of sending.
- **FR-015**: Plans MUST be counted together across all active plans for the day. Inactive plans MUST NOT count.
- **FR-016**: At most one reminder MUST be sent per account per calendar day in the saved zone, including retries, settings changes and zone changes; once a date was sent, skipped or dropped, no reminder is sent for that date. Records of handled days MUST be deleted after 30 days.

**Content**

- **FR-017**: The email MUST be written in the account's language at the time of sending, with correct plurals for the block count and the product's duration formats (04-patterns § 5.3, through the one server duration formatter).
- **FR-018**: The email MUST name every active plan with blocks today, state the total number of blocks and the total minutes of today's blocks across them, and contain one button that opens today's practice.
- **FR-019**: The email MUST NOT contain exercise instructions, block notes, tempo history, streaks, promotions or any marketing content. User-written text in it MUST be plain text.
- **FR-020**: The email MUST contain a visible link that turns reminders off, and MUST offer the mail program's own unsubscribe control where mail programs provide one, with the same effect.
- **FR-021**: The button MUST lead a signed-out visitor through sign-in and then to today's practice, and MUST carry no credential.

**Timing and retries**

- **FR-022**: A reminder MUST be handed to the sending service no earlier than the chosen time and, in normal operation, within 10 minutes after it.
- **FR-023**: A sending failure MUST be retried, without losing or duplicating the reminder.
- **FR-024**: A reminder that would be handed over more than 2 hours after the chosen time MUST be dropped, MUST NOT be sent later or on another day, and MUST NOT show the user any message. Later days MUST be unaffected.
- **FR-025**: A change of the time, the switch or the zone MUST apply to the first occurrence that is still ahead, and a pending reminder for the old time MUST NOT be sent.

**Turning off by link**

- **FR-026**: The turn-off link MUST be personal to the account and MUST NOT be guessable or derivable from the address or any visible value.
- **FR-027**: Opening the link, signed in or not, MUST turn reminders off at once with no further confirmation click, and MUST show a page that confirms it and says how to turn them on again.
- **FR-028**: Opening the link again, from the same or an older email, MUST show the same confirmation and change nothing else. The link MUST stay valid as long as the account exists.
- **FR-029**: The page MUST show no address, name, plan or other account data, MUST NOT sign anyone in, and MUST be in the account's language when the account is known and by the browser preference rule otherwise.
- **FR-030**: A link that matches no account MUST show a neutral page that says the link is no longer valid and offers to sign in, without saying whether an account existed.
- **FR-031**: The confirmation page MUST meet the accessibility rules (single level 1 heading, announced result, visible labels, 44-point targets, 320 to 1920 points wide) in both languages.

**Rejected addresses**

- **FR-032**: When 3 reminders in a row are permanently rejected for an account's address, with no accepted message in between, reminders MUST be switched off for the account and no further one MUST be attempted.
- **FR-033**: Temporary failures MUST be retried and MUST NOT count toward the 3; an accepted message MUST reset the count.
- **FR-034**: When reminders were stopped for rejected messages, the Reminders screen MUST say so in plain words, say what to do (the address comes from the sign-in provider and cannot be changed here), and offer to turn reminders on again, which resets the count.

**Privacy, tiers and deletion**

- **FR-035**: The email MUST go only to the account's own address. The address MUST NOT be shown to other users, and the only reminder data stored MUST be the setting, the zone, the stopped state with its count, and the record that a day was handled.
- **FR-036**: Reminders MUST be the same for every tier, with no limit, price or upgrade prompt, and a tier change MUST NOT stop them.
- **FR-037**: Deleting the account MUST erase its reminder data, and a reminder queued or retrying for it MUST NOT be sent.
- **FR-038**: The reminder settings MUST be included in the data export as account preferences and MUST NOT be part of publications, plan copies or usage measurement; turning reminders on or sending one MUST NOT emit a feature-use signal. The records of handled days are not exported.
- **FR-039**: A failure of the sending service MUST NOT interrupt or alter any practice session, queued practice fact or other screen.
- **FR-040**: The Reminders screen and the confirmation page MUST be documented in the design system with their route and states, and MUST be built from the documented components.

### Key Entities

- **Reminder settings**: per account. Whether reminders are on, the chosen time of day, the saved time zone, whether they were stopped for rejected messages and the count of consecutive permanent rejections. Created when the user first saves; erased with the account.
- **Reminder of a day**: one per account and calendar day in the saved zone. Records that this day's reminder was sent, skipped (nothing to do or already complete) or dropped (too late), so it is never repeated. Deleted after 30 days and erased with the account.
- **Turn-off link**: a personal, unguessable reference to an account's reminder setting. It carries no other information and stays valid as long as the account exists.
- **Reminder email**: the message for one day: the account's language, the plans with blocks, the totals, the open-practice button and the turn-off link. Not stored with exercise content.
- **Active plan, block, completed session**: existing entities (specs 005, 006, 053), read at the moment of sending to decide whether and what to send.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user can turn reminders on and save a time in no more than 4 interactions from any screen (open the account menu, open Reminders, turn on and choose the time, save).
- **SC-002**: In 95% of reminders sent in normal operation, the email is handed to the sending service between the chosen time and 10 minutes after it.
- **SC-003**: Across all test accounts and days, 0 reminders are sent on rest days, with no active plan, with reminders off, or when every block planned for today is completed; and 0 days produce more than one reminder per account.
- **SC-004**: 100% of reminders contain a working turn-off link, and opening it turns reminders off in a single step in under 2 seconds with no sign-in; opening it twice gives the same result.
- **SC-005**: 100% of reminders that would be handed over more than 2 hours after the chosen time are dropped; 100% of failures shorter than that are delivered once.
- **SC-006**: 0 reminders are sent after an account is deleted or after reminders are turned off, including for a reminder queued before the change.
- **SC-007**: With a device in a time zone different from the saved one, in 100% of checks the Reminders screen shows the saved zone as in use and offers the device's zone, and no reminder time changes without the user accepting.
- **SC-008**: In every check, the email, the Reminders screen and the confirmation page appear with no untranslated string in Portuguese and in English, and the screens pass the accessibility and 320-to-1920-point checks.
- **SC-009**: A practice session in progress is unaffected in 100% of checks with the sending service unavailable.

## Assumptions

- The account's address is the one the sign-in provider gave; it is not editable in this feature.
- The sending service and the verified domain are an operator task listed under Manual items in the breakdown README; this feature assumes a working one exists in each environment and is verified by tests that replace the service.
- The product has no stored time zone on accounts today (specs 005, 006, 027); this feature adds the first one, used only for reminders. Progress, Plan and Practice keep using the device's zone.
- Up to three plans can be active (spec 053) and "plan order" is the one the product already uses (spec 054).
- A day's session state and completed sessions (spec 006) are readable on the server at the moment of sending; practice facts still queued on a device are not known to the server and are not guessed, so a user who finished a session offline and has not reconnected may still get that day's reminder.
- The Reminders screen and the confirmation page are new screens and are recorded in the design system and its screen registry as the constitution requires.
- Out of scope: marketing messages, push notifications to the device, summaries by email, per-weekday times, several reminders per day, snooze, quiet hours, changing the address, and any tier gating.
