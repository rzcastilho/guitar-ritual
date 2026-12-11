# Feature Specification: Usage Metrics for the Team

**Feature Branch**: `feature/029-usage-metrics`

**Created**: 2026-12-11

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/004-progress/003-usage-metrics.md (usage-metrics)"

## Clarifications

### Session 2026-12-11

Sources: constitution v1.4.2, breakdown `004-progress/003-usage-metrics.md`, product spec (§ 5 M-1 to M-4, INT-7, INT-8, NFR-3.6, NFR-4.5, NFR-4.6, NFR-7.1, NFR-8.2, FR-1.11, P-5, Q-1, Q-14, architecture § 4) and delivered features 012 (copy plan), 027/028 (Progress weeks). **Derived** = settled by a source; **Default** = conventional choice made here. Nothing needed escalation.

- Q: How does the team read the signals, given the team has no screens in the product? → A: **Derived** (P-5, Q-1, NFR-3.6, NFR-7.1, breakdown scope "no metric screens for users") **+ Default.** Through the existing Team access, which uses its own Team identity and explicit authorization, separate from user accounts (the same access already used to load template content and ready-made plans). The feature adds a read-only request that returns the four signals as aggregate figures. Requests without a valid, unrevoked Team identity are refused exactly like other Team requests, and a signed-in user's own session grants nothing. No screen is added for users or for the team. Reading signals changes nothing, so it is not an INT-7 operation and writes no operations-log entry.
- Q: What exactly does an event hold? → A: **Derived** (INT-8, NFR-4.6, FR-002) **+ Default.** Exactly three facts: the user's internal account identifier (never email, name, photo or provider identifier), the event type, and a calendar date with no time of day. Event types in this feature: `account_created`, `session_completed`, `tempo_logged`, `plan_copied`. The event date is: for `session_completed`, the completed session's own date (the user's local practice date, the same date the Progress screen uses); for every other type, the UTC date on which the action was saved on the server. No plan, exercise, block or session identifier, tempo value, note, name, title or free text is stored in an event.
- Q: How are duplicates avoided when an action is retried or a queued fact is resent? → A: **Derived** (constitution Principle I: queued facts resent without duplicating; 012 request-id rule) **+ Default.** An event is emitted only when the underlying record is newly created (a new account, a newly stored completed session, a newly stored tempo-log entry, a newly created plan copy). A resent fact, a repeated request id or a replayed request that creates nothing new emits nothing. Each completed session therefore yields exactly one `session_completed` event however many times it is sent.
- Q: What happens when measurement is slow or failing? → A: **Derived** (architecture § 4: "measurement never delays a user action"; constitution stack: background jobs retry measurement events until confirmed) **+ Default.** Recording happens after and outside the user's action. If writing an event fails, it is retried in the background until it succeeds; the user's action has already completed and never waits, never shows an error or warning, and never rolls back because of measurement. Only if the measurement step cannot even be scheduled may that single event be lost, and that loss is never surfaced to the user. An event that is retried later keeps the date determined at the time of the action.
- Q: How is consent handled? → A: **Derived** (INT-8 "consent in accordance with the privacy policy", NFR-8.2, the sign-in screen's agreement sentence "By signing in, you agree to the Terms of use and the Privacy policy") **+ Default.** Agreeing to the privacy policy at sign-in is the consent basis; every account is therefore measured, and there is no separate opt-in or opt-out control (none is added here). Withdrawing consent is done by deleting the account (FR-1.11, NFR-4.5), after which US3 applies. The privacy policy text (Portuguese and English catalogs) MUST gain a sentence saying that the product records, for each account, only the type and date of account creation, completed sessions, logged tempos and copied plans to measure product use, never the content of exercises, notes or plans, and that deleting the account removes the link between those records and the person.
- Q: What does "no longer identify them" mean after account deletion? → A: **Derived** (US3 scenario 2: aggregate counts remain valid; NFR-4.5) **+ Default.** Events are anonymized, not deleted: in one step, all of the deleted user's events have their account identifier replaced by a newly generated random identifier that is the same for all of that person's events and is stored nowhere else (no mapping is kept). Event types and dates are unchanged, so growth, consistency and retention figures for past periods stay exactly as they were. Account deletion itself (FR-1.11) is not built yet; this feature provides the anonymization step as part of the account-erasure path so that any removal of an account runs it, and it is tested by removing an account directly.
- Q: Where does tempo progress come from, given events carry no tempo values? → A: **Derived** (INT-8 / FR-002 restrict events to identifier, type and date; the tempo log is durable server data, constitution Principle II). Tempo progress (M-2) is computed from the users' existing tempo-log entries and each exercise's target tempo, not from events. Only the aggregate figures leave the computation; no exercise name, user or tempo entry is exposed.
- Q: How exactly is tempo progress calculated? → A: **Default** (literal reading of M-2 "change between the first and the last clean tempo, relative to the target"). For each pair of (user, exercise) with at least two non-deleted tempo-log entries and a target tempo greater than zero: progress = (last BPM − first BPM) ÷ target BPM × 100, in percent of the target, where first and last are the earliest and latest entries by logged time. Pairs with one entry, or whose exercise has no target, are excluded. The team sees, over all qualifying pairs: the number of pairs, the mean and the median progress (rounded to one decimal place). Progress may be negative. With no qualifying pair, the figures are empty.
- Q: How is consistency calculated and over what period? → A: **Derived** (M-1, Progress screen weeks Monday to Sunday) **+ Default.** For each Monday-to-Sunday week (by event date): consistency = number of `session_completed` events in the week ÷ number of distinct identifiers with at least one such event that week, rounded to two decimal places, shown with both counts. The team sees the last 12 weeks including the current partial week, newest first. A week with no completed sessions shows zero sessions, zero active users and an empty ratio.
- Q: What is a sign-up cohort and how is retention calculated? → A: **Derived** (M-3) **+ Default.** A cohort is the set of accounts whose `account_created` date falls in the same calendar month. For each member, the retention window is days 30 to 37 after the sign-up date inclusive (sign-up date = day 0). A member counts in the denominator only once their window has fully elapsed (day 37 is before today in UTC); a member counts as retained if they have at least one `session_completed` event dated within their window. Each cohort shows: month, cohort size, matured members, retained members and retention = retained ÷ matured × 100 in percent, one decimal place. The team sees the last 12 sign-up months, newest first; a cohort with no matured members shows an empty retention. Anonymized events (after account deletion) keep counting under their random identifier.
- Q: How is growth reported? → A: **Derived** (M-4) **+ Default.** The number of `account_created` events per calendar month (UTC date), for the last 12 months including the current partial month, newest first; months with no accounts show zero.
- Q: Are signals updated in real time? → A: **Default.** Signals are computed from stored events when the team requests them, so an event is reflected as soon as it is stored; SC-006 (within one minute of the session being stored on the server, when measurement is healthy) holds.
- Q: What about activity that happened before this feature ships? → A: **Default** (metrics are meaningless without history; the source records hold the needed dates). A one-time backfill creates events from existing data, with the same rules as live events: `account_created` from each existing account's creation date, `session_completed` from each stored completed session's date, `tempo_logged` from each stored tempo-log entry's UTC logged date (including soft-deleted entries, since the action happened), and `plan_copied` from each plan whose recorded origin is a ready-made plan, dated by its creation date. Running the backfill twice creates no duplicates.
- Q: Does a later deletion of a tempo entry, session or plan change past events? → A: **Default.** No. Events record that the action happened on that date; editing or deleting the user's own data later does not remove or change them. Only account deletion changes events (anonymization).
- Q: Can the team re-identify a person from small groups? → A: **Default.** Signal responses carry only counts, ratios and dates (weeks, months); they never carry identifiers (real or random), names, emails, exercise names, plan titles or tempo entries.
- Q: What about "plan published" and "report sent"? → A: **Derived** (breakdown, INT-8). Out of scope here; the event type set MUST be extendable by adding new types, without changing or migrating existing events.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Usage events are recorded without affecting practice (Priority: P1)

When a person creates an account, completes a session, logs a clean tempo or copies a plan, the product records a minimal usage event: who (the internal account identifier), what kind of event, and the date. Nothing about the content of exercises, notes or plans is recorded. Recording happens in the background and never delays or breaks what the user is doing.

**Why this priority**: Every metric depends on these events existing. Without them nothing can be measured, and getting the "never block practice" guarantee wrong would harm the core product.

**Independent Test**: Complete a session as a signed-in user and verify one "session completed" event exists with only the user identifier, event type and date. Then make the measurement unavailable, complete another session, and verify it completes normally with no wait and no error, and that its event is stored once measurement recovers.

**Acceptance Scenarios**:

1. **Given** a signed-in user, **When** they complete a session, **Then** exactly one `session_completed` event is recorded with their identifier and the session's date, and that week's consistency figure reflects it.
2. **Given** a new person, **When** their account is created on first sign-in, **Then** one `account_created` event is recorded with their identifier and the UTC date; signing in again later records nothing.
3. **Given** a user logs a clean tempo or copies a ready-made plan, **When** the action succeeds, **Then** one `tempo_logged` or `plan_copied` event is recorded respectively; a refused or failed action records nothing.
4. **Given** measurement is failing, **When** the user completes a session, **Then** the session is stored with the same speed and no error or warning is shown, and the event is stored later by background retry with the session's date.
5. **Given** a completed-session fact is resent (offline queue replay) or a copy request is repeated with the same request id, **When** the server processes it again, **Then** no additional event is recorded.
6. **Given** any recorded event, **When** it is inspected, **Then** it holds only identifier, type and date, and contains no exercise names, notes, plan content, tempo values, email or display name.

---

### User Story 2 - The team follows four signals without querying raw data (Priority: P2)

The product team, using its own Team identity, requests the four signals derived from the data: consistency (completed sessions per active user per week), tempo progress (change between first and last clean tempo per exercise, relative to the target), retention (share of users who complete at least one session between day 30 and day 37 after sign-up) and growth (new accounts per month). Retention is shown per monthly sign-up cohort, with no names, emails or content.

**Why this priority**: This delivers the product team's goal, but only works once events are flowing.

**Independent Test**: With a known set of events and tempo entries spanning several weeks and sign-up months, request the signals with a valid Team identity and compare each figure with hand-calculated values; request them without one and verify refusal.

**Acceptance Scenarios**:

1. **Given** users have completed sessions during a week, **When** the team requests consistency, **Then** each of the last 12 Monday-to-Sunday weeks shows sessions, active users and sessions ÷ active users (two decimals).
2. **Given** a user with entries of 60 and then 90 BPM on an exercise with target 120, **When** the team requests tempo progress, **Then** that pair contributes 25.0% and the response shows pair count, mean and median over all qualifying pairs.
3. **Given** a monthly sign-up cohort, **When** the team requests retention, **Then** it shows cohort size, matured members, retained members and retained ÷ matured as a percent, with no identifiers, names, emails or content.
4. **Given** accounts created over several months, **When** the team requests growth, **Then** account counts per calendar month for the last 12 months are shown, including zeros.
5. **Given** a request with no Team identity, an invalid one, a revoked one, or only a user's signed-in session, **When** it asks for signals, **Then** it is refused and no figures are returned.

---

### User Story 3 - Deleting an account removes identification from events (Priority: P3)

When a user's account is removed, their usage events no longer identify them, in line with the privacy policy, while aggregate figures stay unchanged.

**Why this priority**: Required for privacy compliance, but affects only users who delete accounts.

**Independent Test**: Create events for a user, remove the account, and verify no remaining event carries their identifier, while the signals return the same figures as before.

**Acceptance Scenarios**:

1. **Given** a user with recorded events, **When** their account is removed, **Then** no remaining event carries their account identifier; their events carry one shared random identifier that is stored nowhere else.
2. **Given** a removed account, **When** the team requests the signals, **Then** growth, consistency and retention figures equal those computed before the removal.

---

### Edge Cases

- Measurement is slow or failing during an action: the action finishes normally; the event is retried in the background and stored later with the action's date. It may be lost only if it could not even be scheduled, and that is never shown to the user.
- The same action is retried, resent from the offline queue or submitted twice: only newly created records emit an event, so a completed session is counted once.
- A user has not yet reached day 37 after sign-up: they are not in that cohort's matured count or retention until their window has fully elapsed.
- A cohort has zero matured members, or a week has zero active users: the ratio shows as empty, never as an error or a division by zero; counts show zero.
- An exercise has only one clean tempo for a user, or no target tempo: that pair is excluded from tempo progress.
- Tempo goes down between first and last entry: progress is negative and is included.
- A user later deletes a tempo entry, session or plan: past events are unchanged.
- Consent: agreeing to the privacy policy at sign-in is the basis; withdrawing consent means deleting the account, which anonymizes the events.
- Existing data before this feature: backfilled once into events; repeated backfill creates no duplicates.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: System MUST record a usage event for account created, session completed, tempo logged and plan copied, emitted only when the underlying record is newly created.
- **FR-002**: Each event MUST contain only the internal account identifier, the event type and a calendar date (no time of day), with the date rules in Clarifications.
- **FR-003**: System MUST NOT record exercise content, names, notes, plan content or titles, tempo values, other record identifiers, email, display name, photo or provider identifier in events.
- **FR-004**: Recording MUST happen after and outside the user's action and MUST NOT delay, block, roll back or surface errors in any user action; a failed write MUST be retried in the background until stored.
- **FR-005**: System MUST provide consistency per Monday-to-Sunday week for the last 12 weeks: sessions, active users and sessions ÷ active users (two decimals; empty when zero active users).
- **FR-006**: System MUST provide tempo progress computed from non-deleted tempo-log entries: per (user, exercise) pair with ≥ 2 entries and target > 0, (last − first) ÷ target × 100; reported as pair count, mean and median (one decimal).
- **FR-007**: System MUST provide retention per calendar-month sign-up cohort for the last 12 months: cohort size, matured members (day 37 elapsed), retained members (≥ 1 completed session on days 30 to 37 inclusive) and retained ÷ matured as a percent (one decimal; empty when none matured).
- **FR-008**: System MUST provide growth: new accounts per calendar month for the last 12 months, including months with zero.
- **FR-009**: Signal responses MUST contain only counts, ratios and periods; never identifiers, names, emails or content.
- **FR-010**: Signals MUST be available only through the Team access with a valid Team identity (NFR-3.6); all other requests MUST be refused. No screen is added.
- **FR-011**: Consent MUST follow the privacy policy accepted at sign-in; the privacy policy text in both languages MUST describe the measurement as stated in Clarifications. No consent control is added.
- **FR-012**: When an account is removed, all its events MUST have their identifier replaced, in one step, by a single new random identifier with no stored mapping; types and dates MUST stay unchanged.
- **FR-013**: The event type set MUST allow "plan published" and "report sent" to be added later without changing existing events.
- **FR-014**: A one-time, repeatable-without-duplicates backfill MUST create events from existing accounts, completed sessions, tempo-log entries and copied plans, following the same rules.
- **FR-015**: Numeric targets for the signals and metric screens for end users are out of scope.

### Key Entities

- **Usage event**: A record of one action: internal account identifier (or, after account removal, a random identifier), event type (`account_created`, `session_completed`, `tempo_logged`, `plan_copied`; later plan published, report sent) and calendar date. Holds no content.
- **Sign-up cohort**: The accounts whose `account_created` date falls in the same calendar month, used for retention.
- **Signal**: A derived aggregate figure (consistency, tempo progress, retention, growth) computed on request and returned to the team.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: With measurement failing, 100% of user actions complete with no added wait and no visible error.
- **SC-002**: 100% of recorded events contain only identifier, event type and date.
- **SC-003**: The team can read all four signals with a Team identity, without querying raw data.
- **SC-004**: Signals computed from a known sample of events and tempo entries match hand-calculated values exactly.
- **SC-005**: After account removal, 0 remaining events carry the person's account identifier, and signal figures are unchanged.
- **SC-006**: With measurement healthy, a completed session is reflected in that week's consistency figure within one minute of being stored on the server.

## Assumptions

- The team is a small set of internal people with Team identities; signals are not shown to end users.
- "Active user" means an identifier with at least one completed session in the week.
- "Clean tempo" means a non-deleted tempo-log entry; "target" means the exercise's target tempo.
- Consent is given by accepting the privacy policy at sign-in; no new consent screen is introduced.
- Account deletion (FR-1.11) is not built yet; the anonymization step runs on any account removal and is ready for it.
- Numeric targets for the signals are decided separately (open question Q-14).
- Plan published and report sent events arrive with those features.
