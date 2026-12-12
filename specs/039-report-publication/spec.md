# Feature Specification: Report a Publication

**Feature Branch**: `feature/039-report-publication`

**Created**: 2026-12-12

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/006-community-gallery/003-report-publication.md (id 003, report-publication)."

## Clarifications

### Session 2026-12-12

Derived from a source:

- Q: Who can report, and on what? → A: Any signed-in user can report any publication of another user that is in the gallery ("published"). The "Report" action is offered on the publication's gallery detail. It is not offered on the user's own publication, and not on team plans (ready-made plans), which are not user publications. Signed-out visitors are sent to sign-in. (Source: FR-17.1, EC-8.9, prompt scenarios.)
- Q: What does the reporter provide? → A: One reason from four: "inappropriate content", "copyright infringement", "broken or malicious link", "other" (required), and an optional free-text comment. The comment is limited in length, and the form tells the user how much is left. (Source: FR-17.2, DM-13.)
- Q: What does the reporter see after sending? → A: A confirmation that the report was received. The "Report" action then changes to "Report sent" (text, not color alone), is no longer actionable, and stays so on later visits. This is shown whether or not forwarding to the team has succeeded. (Source: FR-17.3, FR-17.5, EC-8.10, prompt scenarios.)
- Q: Can the same user report the same publication twice? → A: No. One report per user per publication, kept even after the publication is withdrawn, updated or republished. A second attempt, including a repeated or concurrent submission, creates nothing and shows the "Report sent" state. (Source: FR-17.5, DM-13.)
- Q: What is forwarded to the team, and how? → A: Each report is forwarded once, to an external team channel, with: the publication's title and address, the author, the reason, the comment, the reporter and the date. The reporter's identity is part of what the team receives. (Source: FR-17.4, INT-6.)
- Q: What if forwarding fails? → A: The report is already saved and confirmed to the reporter. It is marked as not yet forwarded and sent again automatically until the channel confirms receipt. A report is never lost and never forwarded twice after confirmation. (Source: NFR-2.5, INT-6, EC-8.10.)
- Q: When is the team alerted about a backlog? → A: When reports not yet forwarded build up beyond a threshold of count or age, the team is alerted through an operations path independent of the report channel itself. (Source: NFR-7.3.)
- Q: Who sees who reported? → A: The team only. The reporter's identity, the fact that a report exists and the number of reports are never shown to the author or to other users. (Source: NFR-4.7.)
- Q: What happens to the publication when it is reported? → A: Nothing visible: it stays in the gallery, in lists, search and copying, exactly as before, until the team decides outside the product. There is no automatic hiding after any number of reports. (Source: FR-17.8, A-16, Q-13 left as "no automatic hiding".)
- Q: Is there a limit on reports? → A: Yes, per user per period. A user over the limit is told to try again later, nothing is created, and the form keeps what they typed. (Source: NFR-3.7.)
- Q: What happens when the publication is withdrawn or changed while the user is reporting? → A: If it was withdrawn (by the author or the team) before the report is submitted, the user is told the plan is no longer available and no report is created. If the author updates it in the meantime, the report is accepted and refers to the publication, not to a specific version. (Source: EC-8.3.)

Assumed defaults (conventional, adjustable without data-model change):

