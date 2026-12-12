# Feature Specification: Export my data

**Feature Branch**: `feature/035-export-data`

**Created**: 2026-12-12

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/005-account-and-languages/002-export-data.md (id 002, export-data)."

## Clarifications

### Session 2026-12-12 (clarify reviewer)

Sources: constitution v1.5.0 (`.specify/memory/constitution.md`), the breakdown prompt
`specs/autonomous/breakdown/005-account-and-languages/002-export-data.md`, the product
specification (`specs/autonomous/guitar-ritual/`, NFR-4, NFR-8.1, Q-11, G-6) and the existing
data the product stores. Items marked **[default]** are assumed conventional defaults; items
marked **[derived]** cite their source.

- Q: Which file format? → A: **[default]** One JSON document, UTF-8 encoded, indented for
  reading (2 spaces), with English, self-describing keys. JSON is the conventional format for
  personal-data copies (opens in any browser or text editor, preserves the nesting of plans →
  blocks and exercises → clips/audio/tablature). Keys and coded values (categories, tunings,
  tools, audio kind) are stable English codes regardless of the interface language; user-written
  text is reproduced verbatim. File name: `fretmonk-data-YYYY-MM-DD.json` (date of generation,
  UTC). (FR-004, FR-018)
- Q: How is the file structured? → A: **[default]** Top level holds `format_version` (integer,
  starts at `1`), `generated_at` (ISO 8601 UTC timestamp) and five sections that are always
  present: `account` (object), `exercises`, `plans`, `tempo_log`, `sessions` (arrays, `[]` when
  empty). All timestamps are ISO 8601 in UTC; dates are `YYYY-MM-DD`. (FR-010, FR-019)
- Q: What does "account data" include? → A: **[derived + default]** Name, email, photo and
  language (breakdown prompt), plus the account's stored preferences (theme and the session-end
  animation setting) and the account creation date, because the breakdown asks for "everything
  the product keeps about them" and these are stored per account. The photo is exported as the
  address the product stores, not as embedded image data. The sign-in provider name (`google`) is
  included; the provider's internal account identifier is not (it is a technical key, not
  information the user gave or sees). (FR-005)
- Q: What does each exercise include? → A: **[derived]** Every exercise the user owns, including
  their own copies of team templates and gallery content: name, category, default duration,
  default start and target tempo, instructions, tuning, tablature (time signature, number of
  measures, and every note with string, position, fret, muted flag and technique), fretboard
  configuration, every video clip in order (name, video address, start and end seconds, loop) and
  every audio link in order (name, address, kind, start and end seconds, loop), plus creation and
  last-change timestamps and, for copies, the origin title and author as shown in the product.
  Team templates the user has not copied are not the user's data and are not exported. (FR-006)
- Q: What does each plan include? → A: **[derived]** Every plan the user owns (active or not):
  name, whether it is the active plan, origin (own or gallery copy, with origin title and author
  as shown in the product), creation timestamp, and its blocks grouped by weekday in order, each
  with weekday, position, exercise (name plus a reference to the exercise in `exercises` when the
  user owns it), duration, start and target tempo, tools and notes. (FR-007)
- Q: What does the tempo log and session history include? → A: **[derived + default]** Every
  tempo log entry the user has not deleted (exercise name, tempo in BPM, logged-at timestamp) and
  every completed session (date, weekday, minutes, number of blocks, plan name). Tempo entries the
  user deleted are excluded, because the product treats them as removed. (FR-008)
- Q: What stored records are deliberately excluded? → A: **[default]** Besides Recorder
  recordings (constitution Principle IV, breakdown prompt), the file excludes internal technical
  records that are not information the user created or sees: sign-in session tokens (security
  secrets), the undo journal of plan edits, aggregate usage-measurement events, and the
  in-progress state of the current practice day (it becomes a completed session when finished).
  The export screen lists what is included and states the recordings exclusion. (FR-009, FR-020)
- Q: How is gallery attribution handled given "no other users' data"? → A: **[derived]** The
  origin title and author name the product already shows the user on their copy (today always
  the Fretmonk team) are part of the user's own data and are exported. No other user's email,
  account identifier, plans, history or private data is ever included (constitution Principle
  IV). (FR-016)
- Q: How is the file delivered? → A: **[default]** Generated on request while the user waits,
  and downloaded directly by the browser in the same visit. The product does not keep the
  generated file, does not send it by email and does not issue a reusable or shareable link; a
  later request generates a fresh file. This is the simplest option at the target scale
  (Principle VI) and removes any stored file another user could reach. (FR-003, FR-011, FR-021)
- Q: Where does the user find it? → A: **[derived]** An "Export my data" entry in the account
  menu (product spec G-6 names data export as a missing account-menu item) opens a dedicated
  export screen for the signed-in user; the screen shows the contents list and a single
  "Export my data" action. (FR-001, FR-002)
- Q: Which laws apply beyond LGPD (Q-11)? → A: **[derived]** Out of scope: the breakdown targets
  LGPD, and a full copy of one's own data in a common readable format also meets the access and
  portability rights of comparable laws, so the answer to Q-11 does not change this feature.
