# Feature Specification: Start practice without a connection

**Feature Branch**: `feature/065-offline-practice`

**Created**: 2026-12-30

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/011-practice-habit/004-offline-practice.md (id 004, offline-practice)."

## Clarifications

### Session 2026-12-30

Sources: the breakdown brief `011-practice-habit/004-offline-practice.md`, product specification `specs/autonomous/guitar-ritual/` (`00-overview.md` out of scope, `08-edge-cases-and-error-handling.md` EC-5.1 to EC-5.4, `11-pro-tier.md` PR-1), `specs/autonomous/feature-map-and-pro-split.md`, constitution 1.9.0 (Principles I practice never stalls, II durable data on the server, III timing, IV privacy, V accessible and bilingual, VI agnostic specs, VIII design system, IX free practice) and the delivered specs 002 (sign-in), 005 and 006 (weekly plan, "today", daily session), 012 (system states: offline banner, pending form, waiting-to-sync tag), 016 (practice screen), 044 (recorder and its per-account device storage), 057 (account tiers), 063 (account menu) and 064 (installable app). The session is non-interactive, so no question was put to a person; every item below is **derived** from a source or an **assumed default**.

- Q: What does "the device keeps the current week's sessions ready" keep? → A (derived from the brief): for the signed-in account, the plan of the current week as the product shows it: for each day of the week, its planned blocks, and for each block the exercise content needed to practice it (instructions, tempo and timing settings, tablature, fretboard, chord diagrams, Note Reader material, speed trainer settings) and the addresses of its videos and linked audio. It does not keep the videos or the audio themselves, other weeks, the gallery, the exercise library outside the week's blocks, history or progress. "Current week" is the week the product uses to decide "today", as of the last time the device refreshed it.
- Q: When is the kept week refreshed? → A (derived from the brief and Principle II): every time the product is used with a connection by a signed-in person, the device refreshes it in the background: when practice, the plan or the exercises are opened, and when the plan or an exercise used by the week changes on this device. The refresh never delays or interrupts practice, and a refresh that fails changes nothing: the previous kept week stays. The server stays the source of truth; the kept week is only a copy to practice from.
- Q: What does "a user who has opened Fretmonk on that device before" mean? → A (derived from the brief and the sign-out rule): a person who, on this device, is signed in and has a kept week for the current week. A person who never signed in on this device, who signed out, or whose kept week does not cover today has no kept plan to open and sees the existing offline notice (see the item on "today is outside the kept week"). Signing in always needs a connection; this feature adds no offline sign-in.
- Q: When does practice open from the kept plan instead of the live one? → A (derived from the brief, "with no connection", and Principle I): when the person opens the practice screen and the device has no connection, or the product does not answer within 5 seconds (assumed default, chosen because poor signal is the stated problem and waiting longer on a music stand is worse than starting). With a connection that answers, practice opens as today from the live plan and nothing about this feature is visible except the background refresh. A person who has the practice screen open when the connection drops keeps the behavior delivered by spec 012 (the session survives; nothing changes).
- Q: What does "today" mean offline? → A (derived from spec 006): the same rule as online, using the device's calendar day and time zone: the kept week's day that matches the device's date. A day with no planned blocks shows the same "nothing planned today" state as online.
- Q: What if today is outside the kept week (for example the device was last online the previous week)? → A (assumed default, from "the current week's sessions"): there is no kept plan for today. The person sees the existing offline notice (the same one as a person with no kept plan), which says the plan has to be loaded with a connection. The product does not guess at next week from last week's plan.
- Q: Which actions work in the offline session? → A (derived from the brief and Principle I): everything that runs on the device in the practice screen: start, pause and finish a block's timer, the metronome, the speed trainer, the tuner, the Note Reader, the recorder, reading the instructions, the tablature, the fretboard and the chord diagrams, completing blocks, logging a tempo, changing between a block's tablature variations, and finishing the session. Nothing that needs the server to answer is required. Muting and device-only preferences work as today.
- Q: What do the Pro-only tools do offline? → A (derived from Principle IX and spec 057): they follow the tier the server last gave this device, kept with the plan. The feature adds no tier rule: it neither unlocks a tool a Free account would not have online, nor takes one away.
- Q: What is shown for videos and linked audio offline? → A (derived from the brief and spec 012): the block keeps its place for them and says, in plain words, that videos and linked audio need a connection, and that they come back with it. The block, its timer and everything else on it stay usable. When the connection returns while the practice screen is open, they become available without reloading the page or touching the timer.
- Q: How are completed blocks, tempos and the finished session kept? → A (derived from Principle I and EC-5.1): exactly as the product already queues practice facts for a session that loses its connection: kept on the device, shown in the pending form with "not saved yet", counted in the "waiting to sync" tag of the offline banner, and kept across a reload or a closed browser. The feature does not change the pending form or the banner (spec 012); it makes the same behavior available to a session that was opened without a connection.
- Q: Which day does an offline fact belong to? → A (derived from the scenario "on the day they were practiced" and spec 006 FR-012; realigned at clarify review): the session's date, which is today on the device's calendar in the user's time zone (the browser's zone, America/Sao_Paulo if none or unknown) at the moment the practice screen opened, exactly as online, never the day the connection returned. A session opened before midnight and finished after keeps the date it opened with.
- Q: What does "sent once when the connection returns" require? → A (derived from Principle I, "without duplicating or losing entries"): every fact is accepted by the server at most once and at least once in effect: sending it again for any reason (a second window, a dropped reply, a reload mid-send) never creates a second entry in Progress, history or tempo logs, and a fact is not removed from the device until the server confirmed it. Facts are sent in the order they were made.
- Q: When does sending start? → A (derived from the brief and spec 012): automatically, as soon as the device is back online, in whichever window of the product is open, and also the next time the product is opened with a connection when no window was open at that moment. No button is needed; the pending marks and the tag clear as each fact is confirmed.
- Q: What if the plan changed on another device in the meantime? → A (derived from the scenario): the offline session is run from the kept version of the plan and nothing is blocked or rewritten because of the difference. Its facts are accepted by the server even if the block, the day or the exercise has since been changed or removed, and are recorded on the day they were practiced. After reconnecting, the practice screen and the plan show the plan as the server now has it; the kept week is replaced by it. The session's facts are never moved to another day or dropped to match the new plan.
- Q: What does the person see for a block in the offline session whose exercise was deleted on another device? → A (assumed default): nothing different: the kept copy is practiced. In Progress and history, the fact follows the existing rule for facts about an exercise that no longer exists (as for an exercise deleted after practice today); this feature adds no new state for it.
- Q: What if two devices practice the same day, one of them offline? → A (derived from spec 006 and "exactly once"): each fact is a separate event with its own identity, so facts from the two devices are all kept and none is merged or lost; how the day's totals combine them is the existing behavior of the daily session for two devices. This feature adds no new rule.
- Q: How does the screen say "how recent the kept plan is"? → A (derived from the brief): when practice is opened from the kept plan, a line near the top of the practice screen, below the offline banner, says when the plan was last confirmed by the server, for example "Plan from Tuesday, 10:42" (weekday and time in the device's time zone; with a date instead of the weekday when it is not from the last six days; shown in the account's language by the one formatter for date and time). It is not shown when practice runs from the live plan.
- Q: What if the connection returns while the offline practice is open? → A (derived from Principle I): practice keeps running untouched; pending facts are sent; the "plan from" line is replaced by the live state only when the person is not in the middle of a block (no running timer), and then the screen shows the plan as the server has it. The page never reloads under a running timer, metronome, tuner or recorder.
- Q: What do other screens do without a connection? → A (derived from the brief and EC-5.4): they show the existing offline notice. When the device has a kept plan for today, the notice gains a link or button "Back to today's practice" (in the account's language), which opens the offline practice. Without a kept plan, the notice is as today, with no such link. The notice is not a new route and not a new screen; it gets one more control.
- Q: How does a person get from the offline practice to another screen and back? → A (derived from the above): the top bar stays as on the practice screen. Choosing another screen shows the offline notice with the way back to practice. Nothing needs a connection to leave or to return to practice. The account menu entries that need the server (export, delete account, reminders, install) show the notice too; "Sign out" keeps working (see below).
- Q: Does the installed app (spec 064) behave differently? → A (derived from spec 064 FR-016): no. Spec 064 installed the app and left offline start to this feature. An app started from its icon with no connection opens today's practice from the kept plan when there is one, and the offline notice when there is not.
- Q: What happens to the kept data on sign-out? → A (derived from the brief): everything kept on the device for that account is removed: the kept week, the tier, the pending facts and the device-side bookkeeping; the exception is the recorder's takes, which keep their existing rule (signing out does not erase them; they are stored under the account and never shown to another account, spec 044). After sign-out the device behaves as one that was never signed in: offline, it shows the existing offline notice with no link back to practice.
- Q: What if facts are still waiting when the person signs out? → A (derived from the brief, "warned first"): the person is warned before anything is removed. The warning says how many entries are not saved yet (the same count as the tag), that they will be lost if the person signs out now, and what to do: wait for the connection or sign out anyway. It is shown in place inside the account menu, with the same two-step pattern as other destructive actions in the product, with no dialog; the first press shows the warning and a second, explicit press confirms ("Sign out anyway"). Choosing to stay leaves everything as it was. With no waiting facts, signing out is a single step as today.
- Q: Can the person sign out while offline? → A (assumed default): yes. Signing out removes the kept data and ends the sign-in on the device at once, so that the next person on the device cannot reach the account's plan, even if the server cannot be told until the connection returns; the same warning for waiting facts applies.
- Q: What if the sign-in expired or was ended elsewhere while the device was offline? → A (assumed default, Principle II): the offline session still runs from the kept plan, because the device cannot know. When the connection returns, if the server asks for a new sign-in, the waiting facts stay on the device, are not shown to or sent for anyone else, and are sent when the same account signs in again on this device. They are never sent under another account.
- Q: What happens when another person signs in on the same device? → A (derived from the scenario): they never see the previous person's plan or facts. Whenever a person signs in, any kept week or waiting facts that belong to a different account are not used for them: the kept week of the previous account is removed at that point, and the previous account's waiting facts (from a sign-in that expired, not from a sign-out) stay hidden on the device until that account signs in again, then are sent. The kept week is always tied to the account it was made for, and the offline practice opens only for that account.
- Q: How long do waiting facts stay on the device? → A (assumed default): until the server confirms them, or until the person signs out and confirms the warning. There is no timeout. If the server refuses a fact for good (for example the account no longer exists), it is removed from the device and the person is told once, in plain words, that an entry could not be saved.
- Q: What if the device cannot keep the data (storage full, storage blocked, private browsing that clears it)? → A (derived from Principle I): practice with a connection works exactly as today and the product does not nag; a person who then opens it offline sees the existing offline notice. If a fact cannot be kept while offline, the session continues and the screen says, in plain words, that an entry could not be kept on this device and what to do (free space or reconnect before closing the page).
- Q: Does the feature use or store any new kind of data? → A (derived from Principles II and IV): no new kind of data reaches the server. The device keeps a copy of the account's own plan content, which the product shows the same account anyway; no email, no photo, no other person's data and no audio is part of it. Recordings stay where they are. User-supplied text in the kept plan is shown as plain text exactly as online. Usage measurement is not changed; no offline-specific measurement is added.
- Q: Does the tier matter? → A (derived from the brief, "free for everyone", PR-1 and Principle IX): no. Free and Pro accounts get the same offline start. No limit, price or upgrade prompt appears.
- Q: Is a new screen added? → A (derived from the above): no. The feature changes the practice screen (the "plan from" line and the notices for videos and audio), the existing offline notice (a link back to practice) and the account menu (the sign-out warning). The line, the notice's link and the sign-out warning are documented in the design system in the same change as Principle VIII requires; no new route needs a registry row.
- Q: Which address opens the offline practice? → A (derived from spec 064 and the router; clarify review): the practice address `/practice`, which is also the installed app's start address. Every other address, including the public start page `/`, is an "other screen" and shows the offline notice, with "Back to today's practice" when there is a kept plan for today (FR-030).
- Q: When does the 5-second wait start? → A (assumed default, clarify review): when the practice address is requested; if the server's page has not arrived 5 seconds later, the kept plan opens. A late answer then follows FR-013 (never replaces a running block).
- Q: What if today's session was already started on this device before the connection was lost? → A (derived from spec 006 and the device's existing mirrored day state; clarify review): opening practice offline the same day resumes the session as reopening it online would: completed blocks and elapsed time come from the day state last known to the device (the server's at the last refresh plus this device's own queued facts). Blocks completed on another device after the last refresh are not known and are not shown until reconnecting (FR-031).
- Q: Which facts can be produced offline? → A (assumed default, clarify review): exactly the kinds the online practice screen already queues (block completed, tempo logged, a logged tempo withdrawn, session completed, day's state); no new kind (FR-032).
- Q: What does the end-of-session summary show offline? → A (derived from spec 062 FR-012): the existing rule: the streak built from the last streak the device received plus the session just finished, or, when the device never received one, the text that the streak appears when the connection returns. That last streak is account data on the device and is removed on sign-out (FR-033).
- Q: How is an offline sign-out finished at the server, since the device cannot reach it? → A (assumed default, Principle IV; clarify review): the device side takes effect at once (kept data removed, offline the device behaves as never signed in). The device remembers that a sign-out is owed, and at the first opening of the product with a connection it completes the sign-out at the server before showing any page with the account's data; the person then sees the signed-out start. Testable: sign out offline, reconnect, open `/practice` → the sign-in screen, not the account's practice (FR-019).
- Q: Does it include editing offline, browsing the gallery offline, or downloading videos or audio? → A (derived from the scope boundary): no. Plans, exercises and the gallery stay read-only or unavailable without a connection exactly as today (their screens show the offline notice). Videos and audio are never downloaded or kept.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Open today's practice with no connection (Priority: P1)

A guitarist walks into a basement rehearsal room with no signal and opens Fretmonk. They had used it on this phone earlier in the week. Today's blocks appear and they start the timer on the first block, with the metronome, tablature and the rest of the tools working as in a connected session.

**Why this priority**: this is the whole point of the feature (Principle I, "from wave 011, today's practice MUST also open without a connection"). Without it the other stories have nothing to apply to.

**Independent Test**: use the product with a connection on a device (signed in, practice opened), turn the connection off, close and open the product at the practice screen, and verify that today's blocks appear from the kept plan and that the timer starts, the metronome runs and the block's instructions, tablature, fretboard and chord diagrams show. Testable without the other stories.

**Acceptance Scenarios**:

1. **Given** a signed-in user who used Fretmonk on this device with a connection this week, **When** they open the practice screen with no connection, **Then** today's planned blocks appear in the same order and with the same content as online, and the timer of a block can be started.
2. **Given** that offline practice, **When** the user uses the metronome, the speed trainer, the tuner, the Note Reader and the recorder, **Then** each works as in a connected session, with the same timing accuracy.
3. **Given** a block with instructions, tablature, a fretboard and chord diagrams, **When** the user opens it offline, **Then** all of them are shown as online.
4. **Given** a block with a video or linked audio, **When** the user opens it offline, **Then** the block says that videos and linked audio need a connection and the rest of the block stays usable; when the connection returns they become available without reloading the page.
5. **Given** a day with no planned blocks, **When** the user opens practice offline, **Then** they see the same "nothing planned today" state as online.
6. **Given** a device whose connection is present but the product does not answer within 5 seconds, **When** the user opens the practice screen, **Then** today's practice opens from the kept plan.
7. **Given** a user with a working connection, **When** they open practice, **Then** it opens from the live plan with no offline line, and the kept week has been refreshed in the background without delaying the screen.
8. **Given** the installed app (spec 064), **When** it is started from its icon with no connection, **Then** the result is the same as in a browser: today's practice from the kept plan.

---

### User Story 2 - Offline results are kept, shown as pending and sent once (Priority: P1)

The guitarist finishes blocks, logs tempos and finishes the session without a connection. The results stay on the device, marked as not saved yet. When the connection returns they are sent without any action, and Progress shows the session and tempos on the day they practiced, once.

**Why this priority**: without it, offline practice would lose the work (Principle I), and a half-working offline start is worse than none.

**Independent Test**: practice and finish a session offline, check the pending marks and the count, reconnect, then check Progress for the session and the tempos on the right day, and that sending a second time creates no duplicate. Testable with Story 1's start only.

**Acceptance Scenarios**:

1. **Given** offline practice, **When** the user completes a block and logs a clean tempo, **Then** each shows the pending form ("not saved yet"), and the waiting-to-sync tag counts them.
2. **Given** pending facts and a finished offline session, **When** the user reloads the page or closes and opens the product offline, **Then** the facts, their pending marks and the finished session are still there.
3. **Given** pending facts, **When** the connection returns, **Then** they are sent automatically in the order they were made, the pending marks and the tag clear as each is confirmed, and no action is needed.
4. **Given** the session was finished offline on one day and the connection returned the next day, **When** the user opens Progress, **Then** the session, its minutes and its tempos appear on the day they were practiced.
5. **Given** the same facts are sent twice (two windows open, a dropped reply, a reload during sending), **When** the server has received them, **Then** each fact appears once in Progress, history and tempo logs.
6. **Given** pending facts and no window of the product open when the connection returns, **When** the user next opens the product with a connection, **Then** the facts are sent.
7. **Given** the connection returns while the user is in the middle of a block, **When** the facts are sent, **Then** the timer, metronome, tuner and recorder are not interrupted and the page is not reloaded.

---

### User Story 3 - A plan changed on another device is no problem (Priority: P2)

While the guitarist practiced offline from the kept plan, the same plan was edited on a laptop. The offline session runs from the version they have, its results are still accepted, and after reconnecting the newer plan appears.

**Why this priority**: the situation is common for people with two devices, and a wrong outcome (facts rejected, practice blocked, results moved) would cost trust; but it is a variation on Stories 1 and 2.

**Independent Test**: keep a week on device A; on device B, change a block (or delete the exercise) of today; practice and finish offline on A; reconnect A and check the facts were accepted on the right day and that A now shows B's plan.

**Acceptance Scenarios**:

1. **Given** a kept plan and a newer plan on the server, **When** the user practices offline, **Then** the session uses the kept version, and nothing says it differs from the server.
2. **Given** the offline session's facts about a block or exercise changed or deleted on another device, **When** the connection returns, **Then** the facts are accepted and recorded on the day they were practiced.
3. **Given** facts accepted, **When** the practice screen or the plan is opened after reconnecting, **Then** they show the plan as the server now has it.
4. **Given** the user's session was finished offline, **When** the newer plan arrives, **Then** the finished session is not reopened, moved to another day or dropped.

---

### User Story 4 - Sign-out and shared devices keep the plan private (Priority: P2)

On sign-out, everything kept on the device for that account is removed (the recorder's takes follow their existing rule); if facts are still waiting, the person is warned first. Another person who signs in on the same device never sees the previous person's plan.

**Why this priority**: the privacy rule (Principle IV) must hold before the feature goes out, but it applies only after Stories 1 and 2 exist.

**Independent Test**: keep a week, add pending facts offline, sign out and verify the warning, confirm and verify nothing of the account is left except recorder takes; sign in as another account and verify no plan or fact of the first account appears.

**Acceptance Scenarios**:

1. **Given** a signed-in user with a kept week and no waiting facts, **When** they sign out, **Then** the kept week and device-side data for the account are removed, and the recorder's takes are untouched.
2. **Given** waiting facts, **When** the user chooses "Sign out", **Then** a warning in place says how many entries are not saved yet and that they will be lost, with "Sign out anyway" and a way to stay signed in, and nothing is removed until they confirm.
3. **Given** the user stays signed in after the warning, **When** the menu closes and reopens, **Then** nothing was changed and the facts are still waiting.
4. **Given** a device signed out of account A, **When** it is opened with no connection, **Then** it shows the existing offline notice with no link to practice.
5. **Given** account A's device data, **When** person B signs in on the same device, **Then** B never sees A's kept plan or facts, and A's kept week is no longer on the device.
6. **Given** A's session expired offline and facts are still waiting, **When** B signs in, **Then** A's facts are not sent for B and not shown; when A signs in again they are sent.
7. **Given** the user is offline, **When** they sign out, **Then** the device is signed out at once and the kept data is removed, with the same warning when facts are waiting.

---

### User Story 5 - Say how recent the plan is and point the way back from other screens (Priority: P3)

The offline practice screen says how recent the kept plan is, so the guitarist knows whether to trust it. Other screens, which still need a connection, show the existing offline notice with a way back to practice.

**Why this priority**: it supports trust and orientation but does not change what the person can practice or save.

**Independent Test**: open practice offline and read the "plan from" line; navigate to the plan screen offline and verify the notice and the way back; reconnect and verify the line is replaced.

**Acceptance Scenarios**:

1. **Given** practice opened from the kept plan, **When** the screen shows, **Then** a line says when the plan was last confirmed by the server, in the account's language and the device's time zone.
2. **Given** a plan last confirmed more than six days before, **When** the line shows, **Then** it shows the date instead of the weekday.
3. **Given** a kept plan for today, **When** the user opens another screen of the product offline, **Then** they see the existing offline notice with "Back to today's practice", which opens the offline practice.
4. **Given** no kept plan for today, **When** the user opens any screen offline, **Then** they see the existing offline notice with no such link.
5. **Given** today is outside the kept week, **When** the user opens practice offline, **Then** they see the offline notice, not an old week's plan.
6. **Given** offline practice open and the connection returns with no block running, **When** the plan is refreshed, **Then** the "plan from" line goes away and the live plan shows.

---

### Edge Cases

- The device is offline at midnight: as online (spec 006 FR-012), a practice screen left open keeps the date it opened with and records its facts on it; reopening or reloading after midnight computes the new day, which shows its blocks if it is inside the kept week, or the offline notice if not.
- A person opens practice offline, finishes a block, and the page is closed with facts pending: the browser's warning before closing applies as delivered (EC-5.3), and the facts are kept on the device.
- The person has two windows of the product open on the device when the connection returns: each fact is sent once overall.
- The server is reachable but slow when the person opens practice: after 5 seconds without an answer the kept plan opens; if the live answer arrives later, it does not replace the screen under a running block.
- The kept plan is open and the connection returns, but the person is in a block with a running timer: the plan is not replaced until the block's timer is not running.
- The sign-in session expired during a long offline stretch: the practice and its facts work as above; the server's request for a new sign-in on reconnect keeps the facts waiting until the same account signs in.
- A fact is refused for good by the server: it is removed and the person is told once, in plain words.
- The device storage is full while offline: the session goes on, the screen says an entry could not be kept on this device and what to do.
- A person clears the browser's data while facts are waiting: nothing can be recovered; the product cannot tell the person it happened and behaves as a device never used.
- The language is changed while on the offline practice screen: the offline texts follow the account's language; with no connection the language change itself is not saved to the server and follows the existing offline behavior.
- The recorder's takes made offline remain on the device under the account and the exercise, as for online takes; they are never sent.
- The kept week has a block with an exercise using a tablature variation: the variation selection works offline; the selection is a device-side preference as online.
- The account is deleted on another device while this device practices offline: on reconnect the facts are refused for good, are removed, and the person is told once.
- Two accounts on the same device alternately: each account's kept week is only used for that account, and only the last signed-in account has a kept week.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The device MUST keep, for a signed-in account, a copy of the current week's plan sufficient to practice every day of that week: for each day its planned blocks, and for each block the exercise content, settings and addresses of videos and linked audio that the practice screen uses. It MUST NOT keep other weeks, the gallery, history, progress, videos or audio.
- **FR-002**: The device MUST refresh the kept week in the background whenever the product is used with a connection by a signed-in person (when practice, the plan or the exercises are opened, and when the plan or an exercise in the week changes on this device). A refresh MUST NOT delay, interrupt or alter practice, and a failed refresh MUST leave the previous kept week in place.
- **FR-003**: When the person opens the practice screen and the device has no connection, or the product does not answer within 5 seconds, and the device has a kept week for the signed-in account that includes today, the product MUST open today's practice from the kept plan. "Today" MUST follow the device's calendar day and time zone, using the same rule as the online daily session.
- **FR-004**: In the offline session the timer, metronome, speed trainer, tuner, Note Reader, recorder, instructions, tablature, fretboard and chord diagrams MUST work as in a connected session, with the same timing accuracy (Principle III) and without waiting for the server.
- **FR-005**: The offline session MUST let the person start and finish blocks, complete blocks, log tempos, switch tablature variations and finish the session, with the same rules and the same screens as online.
- **FR-006**: A block's videos and linked audio MUST say, in plain words in the account's language, that they need a connection, while the rest of the block stays usable; when the connection returns they MUST become available without reloading the page or touching running timers.
- **FR-007**: Completed blocks, logged tempos and the finished session made offline MUST be kept on the device (surviving a reload and a closed browser), shown in the existing pending form with "not saved yet", and counted in the existing waiting-to-sync tag, as already delivered for a session that loses its connection (spec 012). This feature MUST NOT change that pending form or the banner.
- **FR-008**: When the connection returns, the device MUST send the waiting facts automatically, in the order they were made, in any open window, and at the next opening of the product with a connection when none was open. No button or action MUST be needed. A fact MUST NOT be removed from the device before the server confirmed it.
- **FR-009**: Each fact MUST appear once in Progress, history and tempo logs however many times it was sent (second window, dropped reply, reload during sending).
- **FR-010**: Every fact MUST carry the session's date as defined by spec 006 FR-012 (today in the user's time zone when the practice screen opened, fixed while it stays open), never the day it was sent, so that Progress shows the session and tempos on the day they were practiced. Testable: open practice offline at 23:50, finish the session at 00:10, reconnect two days later → the session and its tempos are on the first date.
- **FR-011**: The offline session MUST run from the kept version of the plan even when the plan changed elsewhere. Its facts MUST be accepted by the server even if the block, the day or the exercise was changed or removed, MUST keep their day, and MUST NOT be moved, merged or dropped to match the newer plan. After reconnecting, the practice screen and the plan MUST show the plan as the server has it, and the kept week MUST be replaced by it.
- **FR-012**: When practice opens from the kept plan, a line below the offline banner MUST say when the plan was last confirmed by the server, using the one formatter for date and time (weekday and time for the last six days, date and time otherwise), in the account's language and the device's time zone. It MUST NOT show when practice runs from the live plan, and MUST go away when the live plan replaces the kept one.
- **FR-013**: When the connection returns during offline practice, the product MUST NOT reload the page or replace the plan while a block's timer is running or a metronome, tuner or recorder is active, and MUST NOT lose any running state. The live plan MUST replace the kept one only when no block is running.
- **FR-014**: Every other screen opened without a connection MUST show the existing offline notice. When the device has a kept plan for today the notice MUST also offer "Back to today's practice", which opens the offline practice. Without a kept plan the notice MUST be as today. No new route or screen is added.
- **FR-015**: When there is no kept week for the signed-in account, the account never signed in on the device, the person signed out, or today is outside the kept week, opening the product without a connection MUST show the existing offline notice, not a plan from another week or account.
- **FR-016**: Signing in MUST still require a connection; this feature MUST NOT add offline sign-in.
- **FR-017**: On sign-out, the device MUST remove everything kept for that account (the kept week, the tier, the waiting facts and the device-side bookkeeping), except the recorder's takes, which keep their existing rule (spec 044). After sign-out the device MUST behave as one never signed in.
- **FR-018**: When facts are still waiting at sign-out, the product MUST warn before removing anything: in place in the account menu, with no dialog, with the number of entries not saved yet, a statement that they will be lost, a way to stay signed in and an explicit "Sign out anyway" as a second press. Without waiting facts, signing out MUST stay one step.
- **FR-019**: Signing out MUST work offline: the device MUST be signed out and its kept data removed at once, with the same warning when facts are waiting. The sign-out at the server MUST be completed at the first opening of the product with a connection, before any page with the account's data is shown, so the next person on the device lands signed out.
- **FR-020**: A kept week and its waiting facts MUST be tied to the account they belong to. When a different person signs in on the device, the previous account's kept week MUST NOT be used or shown and MUST be removed, and the previous account's waiting facts (left by an expired sign-in, not by a sign-out) MUST stay hidden, never be shown to or sent for another account, and be sent when that account signs in again.
- **FR-021**: If the server asks for a new sign-in after the connection returns, waiting facts MUST stay on the device until the same account signs in again, and MUST be sent then.
- **FR-022**: If the server refuses a fact for good, the device MUST remove it and tell the person once, in plain words, that an entry could not be saved.
- **FR-023**: If the device cannot keep the kept week or a fact (storage full or blocked), practice MUST still work; the product MUST NOT nag with a connection, and when a fact cannot be kept offline the screen MUST say, in plain words, that an entry could not be kept on this device and what to do (free space or reconnect before closing the page).
- **FR-024**: Offline practice MUST be the same for Free and Pro accounts, with no limit, price or upgrade prompt. Device-only tools MUST follow the tier the server last gave the device: not unlock what a Free account does not have, nor take away what it has.
- **FR-025**: The feature MUST NOT send any new kind of data to the server, MUST NOT keep audio, emails, photos or other people's data in the kept week, MUST show all user text in the kept plan as plain text (Principle IV), and MUST NOT change usage measurement.
- **FR-026**: The feature MUST NOT include editing plans or exercises offline, browsing the gallery offline, or keeping videos or audio on the device.
- **FR-027**: The offline practice screen, the "plan from" line, the offline notice's link and the sign-out warning MUST meet Principle V: full keyboard operation with visible focus, accessible names, polite announcement of state changes, 44-point targets, 320 to 1920 points wide, and all texts from the text catalog in Portuguese and English with no hard-coded strings.
- **FR-028**: The line, the notice's link and the sign-out warning, and their states, MUST be documented in the design system in the same change (Principle VIII).
- **FR-030**: The practice address (`/practice`, also the installed app's start address) MUST open the offline practice under FR-003. Every other address, including the public start page, MUST follow FR-014.
- **FR-031**: When today's session was already started on this device (blocks completed, time elapsed, not finished), opening practice offline the same day MUST resume it with the same state as reopening it online, from the day state last known to the device (the server's state at the last refresh, plus this device's own facts made since).
- **FR-032**: Every kind of fact the online practice screen queues (including withdrawing a logged tempo) MUST be queued the same way offline; this feature MUST NOT add a fact kind.
- **FR-033**: The end-of-session summary of an offline session MUST follow spec 062 (streak from the last streak the device received, plus the session just finished, or the "appears when the connection returns" text). The device's last streak is account data removed on sign-out under FR-017.
- **FR-029**: Opening today's practice from the kept plan MUST show the blocks within 3 seconds of the screen opening on a mid-range phone with no connection, and starting a block's timer MUST NOT wait on any network request.

### Key Entities *(include if feature involves data)*

- **Kept week**: the device's copy of one account's current week: its days, planned blocks, the exercise content each block needs, the addresses of videos and linked audio, the tier last given, and the moment the server last confirmed it. One per account on the device; replaced on each refresh; removed on sign-out.
- **Pending fact**: a block completed, a tempo logged, a session finished or a day's state, made on the device, with its own identity, the day it was made and its order; kept until the server confirms it. Belongs to one account.
- **Account on the device**: the link between a signed-in person and the data kept on this device, deciding who may use the kept week and the waiting facts.
- **Offline notice**: the existing screen shown for every screen that needs a connection; gains a way back to practice when there is a kept plan for today.
- **Plan-from line**: a short line on the offline practice screen saying when the kept plan was last confirmed.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user who used Fretmonk with a connection earlier in the week sees today's blocks and can start a block's timer in under 3 seconds after opening the practice screen with no connection, on a mid-range phone.
- **SC-002**: Every tool the brief lists (timer, metronome, speed trainer, tuner, Note Reader, recorder, instructions, tablature, fretboard, chord diagrams) works in a full offline session of 30 minutes, with the metronome keeping the same timing accuracy as online (within 5 ms per click).
- **SC-003**: In 100% of tested reconnections, every block completed, tempo logged and session finished offline appears in Progress on the day it was practiced, exactly once, including when the sending is repeated or run from two windows.
- **SC-004**: No fact is lost or duplicated across a page reload, a closed browser and a reconnection (zero lost, zero duplicated in the test matrix of reload, close, second window and dropped reply).
- **SC-005**: When the plan was changed on another device, 100% of the offline session's facts are accepted on the day they were practiced, and the newer plan is shown within 5 seconds of the connection returning, when no block is running.
- **SC-006**: After sign-out, nothing of the account remains on the device except the recorder's takes, and in a test with a second person signing in on the same device none of the first person's plan or facts is visible to them.
- **SC-007**: A user with waiting facts is always warned before signing out, with the number of entries, and 0 entries are removed before they confirm.
- **SC-008**: The "how recent" line, the videos-and-audio notices and the notice's "Back to today's practice" meet the accessibility rules in both languages from 320 to 1920 points, and in 100% of tested offline openings with no kept plan the user sees the existing offline notice with no link to practice.
- **SC-009**: A running session is never interrupted by the connection returning: in tests, a timer, metronome, tuner or recorder running when the connection returns keeps running without a reload.

## Assumptions

- The product's existing behavior stays as delivered: a session already open survives losing the connection (spec 012), the pending form and the waiting tag are as in spec 012, the daily session and "today" are as in specs 005 and 006, the recorder's takes follow spec 044, and the account menu is as in spec 063. This feature extends them to a session that opens without a connection.
- The practice screen's content for a block is fully known from the account's plan and exercises, so the week can be copied to the device in advance; videos and audio are external and are not part of it.
- The 5-second wait before opening from the kept plan is an assumed default; the plan may adjust it by measurement without changing the specification's intent.
- The week is the one the product already uses for the weekly plan; the kept week covers only that one, so a device last online the previous week has no plan for today.
- Facts sent after a long offline stretch are accepted by the server whatever the age, since the day they belong to is carried with them; the server's rules about the plan's version do not reject them.
- The server accepts the same fact more than once without creating a second entry (the existing idempotent handling of practice facts, Principle I); the plan checks that this holds for every kind of fact this feature queues.
- A person who clears the browser's data loses the kept week and waiting facts; the product cannot prevent that.
- Spec 064's installed app needs nothing different: it opens the same practice screen, and with this feature a launch from the icon with no connection opens today's practice.
- Supported devices and browsers are the ones the product already supports; where a browser cannot keep data on the device, the product behaves as it does today.