- Report limit (NFR-3.7, same pattern as 037 publications and 012 copies): at most 10 accepted reports per user in any rolling 24-hour window. Refused attempts (limit, duplicate, own plan, unavailable plan, invalid form) never count. An 11th attempt is refused before anything is written, with a message stating that reports are limited and how long until the next report is allowed, rounded up to whole minutes, or to whole hours when it is 60 minutes or more, with correct plurals. The value is a single server-side setting. Test: 10 accepted reports, then an 11th on another publication is refused and the typed comment is still in the form.
- Comment: optional, plain text, up to 1,000 characters after trimming surrounding whitespace; a comment blank after trimming is stored as no comment. The form shows the remaining characters; over 1,000 the submission is refused with a field message and the text is kept.
- Where the action lives: "Report" is offered on the publication's gallery detail page only (the page a publication card opens), not on gallery cards and not on the exercise pages reached from the detail. Activating it opens a report form on that page with the four reasons (none preselected), the comment, "Send report" and "Cancel". Cancel or closing the form creates nothing and returns focus to the "Report" action. The form, its open/closed state and the confirmation follow the design system (Principle VIII); a component or variant the design system lacks is documented there by this feature.
- Confirmation: after a report is accepted, the form closes, a confirmation "Report received — the team will review this plan" (catalog text, both languages) is shown and announced to assistive technology, and the action is replaced by a non-interactive "Report sent" status. The same appears when a duplicate is detected (FR-005).
- What is recorded at report time: besides publication, reporter, reason, comment, submission date and forwarded flag (DM-13), the report keeps a stable report identifier and a copy of the publication's title, its gallery detail address and the author's display name as they are at report time, so the team sees what the reporter saw even if the author later updates the publication.
- Forwarded content (INT-6): report identifier; publication title and full gallery detail address; author display name and internal account identifier; reason (stable code and its English label); comment as plain text (or "none"); reporter display name and internal account identifier; submission date and time in UTC (ISO 8601). Email addresses are never forwarded (data minimization, NFR-7.2 and the 002 precedent); the team identifies people by account identifier through its restricted operations (006/004). Forwarded content is in English, the repository language; interface language does not affect it.
- Q-1 channel form (operations decision, not settled by any source; reversible because only this delivery step depends on it): the team channel is one configured HTTPS endpoint that receives each report as a structured message. Delivery counts as confirmed only when the endpoint answers with success; any other answer, timeout or connection error counts as a failure and the report stays not forwarded. The endpoint address is configuration, never shown to users, and can be changed without changing anything users see. Development and test builds use a simulated channel that can be made to succeed or fail. If production runs with no endpoint configured, reporting still works for users, reports accumulate as not forwarded, the missing configuration is logged at error level once at startup, and the backlog alert fires. Owners and response time remain operations decisions outside this feature (recorded in `docs/operations/`).
- Resending: delivery is attempted right after the report is stored, outside the reporter's request. Failed deliveries are retried with growing waits capped at 10 minutes between attempts, with no maximum number of attempts, and survive restarts. Pending reports are delivered oldest first where possible. Each report is marked forwarded once the channel confirms it and is never sent again after that.
- Backlog alert (NFR-7.3, same form as the 002 sign-in alert since the team channel itself may be the failing part): the backlog is checked at least once a minute. When 10 or more reports are not forwarded, or the oldest not-forwarded report was submitted more than 1 hour ago, the system emits one distinctly tagged, error-level operational event that the team's monitoring watches, carrying only the backlog count and the age of the oldest report (no comment, names or identifiers of people). No further alert is emitted until the backlog has dropped below both thresholds; it then re-arms. Count and age thresholds are configuration values. Test: 10 unforwarded reports produce exactly one alert; 9 reports all younger than 1 hour produce none; one report older than 1 hour produces one.
- Reporter's account deleted (036 erasure vs NFR-2.5 "no report is lost"): the report is kept but detached from the person: the link to the reporter and the reporter's name are removed, and if it is still not forwarded it is forwarded later with the reporter shown as "deleted account". Nothing that identifies the deleted person remains, and the report still reaches the team. A report already forwarded stays with the team.
- Author's account deleted: the author's publications are erased (036, EC-8.7), and the reports about them are erased with them, forwarded or not, since the content is no longer reachable and the report holds the author's name. The same applies when a publication record is erased for any other reason.
- Signed-out visitors: gallery pages already require sign-in, so a signed-out visitor opening a publication address is sent to sign-in, as elsewhere in the product; a report request without a session creates nothing.
- Reports on a publication in "withdrawn by author" or "withdrawn by team" state are refused as "plan no longer available" (FR-006); a publication republished by its author is the same publication (038), so an earlier reporter still sees "Report sent".

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Report an inappropriate publication (Priority: P1)

A signed-in user opens a publication by another author in the gallery and finds a link that looks malicious. They activate "Report", choose "broken or malicious link", optionally add a comment and send. They see a confirmation, and the action now reads "Report sent".

**Why this priority**: the gallery distributes third-party links without prior review; this is the only way users can alert the team.

**Independent Test**: As user B, open user A's published plan, report it with a reason and comment, and verify the confirmation, the "Report sent" state, that the report is stored with all its data, and that the publication is still in the gallery.

**Acceptance Scenarios**:

1. **Given** user B views user A's published plan, **When** B chooses "broken or malicious link", writes a comment and sends, **Then** B sees a confirmation and the action changes to "Report sent".
2. **Given** B has reported the plan, **When** B reloads or returns later, **Then** the action still reads "Report sent" and cannot be used again.
3. **Given** B submits without choosing a reason, **When** the form is sent, **Then** nothing is created and the form asks for a reason, keeping the comment.
4. **Given** B reports with no comment, **When** sent, **Then** the report is accepted.
5. **Given** a plan was reported, **When** anyone opens the gallery, **Then** it is still listed, searchable and copyable, with no mark that it was reported.
6. **Given** the author of the plan, **When** they look at their plan or its gallery detail, **Then** nothing shows that it was reported or by whom.

---

### User Story 2 - Reports always reach the team (Priority: P1)

Each report is forwarded to the team's external channel with the publication's title and address, author, reason, comment, reporter and date. If the channel is down, the reporter still gets the usual confirmation, and the report is resent automatically until the channel confirms it.