- Q: What does the screen show while generating and offline? → A: **[default]** While generating,
  the action is disabled and shows a busy state with an accessible announcement; a second click
  does nothing. When the connection is lost, the action is unavailable and the screen says the
  export needs a connection; it becomes available again on reconnect. (FR-013, FR-014)

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Download a copy of all my data (Priority: P1)

A signed-in user opens the account menu and chooses "Export my data". A screen explains what the file will contain and what it will not. The user confirms, and the product generates a readable file with everything it keeps about them, which they save to their device. This is how the user exercises their right to a copy of their own data under Brazil's General Data Protection Law (LGPD), without contacting support.

**Why this priority**: It is the legal and trust purpose of the feature; every other story refines it.

**Independent Test**: Sign in as a user with 40 exercises and 3 plans, export, and check that the file lists all 40 exercises with their material, the 3 plans with blocks and notes, and the full history of tempos and sessions.

**Acceptance Scenarios**:

1. **Given** a user with 40 exercises, 3 plans, tempo log entries and completed sessions, **When** they confirm the export, **Then** they receive a readable file containing the account data (name, email, photo, language), the 40 exercises with all material (instructions, video clips, audio links, tablature, fretboard configuration), the 3 plans with their blocks and notes, every tempo log entry and every completed session.
2. **Given** a signed-in user on any screen, **When** they open the account menu, **Then** an "Export my data" entry leads to the export screen.
3. **Given** the user is on the export screen before generating, **When** they read it, **Then** it states what the file contains and that Recorder recordings are not included because they exist only on their device.
4. **Given** the user's interface language is Portuguese or English, **When** they view the export screen, **Then** all its texts appear in that language.

---

### User Story 2 - Export with no content of my own (Priority: P2)

A new user who has created nothing exports their data and gets a valid file anyway.

**Why this priority**: Users must be able to exercise the right at any time, including right after signing up.

**Independent Test**: Export as a user with no exercises, plans, tempos or sessions and check the file holds the account data and empty lists, with no error.

**Acceptance Scenarios**:

1. **Given** a user with no exercises, plans, tempo entries or sessions, **When** they export, **Then** the file contains the account data and empty lists for each kind of content, and no error is shown.

---

### User Story 3 - Recover from a failed export (Priority: P2)

If generating the file fails, the user is told so and can try again.

**Why this priority**: A silent or dead-end failure would leave the user unable to obtain their data.

**Independent Test**: Force generation to fail, check the message appears, then retry successfully.

**Acceptance Scenarios**:

1. **Given** generation fails, **When** the failure occurs, **Then** the screen says the export could not be generated, in plain words without error codes, and offers a retry action.
2. **Given** the failure message is shown, **When** the user retries and generation succeeds, **Then** they receive the file and the message disappears.

---

### User Story 4 - Only my own data (Priority: P1)

Each person can export only their own data. Any attempt to obtain another user's export is refused.

**Why this priority**: Exposing another person's data would be a privacy breach, worse than the absence of the feature.

**Independent Test**: As user B, try to obtain user A's export by any means; check refusal and that no data of A is revealed.

**Acceptance Scenarios**:

1. **Given** user B is signed in, **When** B attempts to obtain an export belonging to user A (including by altering an address or identifier), **Then** the request is refused and nothing of A's data is disclosed.
2. **Given** a visitor who is not signed in, **When** they try to reach the export screen or file, **Then** they are asked to sign in and receive no data.

---

### Edge Cases

