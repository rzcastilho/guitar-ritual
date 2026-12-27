# Feature Specification: Feature-use signals for the team

**Feature Branch**: `feature/058-feature-use-signals`

**Created**: 2026-12-27

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/009-pro-groundwork/003-feature-use-signals.md (id 003, feature-use-signals)"

## Clarifications

### Session 2026-12-27

Sources: the breakdown brief `009-pro-groundwork/003-feature-use-signals.md` (read from the main checkout; it is not on this branch), `docs/feature-map-and-pro-split.md` (§ Order of work before charging), spec 029 (usage metrics: the four existing events and four signals), spec 044 FR-007 (no recorder event), spec 052 FR-019 (the speed trainer sends no fact), spec 057 (account tiers, the Pro candidates), and the constitution 1.8.0 (principles I practice never stalls, II durable data on the server, IV privacy, V bilingual, VI agnostic specs). The session is non-interactive, so no question was put to a person; none met the materiality test, and every item below is **derived** from a source or an **assumed default**. A clarify review pass (same day) checked the spec against the code and added the date window, the `older_history` boundary, the media triggers, account ownership of queued events, the separation from the four signals and the rounding rule, and corrected the account-deletion statement (deletion now exists, spec 036).

- Q: Is superseding spec 044 FR-007 and spec 052 FR-019 acceptable? → A (derived from the brief, which states the rule change as part of the feature): **yes, and only in one respect.** Those two rules stay in force for everything except the bare fact that the feature was used: the recorder still stores recordings on the device only, never sends audio or recording data, and never includes them in plan copies; the speed trainer still runs entirely on the device with no server round trip per tempo change and still never logs a tempo or sends a tempo value. What changes is that "no event / no fact is sent" becomes "one feature-use event (account, feature, date) is sent". The wording of 044 FR-007 and 052 FR-019 is not edited; this spec records the exception, and `analyze` MUST treat the two as compatible with it. The brief lists this as an open question for the operator; the operator's request to implement the brief is taken as the confirmation, and the answer is recorded here so it can be reversed in one place.
- Q: Which features are measured, and exactly what counts as "used"? → A (derived from the brief, with assumed defaults for the trigger of each): nine features, each with a stable English name. One event is recorded the first time, on a given day, that the account does the following:
  1. `speed_trainer` — starts a speed-trainer run.
  2. `note_reader` — starts Note Reader.
  3. `recorder` — starts a recording (starting is enough; a take discarded afterwards still counts as use).
  4. `backing_audio` — plays an exercise's backing audio.
  5. `speed_control` — plays a video clip or backing audio at a speed other than normal, below or above.
  6. `tab_variation_switching` — switches the tablature shown to another variation of the same exercise.
  7. `fretboard_editing` — makes a change in the editor of a fretboard region or a manual drawing (adding, moving, changing or removing; opening the editor without changing anything does not count, and viewing is never counted).
  8. `multiple_active_plans` — starts a session that is made from more than one active plan.
  9. `older_history` — views a week in the progress history that is older than the last 4 weeks.
  The set of features is a closed list of those nine names; adding a tenth later MUST NOT change or migrate any existing event.
