# Feature Specification: Navigable skeleton

**Feature Branch**: `feature/001-skeleton`

**Created**: 2026-12-07

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/001-mvp/001-skeleton.md (id 001, skeleton)."

## Clarifications

### Session 2026-12-07

Resolutions by the clarify reviewer. "Derived" items cite their source; "Default" items are assumed conventional choices, recorded so `plan`, `tasks` and `analyze` can verify them.

- Q: What does the sign-in screen contain in this slice, given that Google sign-in is out of scope? → A: **Default.** The introduction, the terms link and the privacy link only. No sign-in button, disabled button or other non-working control is shown; 002-google-sign-in adds the "Sign in with Google" action and the FR-1.2 account-data statement. Rationale: the breakdown's scope boundary excludes sign-in, and a control that does nothing would violate the "failure messages say what to do" spirit of Principle I and confuse assistive-technology users.
- Q: How is the internal frame reached without sign-in? → A: **Default.** Each destination has its own fixed address (one for Plan, one for Practice, one for Exercises) that opens directly without authentication in this slice; the sign-in screen does not link to the frame. 002-google-sign-in places these addresses behind sign-in (FR-1.3/FR-1.4 of the product spec). The frame shows no account menu and no user data.
- Q: How does the main menu behave on narrow screens? → A: **Default.** The three destinations stay visible as a single row (or stacked list) at every width from 320 to 1920 points, each target at least 44×44 points; no collapsed "hamburger" menu in this slice. The current destination is marked by a non-color visual cue (e.g. weight/underline/indicator) in addition to color, and announced to assistive technology as the current page.
- Q: What exactly does "opening the product without a connection" show, given a web page cannot be served with no connection on a device's first-ever visit? → A: **Default.** After at least one successful visit, the device keeps only a minimal offline notice (no product content, no screens — offline use stays out of scope, product spec § 4.2 and EC-5.4). Opening any product address with no connection then shows that notice instead of the browser's error page. The notice says, from the catalog in Portuguese, what happened (the product cannot open without internet) and what to do (check the connection and try again), with a "try again" action; no error codes (Principle I). A first-ever visit with no connection is outside the product's control and exempt. Testable: visit once online, go offline, reload any product address → notice is shown.
- Q: What happens when the connection drops after a page has loaded? → A: **Derived** from EC-5.2 and NFR-5.9. A visible offline indicator appears, is announced to assistive technology, and disappears when the connection returns; the content already on screen remains readable. There are no changes to keep pending in this slice.
- Q: What does the health check report and to whom? → A: **Default.** A fixed, documented address, reachable over the encrypted connection without sign-in, that answers with a success status and the body "up" only when the application is serving requests **and** its database accepts a query; otherwise it answers with a failure status (and "down") within 5 seconds. It exposes no version, configuration, secrets or personal data. It is machine-facing, so it is not an interface string and is exempt from the text catalog.
- Q: Which errors count as "errors that block a user action", and what is logged? → A: **Default** (refines NFR-7.2). Any request or live-screen interaction that ends in an unhandled server error. Each log entry records: timestamp, a request/correlation identifier, the screen or route and action attempted, the error kind and stack trace, and request parameters with sensitive values filtered; plus the user identifier when one exists (never in this slice). It MUST NOT record name, email, photo, IP address, cookies or session tokens. The user sees a generic catalog message ("something went wrong, try again") with a way back to the start and no error codes (Principle I).
- Q: Backup scope, frequency, retention and what "tested restore" means? → A: **Default** (refines NFR-2.6). The whole product database is backed up at least once every 24 hours, and at least the last 7 daily backups are retained. A documented restore procedure exists in the repository; it is executed at least once before this feature is accepted, restoring a backup into a clean, empty environment and verifying the restored data matches the source; the date and outcome are recorded in the repository. The procedure MUST also be runnable against the local development database so it is verifiable by automation. (This slice has no user data yet; the mechanism is what is delivered.)
- Q: How is "all communication encrypted" verified? → A: **Default** (NFR-3.1). Every product address, including the health check and the terms and privacy pages, is served only over an encrypted connection; an unencrypted request is redirected permanently to the encrypted address of the same path, and responses instruct browsers to use only the encrypted connection on later visits.
- Q: What happens on an unknown address? → A: **Default.** A "page not found" screen from the catalog, with a "not found" status and a link back to the sign-in screen; it follows the same accessibility and width rules as every other screen.
- Q: What do the terms and privacy placeholder pages contain? → A: **Derived** from the breakdown open question (Q-2) and NFR-8.2. Each is a public page with a title and a short Portuguese text from the catalog that states it is a provisional version to be replaced before the product opens to users, plus a link back to the sign-in screen. Replacing them later requires only changing catalog/content text.
- Q: Which Portuguese, and how does "Portuguese only for now" fit Principle V (PT and EN)? → A: **Derived** from the breakdown (EN arrives in wave 005, 005-account-and-languages/001-english-interface) and Principle V/NFR-6.3. Only Brazilian Portuguese (pt-BR) texts are shipped and every page declares Brazilian Portuguese as its language. The catalog mechanism MUST already support plurals and interpolated values, on both the server-rendered screens and any client-side text (including the offline notice and the offline indicator), so adding English requires only supplying texts.
- Q: Which accessibility thresholds apply beyond the four named? → A: **Derived** from NFR-5 and Principle V. Text contrast ≥ 4.5:1; large text, focus indicators and essential graphic elements ≥ 3:1; targets ≥ 44×44 points (CSS pixels); keyboard focus order follows reading order; every screen has a distinct page title from the catalog; the frame offers a "skip to content" link as the first focusable element; no information depends on color alone; text up to 40% longer than the Portuguese texts fits without truncation or overlap (NFR-6.5). With reduced motion requested, transitions and animations are disabled (no non-essential motion).
- Q: Are the 2-second load and 99.5% availability targets acceptance gates? → A: **Derived** from the breakdown open question and NFR preamble (Q-15 unconfirmed). Page load is measured: the sign-in screen and each placeholder screen MUST become usable within 2 seconds in an automated check against a production-mode build; the result is recorded. Availability (99.5% per month) is an operational target tracked after go-live, not a pre-merge gate.
- Q: Which widths are verified? → A: **Derived** from NFR-5.6. Every screen of this feature is checked at 320, 768 and 1920 points wide with no horizontal page scrolling, no cut-off and no overlapping content.
- Q: Where is the skeleton deployed, and who performs the go-live? → A: **Operator decision (round 1, option A): provider-neutral.** No hosting provider, domain or cloud credentials are chosen or committed by this feature. The feature delivers, in the repository: (a) a production release artifact — a container image buildable from the repository by an automated command, which starts the application in production mode against a relational database given only environment configuration; (b) documented production configuration (every required environment variable, with no secrets committed); (c) the encryption behavior of FR-006 implemented in the application (redirect to the encrypted address and the browser instruction), working whether or not encryption is terminated in front of the application; (d) the backup/restore runbook of FR-008, with restore verified by automation against a local database; (e) a go-live runbook describing how to deploy the artifact to one application node with a managed relational database, how to enable the encrypted connection, and how to enable daily backups meeting FR-008 (managed-database backups or the repository's provider-neutral scheduled dump). All pre-merge automated checks run against a production-mode build locally/in CI. **Amended 2026-12-07 (operator decision):** the first public deploy is not part of this feature and does not gate its merge; it is a manual item outside the autonomous backlog, performed later by following the go-live runbook and recorded in the go-live log. Rationale: keeps vendor choice and spending with the owner and keeps every requirement of this feature verifiable by automation.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Open the product and read what it is (Priority: P1)

A visitor opens the product address in a desktop, tablet or phone browser and sees the sign-in screen with a short introduction: "the place where guitarists organize what to study, practice with everything they need on one screen, and see whether they are improving". The screen has working links to the terms of use and the privacy policy, reachable before any sign-in. The product is free and is served only over an encrypted connection.

**Why this priority**: Without a reachable, understandable entry point nothing else in the product can be delivered or tested; this is the technical starting point of the MVP.

**Independent Test**: Open the product address (production-mode build) in a browser at 320, 768 and 1920 points wide and confirm the introduction, the terms link and the privacy link are visible and open their pages.

**Acceptance Scenarios**:

1. **Given** a visitor who has never signed in, **When** they open the product address, **Then** the sign-in screen shows the product introduction and links to the terms of use and the privacy policy.
2. **Given** the sign-in screen, **When** the visitor follows the terms link or the privacy link, **Then** the corresponding page opens without requiring sign-in.
3. **Given** a 320-point-wide phone, **When** the sign-in screen is opened, **Then** no content is cut off or overlapping and no horizontal scrolling is needed.
4. **Given** any address of the product reached over an unencrypted connection, **When** it is requested, **Then** it is permanently redirected to the encrypted address of the same path and no content is served unencrypted.

---

### User Story 2 - Navigate the frame of the internal screens (Priority: P2)

Behind the sign-in screen sits the frame of the internal screens: a main menu with the destinations Plan, Practice and Exercises. Each destination leads to a placeholder screen, and the menu highlights the current destination. (Gallery and Progress arrive in later waves; sign-in itself is delivered by the next feature, so this frame is reachable for verification without any user data.)

**Why this priority**: It establishes the navigation structure every later feature plugs into.

**Independent Test**: Open the internal frame, activate each of the three menu destinations and confirm the placeholder appears and the active destination is highlighted.

**Acceptance Scenarios**:

1. **Given** the internal frame, **When** the user views the main menu, **Then** it lists exactly Plan, Practice and Exercises.
2. **Given** the main menu, **When** the user selects a destination, **Then** its placeholder screen is shown and that destination is highlighted as current.
3. **Given** the user is on one destination, **When** they select another, **Then** the highlight moves to the new destination only.
4. **Given** a 320-point phone, **When** the frame is shown, **Then** the menu and placeholder remain fully usable with nothing cut off or overlapping.

---

### User Story 3 - Keyboard-only and accessible use (Priority: P2)

A user who navigates only with the keyboard reaches the terms and privacy links on the sign-in screen and every menu destination in the frame, always seeing where the focus is. The baseline accessibility rules apply to every screen: visible focus, keyboard operation, minimum 4.5:1 contrast, 44-point touch targets, and respect for the reduced-motion preference.

**Why this priority**: The constitution makes accessibility a rule from the first screen, since retrofitting costs rework on every screen delivered.

**Independent Test**: Using only the keyboard, tab from the top of the sign-in screen to the terms and privacy links and activate them; repeat for the menu destinations.

**Acceptance Scenarios**:

1. **Given** the sign-in screen, **When** the user presses the keyboard navigation key repeatedly, **Then** focus reaches the terms link and the privacy link, each visibly indicated, and each can be activated from the keyboard.
2. **Given** the internal frame, **When** the user navigates by keyboard, **Then** every menu destination is reachable and activatable, with an accessible name and the current destination announced as current.
3. **Given** any screen, **When** text and interactive elements are measured, **Then** text contrast is at least 4.5:1 and interactive targets are at least 44 points.
4. **Given** a user whose system requests reduced motion, **When** screens change or elements animate, **Then** non-essential motion is removed or minimized.

---

### User Story 4 - Clear message when offline (Priority: P3)

Someone opens the product with no connection. Instead of a blank or broken page, a message says the product cannot open without internet. Offline use is out of scope.

**Why this priority**: It is a defined edge case (opening without a connection) but affects few visitors.

**Independent Test**: Disable the network, open the product, and read the message.

**Acceptance Scenarios**:

1. **Given** a device that has opened the product at least once and now has no connection, **When** the user opens any product address, **Then** a notice explains that it cannot open without internet and to check the connection and try again, with a "try again" action.
2. **Given** a loaded screen, **When** the connection drops, **Then** an offline indicator appears and is announced, the content stays readable, and the indicator disappears when the connection returns.

---

### User Story 5 - Team can verify the product is healthy and recoverable (Priority: P3)

The team can query a health check that answers the product is up. User data is backed up daily, and the restore procedure is tested. Errors that block a user action are logged with enough context to reproduce them and with no personal data beyond the user identifier.

**Why this priority**: Operational foundation for the MVP; invisible to end users but required before real data arrives.

**Independent Test**: Query the health check; trigger a blocking error and inspect the log entry; run the documented restore from a backup into a clean environment.

**Acceptance Scenarios**:

1. **Given** the product is running, **When** the team queries the health check, **Then** it answers that the product is up.
2. **Given** an error that blocks a user action, **When** it occurs, **Then** a log entry records what was attempted and the circumstances needed to reproduce it, and contains no personal data other than the user identifier (or none when no user is identified).
3. **Given** the daily backup of user data, **When** the restore procedure is run in a clean environment, **Then** the data is recovered and the outcome is recorded.

---

### User Story 6 - Interface text comes from a catalog (Priority: P3)

Every interface string, including accessible names, messages and link labels, comes from a text catalog containing Portuguese only for now. Adding another language later requires only supplying texts.

**Why this priority**: Doing it from the first screen avoids rework; no visible change for users today.

**Independent Test**: Inspect every screen for text not sourced from the catalog; replace a catalog entry and confirm the screen shows the new text without any other change.

**Acceptance Scenarios**:

1. **Given** any screen of this feature, **When** its text is reviewed, **Then** every visible and accessible string is sourced from the catalog and shown in Portuguese.
2. **Given** a catalog entry is changed, **When** the screen is reloaded, **Then** the changed text appears with no other change.

---

### Edge Cases

- Opening the product with no connection: a message says it cannot open without internet.
- 320-point phone: sign-in screen and frame show nothing cut off or overlapping; 1920-point desktop remains usable.
- Visitor requests an unknown address: a clear "page not found" message with a way back to the start, from the catalog (FR-017).
- Terms and privacy texts do not exist yet (Q-2): placeholder versions are published, clearly marked as provisional.
- Connection drops after the page has loaded: the screen indicates it is offline and already loaded content stays readable (FR-018).
- First-ever visit with no connection: nothing the product can serve; the browser's own error is shown (exempt from FR-011).
- Database unreachable: the health check answers "down"; a screen that fails shows the generic catalog error message (FR-009).
- Reduced-motion preference is on: no non-essential animation plays.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The product MUST be ready to be published at a public address and free to use, working in desktop, tablet and phone browsers from 320 to 1920 points wide (verified at 320, 768 and 1920 with no horizontal page scrolling). Deployment is provider-neutral (Clarifications, operator decision): the repository MUST contain a container image buildable by an automated command, documented production configuration with no committed secrets, and a go-live runbook (one application node + managed relational database, encrypted connection, daily backups per FR-008). Performing the public deploy is out of scope for this feature.
- **FR-002**: Opening the address MUST show the sign-in screen with the introduction "the place where guitarists organize what to study, practice with everything they need on one screen, and see whether they are improving" (in Portuguese, from the catalog).
- **FR-003**: The sign-in screen MUST have working links to the terms of use and the privacy policy, reachable before first sign-in; placeholder texts MUST be published and marked provisional until the real texts exist. Each page has a title, a provisional notice and a link back to the sign-in screen. In this slice the sign-in screen MUST NOT show a sign-in button or any other control that does not work.
- **FR-004**: The internal frame MUST provide a main menu with exactly the destinations Plan, Practice and Exercises, each leading to a placeholder screen at its own fixed address that opens without sign-in in this slice. The three destinations MUST stay visible at every width from 320 to 1920 points (no collapsed menu), and the frame MUST offer a "skip to content" link as its first focusable element.
- **FR-005**: The main menu MUST highlight the current destination, and the highlight MUST not depend on color alone and MUST be announced to assistive technology.
- **FR-006**: All communication MUST be encrypted: every address (including the health check, terms and privacy pages) is served only over an encrypted connection; an unencrypted request MUST be permanently redirected to the encrypted address of the same path, and responses MUST tell browsers to use only the encrypted connection on later visits. This behavior MUST be implemented in the application itself (provider-neutral) and MUST work when encryption is terminated in front of the application.
- **FR-007**: A health check at a fixed, documented address MUST be queryable without sign-in and answer with a success status and "up" only when the application serves requests and its database accepts a query; otherwise it MUST answer with a failure status and "down" within 5 seconds. It MUST NOT expose version, configuration, secrets or personal data, and it is exempt from the text catalog (machine-facing).
- **FR-008**: The product database MUST be able to be backed up at least once every 24 hours, keeping at least the last 7 daily backups. A restore procedure MUST be documented in the repository, runnable against the local development database, and executed at least once into a clean, empty environment before acceptance, verifying the restored data matches the source; date and outcome MUST be recorded in the repository. The go-live runbook MUST state how daily backups meeting this requirement are enabled in production (managed-database backups or a provider-neutral scheduled dump shipped in the repository); enabling them is part of the manual go-live.
- **FR-009**: Every request or live-screen interaction that ends in an unhandled server error MUST be logged with timestamp, request/correlation identifier, screen or route and action attempted, error kind and stack trace, and request parameters with sensitive values filtered, plus the user identifier when one exists. Log entries MUST NOT include name, email, photo, IP address, cookies or session tokens. The user MUST see a generic catalog message ("something went wrong, try again") with a way back to the start and no error codes.
- **FR-010**: Every interface string (visible text, accessible names, page titles, messages, including client-side texts such as the offline notice and indicator) MUST come from a text catalog containing Brazilian Portuguese (pt-BR) only for now, with support for plurals and interpolated values; every page MUST declare pt-BR as its language; adding a language MUST require only supplying texts.
- **FR-011**: After at least one successful visit, opening any product address without a connection MUST show a minimal offline notice (instead of the browser's error page) saying the product cannot open without internet and to check the connection and try again, with a "try again" action. Only this notice is kept on the device; no product content or screens work offline. A first-ever visit with no connection is exempt.
- **FR-012**: Every screen MUST show visible focus and be fully operable by keyboard in an order that follows reading order, including reaching the terms and privacy links and every menu destination; every screen MUST have a distinct page title from the catalog.
- **FR-013**: Text MUST have at least 4.5:1 contrast; large text, focus indicators and essential graphic elements at least 3:1; interactive targets MUST be at least 44×44 points; no information MUST depend on color alone; texts up to 40% longer than the Portuguese texts MUST fit without truncation or overlap.
- **FR-014**: Screens MUST respect the reduced-motion preference: when it is on, transitions and animations are disabled.
- **FR-015**: At 320 points wide, no screen of this feature MAY have content cut off or overlapping.
- **FR-016**: This feature MUST NOT include Google sign-in or any user data; those belong to the next feature (001-mvp/002-google-sign-in).
- **FR-017**: An unknown address MUST show a "page not found" screen from the catalog, with a not-found status and a link back to the sign-in screen.
- **FR-018**: When the connection drops after a page has loaded, a visible offline indicator MUST appear and be announced to assistive technology, already loaded content MUST remain readable, and the indicator MUST disappear when the connection returns.

### Key Entities

- **Text catalog entry**: a named interface string with its Portuguese text; the unit a future language supplies.
- **Menu destination**: one of Plan, Practice, Exercises, with a name and a placeholder screen; Gallery and Progress are added in later waves.
- **Blocking-error log entry**: records the failed action, circumstances to reproduce and, if known, the user identifier; no other personal data.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A visitor can open the product address, read the introduction and open both the terms and privacy pages in under 30 seconds, without signing in.
- **SC-002**: The sign-in screen and internal frame show no cut-off or overlapping content at 320, 768 and 1920 points wide.
- **SC-003**: With keyboard only, 100% of links and menu destinations on these screens are reachable and activatable with visible focus.
- **SC-004**: 100% of text on these screens meets 4.5:1 contrast and 100% of interactive targets are at least 44 points.
- **SC-005**: The health check answers "up" on every query while the product and its database are running, and "down" with a failure status within 5 seconds when the database is unreachable.
- **SC-006**: A restore from the most recent daily backup into a clean environment succeeds and is documented before this feature is accepted.
- **SC-007**: 100% of interface strings are sourced from the catalog; no hard-coded text is found in review.
- **SC-008**: After one successful visit, opened with no connection, the product shows the "cannot open without internet" notice instead of a blank or broken page.
- **SC-009**: The sign-in screen and each placeholder screen become usable within 2 seconds in an automated check against a production-mode build, and the result is recorded. Availability of 99.5% per month is an operational target tracked after go-live, not a pre-merge gate (both are unconfirmed proposals, Q-15).

## Assumptions

- The performance and availability targets in SC-009 are proposals pending confirmation (Q-15) and may be adjusted by amendment.
- The terms of use and privacy policy texts do not exist yet (Q-2); provisional placeholders are published and replaced later.
- Because sign-in is delivered by the next feature, the internal frame is reachable at its own addresses without authentication in this slice, carries no user data and no account menu; the sign-in screen does not link to it.
- Brazilian Portuguese is the only language shipped now; English follows in wave 005 by supplying texts.
- Offline use is out of scope; only a message is shown when opening without a connection.
- Hosting provider, domain and spending are the owner's choice; the pipeline has no hosting credentials. The feature ships a provider-neutral container image and runbooks; the first public deploy is a manual item outside this feature (operator decision, amended 2026-12-07).
- Scale target is the constitution's: one node, up to one thousand users and one hundred concurrent.