- A user with a very large amount of content (hundreds of exercises, years of history): the export still completes and includes everything.
- The user double-clicks or triggers the export repeatedly: only one file results per request and the screen does not break.
- The session expires while generating: the user is asked to sign in again and no data is delivered to an unauthenticated visitor.
- Content contains special characters, accents or emoji: they appear intact in the file.
- Content a user has copied from the gallery or from team templates: the file contains the user's own copy, with the origin title and author name exactly as the product already shows them on that copy, and never another user's email, account identifier or private data.
- A plan block refers to an exercise the user does not own (e.g. a team template not copied): the block shows the exercise name, and no material of that exercise is exported.
- The user deleted some tempo log entries: those entries are not in the file.
- The user is offline: the export action is unavailable, the screen says the export needs a connection, and the action becomes available again on reconnect.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The account menu MUST offer an "Export my data" entry available to every signed-in user.
- **FR-002**: Before generating, the export screen MUST explain what the file contains and state that Recorder recordings are excluded because they exist only on the user's device.
- **FR-003**: The user MUST be able to request generation explicitly; the file MUST NOT be generated or downloaded merely by opening the screen.
- **FR-004**: The file MUST be a single JSON document, UTF-8 encoded and indented, with English self-describing keys; user-written text MUST be reproduced verbatim (accents and emoji intact) and coded values MUST use stable English codes regardless of the interface language.
- **FR-005**: The file's `account` section MUST contain name, email, photo address, language, theme preference, session-end animation setting, sign-in provider name and account creation date. It MUST NOT contain the provider's internal account identifier.
- **FR-006**: The file's `exercises` section MUST contain every exercise the user owns (including their copies of team templates and gallery content) with: name, category, default duration, default start and target tempo, instructions, tuning, tablature (time signature, measures, every note with string, position, fret, muted flag and technique), fretboard configuration, all video clips in order (name, video address, start and end seconds, loop), all audio links in order (name, address, kind, start and end seconds, loop), creation and last-change timestamps, and for copies the origin title and author as shown in the product. Team templates the user has not copied MUST NOT be exported.
- **FR-007**: The file's `plans` section MUST contain every plan the user owns, active or not, with name, active flag, origin (and origin title and author for copies), creation timestamp, and every block with weekday, position, exercise name (plus a reference to the exported exercise when the user owns it), duration, start and target tempo, tools and notes.
- **FR-008**: The file's `tempo_log` section MUST contain every tempo log entry the user has not deleted (exercise name, BPM, logged-at timestamp), and its `sessions` section MUST contain every completed session (date, weekday, minutes, number of blocks, plan name).
- **FR-009**: The file MUST NOT contain Recorder recordings or any microphone audio.
- **FR-010**: When the user has no exercises, plans, tempo entries or sessions, the export MUST succeed and contain the `account` section and the four other sections as empty lists.
- **FR-011**: A user MUST be able to export only their own data; any request for another user's export MUST be refused without disclosing any of that user's data.
- **FR-012**: Unauthenticated visitors MUST NOT be able to obtain an export.
- **FR-013**: When generation fails, the screen MUST say so in plain words without error codes and MUST allow retrying.
- **FR-014**: The screen MUST show that generation is in progress (busy state on the action, announced to assistive technology) and MUST ignore further requests while it runs. While the connection is lost, the action MUST be unavailable and the screen MUST say the export needs a connection.
- **FR-015**: All texts of the screen MUST be available in Portuguese and English, and the screen MUST meet the accessibility and responsive-width requirements of the product and follow its design system.
- **FR-016**: The file MUST NOT contain data of other users: no other user's email, account identifier, exercises, plans or history. The only information about an origin author is the author name the product already shows the user on their own copy.
- **FR-017**: Generating an export MUST NOT alter, remove or deactivate any of the user's data.
- **FR-018**: The downloaded file MUST be named `fretmonk-data-YYYY-MM-DD.json`, using the UTC date of generation.
- **FR-019**: The file MUST start with `format_version` (integer `1`) and `generated_at` (ISO 8601 UTC), followed by the sections `account`, `exercises`, `plans`, `tempo_log` and `sessions`, always present. Timestamps MUST be ISO 8601 in UTC and dates `YYYY-MM-DD`.
- **FR-020**: The file MUST NOT contain sign-in session tokens, the undo journal of plan edits, usage-measurement events, or the in-progress state of the current practice day.
- **FR-021**: The file MUST be delivered directly to the requesting browser in the same visit. The product MUST NOT store the generated file, send it by email, or issue a reusable or shareable link; each request generates a fresh file.

### Key Entities

- **Data export**: A one-time, readable snapshot of everything the product keeps about one user, generated on request and delivered to that user only.
- **Account data**: Name, email, photo and language of the user.
- **Exercise**: User-owned practice item with instructions, video clips, audio links, tablature and fretboard configuration.
- **Plan**: User-owned ordered set of blocks with notes.
- **Tempo log entry**: A recorded tempo reached on an exercise.
- **Completed session**: A finished practice session in the user's history.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A signed-in user reaches and completes an export in at most 3 interactions from the account menu, without contacting support.
- **SC-002**: For a user with 40 exercises and 3 plans, 100% of those items, their material, and all tempo and session history appear in the file.
- **SC-003**: An export for a user with typical volumes (up to 500 exercises and 5 years of history) is ready in under 30 seconds.
- **SC-004**: 100% of attempts to obtain another user's export are refused with no data disclosed.
- **SC-005**: A user with no content of their own obtains a valid file in 100% of attempts, with no error.
- **SC-006**: After a failure, 100% of users see a clear message and a retry action.
- **SC-007**: No export contains recordings or other users' data.

## Assumptions

- Brazil's LGPD is the only law targeted by this feature; whether other laws apply is an open product question (Q-11) and does not change this scope.
- The export is generated on demand; the user does not need to be emailed or notified later.
- The file is one self-contained JSON download (see Clarifications and FR-004, FR-019).
- Account data comes from what the product collects from the sign-in provider (name, email, photo) plus the language and display preferences the user chose (FR-005).
- The user's own email may appear in their file; it is never shown to others.
- Exercises and plans copied from the gallery or team templates are exported as the user's own copies, with the origin attribution already shown in the product.
- Importing data back into the product is out of scope.
- Depends on Google sign-in (001-mvp/002-google-sign-in) and the Progress screen (004-progress/001-progress-screen) for the history being exported.