**Why this priority**: a report the team never receives is worthless, and the team has no screens in the product.

**Independent Test**: Submit a report with the channel available and check the delivered content; repeat with the channel failing, check the confirmation is the same, then restore the channel and check the report is delivered exactly once.

**Acceptance Scenarios**:

1. **Given** the channel is available, **When** a report is submitted, **Then** the team receives title, address, author, reason, comment, reporter and date, and the report is marked forwarded.
2. **Given** the channel is down, **When** a report is submitted, **Then** the reporter sees the same confirmation, and the report is stored as not forwarded.
3. **Given** unforwarded reports exist, **When** the channel recovers, **Then** each is delivered, in submission order where possible, and marked forwarded, with no duplicates.
4. **Given** forwarding keeps failing, **When** the backlog passes the threshold in count or age, **Then** the team is alerted.
5. **Given** the application restarts while reports are unforwarded, **When** it is running again, **Then** resending continues.

---

### User Story 3 - No repeat reports, no abuse, no self-reports (Priority: P2)

A user cannot report the same publication twice, cannot flood the team with reports, and is never offered "Report" on their own plan or on team plans.

**Why this priority**: it keeps the team channel useful and protects authors, but the core flow works without it.

**Independent Test**: Try a second report on the same publication, exceed the report limit, and open own and team plans; verify refusal or absence of the action.

**Acceptance Scenarios**:

1. **Given** B has already reported a publication, **When** B submits another report for it, including by repeating or double-sending the first, **Then** only one report exists and B sees "Report sent".
2. **Given** B reached the report limit, **When** B reports another publication, **Then** nothing is created, B is told to try again later, and the typed comment is kept.
3. **Given** A views their own publication in the gallery, **When** the page loads, **Then** "Report" is not offered, and a direct request to report it creates nothing.
4. **Given** a ready-made team plan, **When** a user views it, **Then** "Report" is not offered.
5. **Given** B is signed out, **When** B opens a publication, **Then** B is sent to sign-in before reporting.

---

### User Story 4 - Reporting something that just disappeared (Priority: P3)

A user opens the report form, and meanwhile the publication is withdrawn. On sending, they are told the plan is no longer available and nothing is stored.

**Why this priority**: it is an edge of normal operation, with a small effect.

**Independent Test**: Open the form, withdraw the publication, submit, and verify the message and that no report exists.

**Acceptance Scenarios**:

1. **Given** the report form is open, **When** the publication is withdrawn and the user submits, **Then** they see "plan no longer available" and no report is created.
2. **Given** the author updates the plan while the form is open, **When** the user submits, **Then** the report is accepted.

---

### Edge Cases