- Q: What does an event hold? → A (derived from the brief): exactly three facts: the internal account identifier, the feature name, and a calendar date with no time of day. Never audio, recordings, notes, tempos, speeds, names, titles, the identifier of any exercise, plan, clip or variation, or any other content.
- Q: Which date does an event carry? → A (assumed default, consistent with spec 029's `session_completed`): the user's local calendar date at the moment of use (the same practice date the progress screen uses). An event that is queued on the device and sent hours or days later keeps the date of the use, not the date it arrives.
- Q: What is "at most one per account, feature and day", and where is it enforced? → A (derived from the brief and constitution principle I, resend without duplicating): once per (account, feature, date). The device does not queue a second event for the same feature and day, and the server MUST also ignore a repeated one, so a resend, a replay, a second device or a second tab never creates a duplicate. Five speed-trainer runs on one day produce one event. A use after local midnight is a new day and produces a new event.
- Q: Are events recorded for every account, whatever its tier? → A (derived from the brief and spec 057): yes. Use is measured per account, not per tier; today every account is on Pro. No event is recorded for visitors who are not signed in, and the account on an event is always the signed-in account the server knows, never an identifier carried by the request.
- Q: What does the person see when an event is recorded, queued, retried or lost? → A (derived from the brief, "the user sees nothing and loses nothing", and spec 029): nothing. No message, indicator, pending mark, wait or disabled control. The usage event is a measurement signal, not a practice fact such as a completed block or a logged tempo, so the "shown as pending" rule of principle I that applies to practice facts is not applied to it.
- Q: What happens offline, and what if the event cannot be sent or stored? → A (derived from the brief and principle I): the use happens fully (the feature works offline exactly as before). The event is kept on the device and sent after the connection returns, once, in the order it can be, with its original date. If it cannot be kept or sent (storage full, server refusing, server down), it is retried while it can be and otherwise dropped silently; at no point is a user action delayed, refused, rolled back or accompanied by a message. Losing a measurement event in a rare failure is acceptable; losing or blocking the user's practice is not.
- Q: What are the new metrics and who reads them? → A (derived from the brief and spec 029): through the same protected Team access that returns the four existing signals, using the same Team identity and refusal rules; a signed-in user's own session grants nothing. The answer gains, for each of the nine features and each of the last 12 weeks, two figures: the number of accounts that used the feature that week, and the share of the accounts active that week that this number represents. The four existing signals and their answers are unchanged. No screen is added for the team or for users.
- Q: What is a "week", and which 12? → A (derived from spec 029): Monday to Sunday by event date, the last 12 weeks including the current partial week, newest first, the same as the consistency signal.
- Q: What is "active that week" for the share? → A (assumed default): an account that, that week, either completed at least one session or has at least one feature-use event. The union (rather than "completed a session" alone, as in spec 029's consistency) keeps the share between 0 and 100 percent, because someone can use a feature in a week in which they did not complete a session. Share = accounts that used the feature ÷ accounts active that week × 100, one decimal place. The active-account count of the week is returned with the figures so the share can be checked.
- Q: What does a week with no use, or no activity, show? → A (derived from the brief, "it shows zero, not a missing value"): every feature appears in every one of the 12 weeks, always. A week in which nobody used the recorder shows 0 accounts and 0.0% (when at least one account was active). Only when no account at all was active that week is the share shown as empty rather than as a division by zero, and the count is still 0.
- Q: What happens to events when an account is deleted? → A (derived from the brief and spec 029 FR-012): the existing account-removal step that replaces the account identifier in the account's events by one new random identifier, stored nowhere else, applies to the new events as well, in the same single step. Types (here, features) and dates stay unchanged, so past figures do not change. Account deletion exists (spec 036): deleting an account already anonymizes its usage events; the new events MUST be covered by that same step, so deleting an account through the existing account-deletion screen anonymizes them with no extra action.
- Q: Which dates are "plausible dates of use" (FR-008, the wrong-clock edge case)? → A (assumed default, modeled on the date window the product already applies to practice facts, which accepts the server's UTC date ± 1 day, widened backwards because a measurement event may legitimately wait offline for days): an event is accepted only if its date is no later than the server's UTC date plus 1 day and no earlier than the server's UTC date minus 30 days. Anything outside is ignored silently and the device drops it. Testable: on server UTC date D, dates D+1, D and D−30 are stored; D+2 and D−31 are ignored.
- Q: What exactly is "a week older than the last 4 weeks" for `older_history`? → A (derived from spec 057, Free keeps "the last 4 weeks of history" (`history_weeks: 4`), and from spec 029's convention that "the last N weeks" include the current partial week): the last 4 weeks are the current Monday-to-Sunday week (in the time zone the progress screen uses, spec 028) and the 3 weeks before it. Viewing the 4th previous week or any earlier week records `older_history`; viewing the current week or the 1st to 3rd previous week records nothing. A later Free history limit MUST use the same boundary.
- Q: When exactly do the media-related triggers fire? → A (assumed default, "use" means the feature actually ran): `backing_audio` when playback of an exercise's backing audio starts; `speed_control` when a clip or backing audio is playing at a speed other than normal (starting playback at such a speed, or changing to such a speed while playing; choosing a speed while paused counts only once playback starts); `tab_variation_switching` when the user switches from the variation shown to another one, on any screen that shows tablature variations (the variation shown first on opening never counts). Each still produces at most one event per account, feature and day.
- Q: Whose account does a queued event belong to if the device changes account? → A (assumed default, required by FR-005): a queued event belongs to the account that was signed in when the use happened. It is sent only while that same account is signed in; it is never sent under another account. When the account signs out or is deleted on that device, its queued events are discarded with the account's other device data.
- Q: Do the new events change the four existing signals? → A (derived from the brief, "the four existing signals are unchanged"): no. Feature-use events are a separate kind of event from `account_created`, `session_completed`, `tempo_logged` and `plan_copied`; consistency, tempo progress, retention and growth ignore them, so every existing figure is identical before and after this feature.
- Q: How is the share rounded? → A (assumed default, same as spec 029's one-decimal percentages): rounded half up to one decimal place (e.g. 1 of 3 → 33.3%, 2 of 3 → 66.7%).
- Q: Is past use backfilled? → A (assumed default): no. Before this feature there is no record of use to derive events from, and inventing it from other data would be guessing. Weeks before the feature ships show zero for every feature, and the first weeks after it ships are partial; this is stated to the team in the answer by returning the same zero values, never by omitting weeks.
- Q: What does the privacy page say? → A (derived from the brief and spec 029 FR-011): the privacy page, in Portuguese and in English, gains plain-words text listing the new events: for each account, the product records, once per day and per feature, that the account used one of the named features (the nine are listed by their names in the user's language) and the date, to learn which features people use; it records no audio, notes, tempos or any content; audio never leaves the device; and deleting the account removes the link between those records and the person. The earlier sentence about the four events stays and is not contradicted. Consent stays as in spec 029: agreeing to the privacy policy at sign-in; no new control, no opt-out added here.
- Q: Are the dashboard, third-party analytics, anonymous tracking or per-user reports part of this? → A (derived from the brief's scope boundary): no. Not here, and nothing in this feature may be used to read one person's behavior.
- Q: Does a refusal or limit change anything? → A (derived from spec 057): no. Events record use, never decide what an account may do. Locks and billing belong to later features.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Using an advanced feature records one anonymous fact per day (Priority: P1)

A signed-in guitarist uses one of the advanced features. The product quietly records that this account used this feature on this day, and nothing else. Using it again the same day adds nothing. Using a different feature adds one for that feature. The person sees no change at all.

**Why this priority**: Every feature-use figure depends on these events existing and holding nothing but account, feature and date. Without them the team cannot decide what to charge for.

**Independent Test**: As a signed-in user, run the speed trainer five times on one day and verify exactly one `speed_trainer` event exists for that account and date, holding only the account, the feature name and the date. Then use Note Reader and verify one `note_reader` event exists. Repeat on the next day and verify one new event per feature.

**Acceptance Scenarios**:

1. **Given** a signed-in user, **When** they run the speed trainer five times in one day, **Then** exactly one `speed_trainer` event exists for that account and day.
2. **Given** a signed-in user, **When** they do each of the nine uses listed in the Clarifications on one day, **Then** one event exists per feature for that account and day, nine in all, each with only account, feature and date.
3. **Given** a user who used the recorder yesterday, **When** they use it again today, **Then** a second event exists with today's date.
4. **Given** a user opens Note Reader, the recorder or the editor of a fretboard region and does not start or change anything, **When** the day ends, **Then** no event exists for the unused action; **and** viewing regions, CAGED shapes or drawings records nothing.
5. **Given** two devices or tabs signed in to the same account, **When** both use the same feature on the same day, **Then** one event exists.
6. **Given** any recorded event, **When** it is inspected, **Then** it holds only account, feature name and date, and no audio, note, tempo, speed, name, title or identifier of any exercise, plan, clip or variation.
7. **Given** a person who is not signed in, **When** they use any feature they can reach, **Then** nothing is recorded.

---

### User Story 2 - Practice is unaffected offline and when recording fails (Priority: P1)

A guitarist practices with no connection, or while the measurement is failing. Everything works as before. The usage fact is sent when the connection returns, once, with the date it happened. If it cannot be recorded at all, the person never knows and loses nothing.

**Why this priority**: The product exists so people practice. A measurement that slows, blocks or alarms a user would harm the core product (constitution principle I), so this guarantee is as important as the events themselves.

**Independent Test**: Go offline, use Note Reader and the speed trainer, and verify both work exactly as before with no message. Reconnect and verify one event for each feature is stored, with the day of use, with no duplicates even if the reconnection happens twice. Then make recording fail on the server, use the recorder, and verify nothing visible changes and nothing is stored.

**Acceptance Scenarios**:

1. **Given** no connection, **When** the user uses Note Reader, **Then** it works as before, no message appears, and the event waits on the device.
2. **Given** a waiting event, **When** the connection returns, **Then** the event is sent once and stored once with the date of use, even if it is sent again or the page is reloaded before confirmation.
3. **Given** the event is used on one day and the connection returns two days later, **When** it is stored, **Then** its date is the day of use.
4. **Given** recording an event fails (server error or refusal), **When** the user uses a feature, **Then** no message, wait, disabled control or lost data appears, and the feature behaves as if nothing failed.
5. **Given** the same fact is received twice for the same account, feature and date, **When** the second arrives, **Then** nothing is added.
6. **Given** an unknown feature name or a date that is not a plausible date of use, **When** it is received, **Then** it is ignored without error shown to anyone.

---

### User Story 3 - The team reads, per feature and week, how many accounts used it (Priority: P2)

The product team, with its own Team identity, asks for the protected metrics and now gets, for each of the nine features and each of the last 12 weeks, how many accounts used it and what share of that week's active accounts that is. A week in which nobody used a feature shows zero. The four existing signals are unchanged.

**Why this priority**: This is what the team needs to decide what to charge for, but it only works once the events flow.

**Independent Test**: With a known set of events and completed sessions over several weeks, request the metrics with a valid Team identity and compare every figure with hand-calculated values, including a week with no recorder use; request them without a Team identity and verify refusal.

**Acceptance Scenarios**:

1. **Given** 4 accounts used the speed trainer in a week in which 20 accounts were active, **When** the team asks, **Then** that feature and week show 4 accounts and 20.0%.
2. **Given** a week in which nobody used the recorder but accounts were active, **When** the team asks, **Then** the recorder shows 0 accounts and 0.0% for that week, not a missing entry.
3. **Given** the team asks, **When** the answer is read, **Then** it holds nine features by 12 weeks, newest week first, every cell present.
4. **Given** a week with no active account, **When** the team asks, **Then** the count is 0 and the share is empty, with no error.
5. **Given** an account used a feature in a week without completing any session, **When** the team asks, **Then** it counts as active that week and the share does not exceed 100%.
6. **Given** a request with no Team identity, an invalid or revoked one, or only a user's signed-in session, **When** it asks, **Then** it is refused and no figures are returned.
7. **Given** the answer, **When** it is inspected, **Then** it holds only counts, shares and weeks, never an identifier (real or random), name, email or content, and the four existing signals are the same as before.

---

### User Story 4 - The privacy page says what is recorded, and deleting an account unlinks it (Priority: P2)

A person reads the privacy page, in Portuguese or English, and finds in plain words that the product records which advanced features an account used and on which day, and nothing about content, and that audio never leaves the device. A person who deletes their account has their events cut loose from them.

**Why this priority**: Required for honest privacy practice and the same rule as the existing events, but it affects reading and deletion rather than the main flow.

**Independent Test**: Open the privacy page in both languages and verify the nine features and the date are listed in plain words and the audio statement is present. Remove an account that has feature-use events and verify no remaining event carries their identifier and the team's figures for past weeks are unchanged.

**Acceptance Scenarios**:

1. **Given** the privacy page in Portuguese, **When** read, **Then** it lists the nine features by name, says only the account, the feature and the date are recorded, at most once per day, and says audio never leaves the device.
2. **Given** the privacy page in English, **When** read, **Then** it says the same, in English.
3. **Given** an account with feature-use events, **When** it is removed, **Then** no remaining event carries its identifier; its events carry one shared random identifier that is stored nowhere else.
4. **Given** a removed account, **When** the team asks, **Then** the figures for past weeks equal those before the removal.

---

### Edge Cases

- A user crosses local midnight while a feature is running: the use that started before midnight carries the earlier date; a further start after midnight carries the new date.
- Many uses in a burst (e.g. switching tablature variations twenty times): one event, and the device does not accumulate a queue of duplicates.
- A user uses the recorder, then discards the take: the event still counts, because the fact of use is what is measured.
- A user is on a plan with one active plan, or has two active plans but starts no session that day: no `multiple_active_plans` event.
- A user's clock is wrong by days: an event dated more than 1 day after, or more than 30 days before, the server's UTC date is ignored (see Clarifications).
- An event queued offline under one account while another account later signs in on the same device: never sent under the other account; discarded when the first account signs out.
- Viewing the 3rd previous week of progress: no `older_history` event; viewing the 4th previous week: one.
- The device has no room to keep the queued event: the event is dropped silently.
- The device is offline for days: queued events keep their dates and are sent in order when the connection returns.
- A feature the account's tier does not include (not applicable today, everyone is on Pro): use is recorded only if the feature was actually used.
- The server receives a feature name that is not one of the nine: ignored.
- Events recorded for an account that is later removed: anonymized in the same single step as the existing four event types.
- A week before the feature shipped: every feature shows zero in that week.
- Reading the metrics changes nothing and writes nothing.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: System MUST record a feature-use event for each of nine features: speed trainer, Note Reader, recorder, backing audio, clip or audio speed other than normal, tablature variation switching, fretboard region or manual drawing editing, session made from more than one active plan, and viewing a progress week older than the last 4 weeks, with the triggers in the Clarifications.
- **FR-002**: Each event MUST hold only the internal account identifier, the feature name and a calendar date with no time of day. It MUST NOT hold audio, recordings, notes, tempos, speeds, names, titles, the identifier of any exercise, plan, clip or variation, or any other content.
- **FR-003**: There MUST be at most one event per account, feature and day. The device MUST NOT queue a repeat for the same feature and day, and the server MUST ignore a repeat, however it arrives.
- **FR-004**: The date of an event MUST be the user's local calendar date at the moment of use, including when the event is sent later.
- **FR-005**: The account of an event MUST be the signed-in account known to the server. No event MUST be recorded for a person who is not signed in, and no request MUST be able to record an event for another account.
- **FR-006**: Recording MUST NOT delay, block, refuse, roll back or add a message, indicator or disabled state to any user action, and MUST NOT make any feature depend on the connection or on the server.
- **FR-007**: When there is no connection, the event MUST be kept on the device and sent after reconnection, once, with its date of use. A failure to keep or send an event MUST be silent for the user and MUST NOT lose or alter any user data.
- **FR-008**: The server MUST ignore, without showing an error to the user, an event whose feature is not one of the nine or whose date is more than 1 day after or more than 30 days before the server's UTC date.
- **FR-009**: The team's protected metrics MUST return, for each of the nine features and each of the last 12 weeks (Monday to Sunday, including the current partial week, newest first), the number of accounts that used the feature that week and their share of the accounts active that week (percent, rounded half up to one decimal place) together with the active-account count.
- **FR-010**: An account MUST count as active in a week if it completed at least one session or has at least one feature-use event that week, so the share is never above 100%.
- **FR-011**: Every feature MUST appear in every one of the 12 weeks. A week with no use MUST show 0 accounts and 0.0%; only a week with no active account MUST show an empty share, with the count at 0. No cell MUST be missing.
- **FR-012**: The metrics MUST be available only through the Team access with a valid Team identity; every other request MUST be refused. They MUST contain only counts, shares and weeks. The four existing signals MUST be unchanged and MUST NOT count feature-use events.
- **FR-013**: When an account is removed (including through the existing account-deletion screen), its feature-use events MUST be anonymized in the same single step and by the same rule as the existing events (a new random identifier, shared by all of the person's events, stored nowhere else), with features and dates unchanged.
- **FR-014**: The privacy page, in Portuguese and English, MUST list the new events in plain words as set out in the Clarifications, and MUST state that audio never leaves the device.
- **FR-015**: The recorder MUST keep storing recordings on the device only, and the speed trainer MUST keep running entirely on the device without logging a tempo; the only new fact sent for them is the event of FR-002. Specs 044 FR-007 and 052 FR-019 are superseded only to that extent.
- **FR-016**: The set of features MUST be extendable by adding a name, without changing or migrating any existing event.
- **FR-017**: This feature MUST NOT add a dashboard, a third-party analytics service, tracking of visitors who are not signed in, or any per-user report, and no figure it produces MUST allow reading one person's use.
- **FR-018**: A queued event MUST be sent only under the account that was signed in when the use happened, and MUST be discarded when that account signs out or is deleted on the device.

### Key Entities

- **Feature-use event**: A record that an account used a feature on a day. Holds the internal account identifier (a random one after the account is removed), the feature name (one of nine) and a calendar date. Holds no content. At most one per account, feature and day.
- **Feature**: One of nine named advanced features whose use is measured. Closed list, extendable. `older_history` uses the "last 4 weeks" boundary of the Clarifications (current week plus the 3 before it).
- **Weekly feature figure**: For one feature and one week, the number of accounts that used it, the number of active accounts and the share, returned to the team on request. Derived, not stored.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A guitarist who uses a feature any number of times in one day produces exactly one event for it, in 100% of cases checked, including across two devices.
- **SC-002**: 100% of stored events hold only account, feature name and date.
- **SC-003**: With no connection or with recording failing, 100% of feature uses complete with the same behavior, speed and messages as before, and no user data is lost.
- **SC-004**: An event created offline is stored exactly once, with the day of use, after reconnection, in 100% of cases checked, including when sent twice.
- **SC-005**: The team can read, for any of the nine features and any of the last 12 weeks, the number of accounts and the share of active accounts, without querying raw data, and all 108 figures are present in every answer, zero when nobody used the feature.
- **SC-006**: Figures computed from a known sample of events and sessions match hand-calculated values exactly.
- **SC-007**: After an account is removed, 0 remaining events carry its identifier and the figures for past weeks are unchanged.
- **SC-008**: The privacy page lists all nine features and the audio statement in both languages.
- **SC-009**: With recording healthy, a feature use is reflected in the current week's figure within one minute of the device being online.

## Assumptions

- The team is a small set of people with Team identities; the metrics are never shown to end users.
- Every account is on Pro today (spec 057); measuring use does not depend on the tier.
- Consent follows the privacy policy accepted at sign-in (spec 029); no consent control is added, and withdrawing it means deleting the account.
- The Team access, the removal step and the weekly calendar of spec 029 are reused; the four existing events and signals are not changed.
- The triggers in the Clarifications are the working definition of "used"; the team can tighten one later by amendment without changing existing events.
- Past use is not reconstructed: weeks before this feature ships show zero.
- Account deletion is built (spec 036) and already anonymizes the existing events in one step; the new events join that step.
- Numeric thresholds for deciding what to charge for are the team's decision and are out of scope.