- Reporter's account is deleted: their reports are kept without any link to or name of the reporter; pending ones are still forwarded, with the reporter shown as "deleted account"; a report already delivered stays with the team.
- Author's account is deleted: their publications leave the gallery and the reports about them are erased.
- No channel configured in production: users report normally; reports stay not forwarded, the missing configuration is logged once at startup, and the backlog alert fires.
- User cancels the report form: nothing is created; the "Report" action stays available.
- Author withdraws the plan after a report: the report stays and is still forwarded.
- Same publication republished after withdrawal: an earlier reporter still sees "Report sent" and cannot report it again.
- Comment with special characters, links or markup: stored and forwarded as plain text, never interpreted.
- Comment over the length limit: refused with a message, text kept.
- Two submissions at the same moment by the same user for the same publication: one report.
- Channel confirms receipt but the confirmation is lost: the report may be resent, and the team may see a duplicate; the report carries a stable identifier so duplicates can be recognized.
- Channel slow rather than down: the reporter is not kept waiting; confirmation does not depend on forwarding.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: System MUST offer "Report" on the gallery detail of every "published" publication by another user, and MUST NOT offer it on the user's own publication or on team plans.
- **FR-002**: System MUST require a reason from "inappropriate content", "copyright infringement", "broken or malicious link" and "other", and MUST accept an optional comment up to the length limit.
- **FR-003**: System MUST confirm receipt to the reporter as soon as the report is stored, independently of forwarding.
- **FR-004**: System MUST change the action to "Report sent" for a user who reported a publication, persistently, and MUST NOT allow a second report by the same user on the same publication.
- **FR-005**: System MUST create exactly one report for repeated or concurrent submissions by the same user on the same publication.
- **FR-006**: System MUST refuse a report for a publication that is not "published" at submission, telling the user the plan is no longer available, and MUST create nothing.
- **FR-007**: System MUST refuse, without creating anything, a report on the user's own publication, whether or not the action was shown.
- **FR-008**: System MUST forward each report to the single configured team channel with: the report identifier; the publication title and full gallery detail address and the author display name as recorded at report time; the author and reporter account identifiers and reporter display name; the reason code and English label; the comment as plain text; and the submission date and time in UTC. It MUST NOT forward email addresses.
- **FR-009**: System MUST keep a report whose forwarding fails, mark it not forwarded, and resend it automatically, oldest first where possible, with growing waits capped at 10 minutes and no attempt limit, until the channel confirms receipt with a success answer, surviving restarts. Forwarding MUST NOT delay the reporter's confirmation.
- **FR-010**: System MUST NOT forward a report again once the channel has confirmed it.
- **FR-011**: System MUST check the not-forwarded backlog at least once a minute and emit exactly one distinctly tagged, error-level operational alert when 10 or more reports are not forwarded or the oldest was submitted more than 1 hour ago (both configurable), re-arming only after the backlog drops below both thresholds. The alert MUST carry only the count and the oldest age.
- **FR-012**: System MUST NOT reveal the reporter, the existence or the count of reports to the author or to other users on any screen or in any content the author can reach.
- **FR-013**: System MUST keep a reported publication in the gallery (list, search, filters, copying) until the team decides, with no automatic hiding.
- **FR-014**: System MUST allow at most 10 accepted reports per user in any rolling 24-hour window (one server-side setting; refused attempts do not count) and, when exceeded, create nothing, keep the typed comment and reason, and tell the user reports are limited and how long until the next is allowed (whole minutes, or whole hours at 60 minutes or more, with plurals).
- **FR-015**: System MUST validate and store the comment as plain text and MUST NOT interpret it as markup in any place it is shown or forwarded.
- **FR-016**: System MUST require sign-in to report, sending signed-out visitors to sign-in.
- **FR-017**: System MUST keep a report after the publication is withdrawn, updated or republished. When the reporter's account is deleted, it MUST keep the report without any link to or name of the reporter and still forward it if pending; when the publication is erased (including by the author's account deletion), it MUST erase the reports about it.
- **FR-019**: System MUST offer "Report" only on the publication's gallery detail page; activating it MUST open a form with the four reasons (none preselected), the comment with remaining characters, "Send report" and "Cancel". Cancel MUST create nothing and return focus to "Report".
- **FR-020**: System MUST keep accepting reports when no team channel is configured or the channel fails, log a missing channel configuration at error level once at startup, and leave such reports not forwarded so the backlog alert applies.
- **FR-018**: The report form and the "Report sent" state MUST be usable by keyboard and assistive technologies, and MUST convey state with text and not color alone, in both interface languages.

### Key Entities *(include if feature involves data)*

- **Report**: a user's alert about a publication. Has a stable identifier, the publication, the reporter (removed if the reporter's account is deleted), the reason, an optional comment (up to 1,000 characters), the submission date, whether it has been forwarded, and a copy of the publication title, detail address and author display name at report time. At most one per reporter per publication. Not visible to the author.
- **Publication**: the existing gallery publication (006/001, 006/002) that is reported. Gains no visible state from reports.
- **Team channel**: the external destination that receives forwarded reports: one configured HTTPS endpoint, outside the product's screens; a success answer confirms delivery. Simulated in development and test.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user can report a publication in under 30 seconds from opening its detail and sees the confirmation within 2 seconds of sending.
- **SC-002**: 100% of accepted reports reach the team channel eventually, with none lost when the channel is unavailable for up to 24 hours, and none delivered twice after confirmation.
- **SC-003**: With the channel available, 95% of reports reach the team within 1 minute of submission.
- **SC-004**: In 100% of tested cases, the reporter's identity and the existence of reports are absent from every screen and content reachable by the author.
- **SC-005**: Reporters see the same confirmation whether forwarding succeeds or fails in 100% of cases.
- **SC-006**: No user has more than one report per publication, including under concurrent submissions.
- **SC-007**: When a backlog passes the threshold, the team is alerted within 5 minutes.
- **SC-008**: A reported publication remains listed, searchable and copyable until the team acts in 100% of cases.

## Assumptions

- The gallery (006/001) and publication management (006/002) exist; this feature adds the report action to the gallery detail.
- How the team handles, decides on and withdraws reported publications is feature 006/004 and out of scope, as is automatic hiding after several reports (Q-13).
- The channel is one configured HTTPS endpoint (Clarifications, Q-1 default); which service sits behind it, its owners and response time (rest of Q-1) are operational decisions recorded in `docs/operations/`. Under the constitution, wave 006 does not go public until a production endpoint is configured and moderation (006/004) is ready; that is a release gate, not behavior of this feature.
- Users are signed in to use the gallery, as in the rest of the product.
- Defaults for the report limit, comment length and backlog threshold are listed in the Clarifications and may be tuned without changing behavior.
- Reports about publications are not offered to the team plans, which the team curates itself.
