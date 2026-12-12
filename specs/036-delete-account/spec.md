# Feature Specification: Delete my account

**Feature Branch**: `feature/036-delete-account`

**Created**: 2026-12-12

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/005-account-and-languages/003-delete-account.md (id 003, delete-account)."

## Clarifications

### Session 2026-12-12 (clarify reviewer)

Sources: constitution 1.5.0; breakdown `005-account-and-languages/003-delete-account.md`; product spec (FR-1.11, J-11, DR-5, DR-6, EC-8.7, NFR-4.5, G-6); repository state (features 029 usage metrics, 034 English interface, 035 export data, `docs/system-design/06-screens.md`).

- Q: Where does the deletion flow live? → A (default, mirrors 035 export): a dedicated page at `/account/delete`, opened by a "Delete account" button in the account menu placed after "Export my data" and before "Sign out". The page has a back link to the Plan screen above the single level 1 heading. The design system has no picture for it (G-6), so the feature records its composition, states and route in `06-screens.md` and adds the route to the screen registry and the runtime conformance audit (constitution VIII, rules 1–2).
- Q: Where does Cancel go? → A (default): Cancel and the back link both go to the Plan screen (same as the export page). Nothing is erased and the session is unchanged. Leaving the page any other way (browser back, menu, closing the tab) has the same effect.
- Q: What is the confirmation word and how is it compared? → A (default): the word is shown on the page and comes from the text catalog: "DELETE" in English and "EXCLUIR" in Portuguese. Input matches when, after trimming surrounding whitespace, it equals the word for the current interface language, ignoring case. The word for the other language does not match. The server checks the word again on submit, so a request without a matching word erases nothing.
- Q: How is the delete action styled? → A (derived from constitution VIII, rule 2): at rest the delete button is disabled and is not drawn in the danger color. It becomes enabled and uses the danger style ("armed") only while the word matches. The page has no accent-filled delete button. The only other action is a link to "Export my data" (`/account/export`), which the page calls the recommended first step.
- Q: Which sign-in sessions end? → A (default, privacy convention): every sign-in session of the account, on every device and tab. The tab that deleted the account goes to the sign-in screen. Other open tabs or devices go to the sign-in screen on their next request or reconnection and show no error.
- Q: What does the user see after deletion? → A (default): the sign-in screen shows a notice "Your account was deleted." (catalog key, both languages). The notice is in the interface language in use at deletion time and is announced to assistive technology (NFR-5.9). It appears once.
- Q: What exactly is erased? → A (derived from DR-6 and the data model): in one all-or-nothing operation, the account record (name, email, photo, provider identifier, language, theme and animation preferences), every sign-in session, exercises with all their material (clips, audio items, tablature, fretboard), plans and blocks, plan change records, tempo log entries, practice sessions and day states, and any gallery publications the user owns. Nothing that identifies the person remains in the database.
- Q: What about anonymous usage events (feature 029)? → A (derived from 029 and NFR-4.6): they are not the user's personal data. They hold only an identifier, a type and a date, and they are kept under a new random identifier that no account can be traced from. Deletion does not remove them. A usage event already queued for the deleted account may still be written later. It carries an identifier that matches no account, and a new account created by signing in again gets a different identifier.
- Q: How is Story 3 tested when user publishing does not exist yet? → A (derived from the repository): the gallery currently holds only Team plans (`source_author = 'team'`). User publishing ships in wave 006. This feature therefore (a) erases any user-owned publication rows the data model has when it runs, and (b) proves the copy-independence rule as it can be tested today: deleting user A leaves every other user's plans, blocks, exercises and copy origin fields (`source_*`) unchanged, including user B's copies of gallery plans, and leaves Team gallery plans and templates unchanged. When wave 006 adds user publications, that feature is responsible for EC-8.7: the publications leave the gallery, and copies keep the author name recorded at copy time.
- Q: What if the device is offline, or the request fails? → A (default, constitution I message rule): while disconnected, the delete button is disabled and a neutral notice says a connection is needed. If the server fails, nothing is erased, the user stays signed in on the same page, and an error notice with "Try again" explains, without an error code, that the account could not be deleted. A retry that succeeds behaves exactly like a first success.
- Q: What about facts still queued on the device for practice? → A (default): on the device that deletes the account, the product discards that account's pending practice facts from its device queue. Facts sent later from any device for a deleted account are rejected and never recreate data. Recordings are not touched, as the page notice says (constitution IV).
- Q: Double submit or a second tab? → A (derived from edge cases): deletion happens at most once. A second submit after success finds no session and goes to the sign-in screen with no error. It does not show the "account deleted" notice a second time.
- Q: Signing in again? → A (derived from FR-1.11 and the constitution's Identity row): signing in with the same Google account creates a new account with a new identifier, default preferences and language (as for any new account), no data, and the first-sign-in welcome.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Close my account and erase my data (Priority: P1)

A signed-in user decides to stop using the product. From the account menu they choose "Delete account" and read a clear explanation of what will be erased: their exercises, plans, blocks, tempo log entries, completed sessions and gallery publications. The screen suggests exporting their data first and links to the export. To proceed they must explicitly confirm (typing a confirmation word). Once confirmed, all their data is erased, their sign-in session ends, and they land on the sign-in screen. The screen also says that local recordings are outside the product's reach and stay on the device until the user clears the browser data.

**Why this priority**: It is the whole feature: the user closes their own account without contacting support (privacy commitment), and it is irreversible, so the confirmation and explanation are part of the core.

**Independent Test**: Sign in with a user that has exercises, plans, tempo entries, sessions and a publication; delete the account; verify the user lands on the sign-in screen, none of their data remains, and signing in again with the same Google account yields an empty new account.

**Acceptance Scenarios**:

1. **Given** a signed-in user with data, **When** they open the account menu and choose "Delete account", **Then** they see a screen listing what will be erased, a suggestion to export their data first (with a way to reach the export), the note about local recordings, and a confirmation field with the delete action disabled.
2. **Given** the deletion screen, **When** the user types the confirmation word correctly and confirms, **Then** all their data is erased, their session ends, and they are returned to the sign-in screen.
3. **Given** a deleted account, **When** the person signs in again with the same Google account, **Then** they start from scratch as a new user with no previous exercises, plans, history or publications, and no trace of the previous language or preferences.
4. **Given** the deletion screen, **When** the confirmation word is missing or wrong, **Then** the delete action cannot be completed and nothing is erased.

---

### User Story 2 - Change my mind (Priority: P1)

A user opens the deletion screen but decides not to proceed. They cancel (or simply navigate away) and nothing changes: data, session and preferences stay as they were.

**Why this priority**: Safety net for an irreversible action; must ship together with Story 1.

**Independent Test**: Open the deletion screen, type the word, then cancel; verify all data and the session are intact.

**Acceptance Scenarios**:

1. **Given** the deletion screen, **When** the user cancels (or uses the back link), **Then** they arrive at the Plan screen with all data and the session intact.
2. **Given** the user typed the confirmation word, **When** they cancel or leave without confirming, **Then** nothing is erased.

---

### User Story 3 - Others' copies of my plans stay intact (Priority: P1)

Another user previously copied one of my published plans. When I delete my account, my publications leave the gallery, but their copy remains complete (plan, blocks, exercises). The copy keeps showing the author's name as it was when the copy was made.

**Why this priority**: Protects other users' data and is an explicit integrity rule of the product.

**Independent Test**: Today (Team-only gallery): user B has their own plans, exercises and a copy of a Team gallery plan. User A, who also copied it, deletes their account. B's data, including the copy origin fields, is unchanged, and so are the Team gallery plans. After user publishing ships (wave 006), the same test runs with B copying A's publication: B keeps the full plan and exercises with A's name as at copy time, and the publication leaves the gallery.

**Acceptance Scenarios**:

1. **Given** user B copied a plan from user A, **When** A deletes their account, **Then** B's plan and exercises are unchanged and complete.
2. **Given** A had published plans, **When** A's account is deleted, **Then** those publications no longer appear in the gallery.
3. **Given** A's name was recorded on B's copy at copy time, **When** A's account is deleted, **Then** B's copy still shows that name.

---

### User Story 4 - Failure leaves nothing half-done (Priority: P2)

If something goes wrong while erasing, the user's account is left exactly as it was (all data and session still valid), they are told the deletion failed, and they can retry.

**Why this priority**: Protects against partial, corrupted states; less frequent than the main flow.

**Independent Test**: Simulate a failure during erasure; verify no data was removed, the user remains signed in, sees an error message, and a retry succeeds.

**Acceptance Scenarios**:

1. **Given** a confirmed deletion, **When** the erasure fails midway, **Then** none of the user's data is removed, the user remains signed in, and an error message invites them to try again.
2. **Given** a previous failed attempt, **When** the user retries and it succeeds, **Then** the account is erased completely as in Story 1.

---

### Edge Cases

- The user has no data at all (new account): the screen still works and deletion succeeds.
- The user double-submits or opens the screen in two tabs: the deletion happens once; the second attempt finds the session ended and sends the user to the sign-in screen without errors.
- The user has an active practice session in progress when deleting: the account is erased regardless; no session data survives.
- Deletion screen is reached while signed out: the user is sent to the sign-in screen.
- The deletion screen is shown in the user's chosen interface language (Portuguese or English). Only that language's confirmation word is accepted, regardless of letter case and surrounding spaces (FR-005).
- The device is offline when the user reaches or uses the page: the delete button is disabled with a neutral notice, and nothing is erased (FR-012).
- Another user's copy references exercises the author created: those copies are independent and stay usable.
- Audio and recordings stored on the device remain; the screen states this.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The account menu MUST offer every signed-in user a "Delete account" button, after "Export my data" and before "Sign out". It opens the deletion page at `/account/delete`, which has a back link to the Plan screen above its single level 1 heading. Signed-out visitors who open the address are sent to the sign-in screen.
- **FR-002**: The deletion screen MUST explain what will be erased: exercises, plans, blocks, tempo log entries, completed sessions and gallery publications, and state that the action cannot be undone.
- **FR-003**: The deletion screen MUST suggest exporting the data first and give direct access to the data export.
- **FR-004**: The deletion screen MUST state that local recordings are outside the system's reach and remain on the device until the user clears the browser data.
- **FR-005**: Deletion MUST require explicit confirmation by typing the confirmation word shown on the page: "DELETE" in English and "EXCLUIR" in Portuguese, taken from the text catalog. Input matches when, after trimming surrounding whitespace, it equals the current language's word, ignoring case. Until it matches, the delete button MUST be disabled and not drawn in the danger color. While it matches, the button is armed and uses the danger style. The server MUST check the word again, and a request without a matching word MUST erase nothing.
- **FR-006**: Cancel MUST go to the Plan screen. Cancelling, or leaving the screen any other way without confirming, MUST leave all data and the session unchanged.
- **FR-007**: Once confirmed, the system MUST erase the account record (name, email, photo, provider identifier, language, theme and animation preferences) and all of the following: sign-in sessions, exercises with all their material (clips, audio, tablature, fretboard), plans, blocks, plan change records, tempo log entries, practice sessions and day states, and any gallery publications the user owns. Anonymous usage events (feature 029) are not personal data. They MUST be kept, and they MUST NOT be traceable to the deleted account or to any later account.
- **FR-008**: After a successful deletion, the system MUST end every sign-in session of the account on all devices and tabs. The deleting tab MUST land on the sign-in screen with the notice "Your account was deleted.", shown once, in the interface language in use at deletion, and announced to assistive technology. Other tabs or devices go to the sign-in screen on their next request or reconnection, with no error.
- **FR-009**: Signing in again with the same Google account after deletion MUST create a new account with a new identifier, default preferences, no previous data, and the first-sign-in welcome.
- **FR-010**: Deleting an account MUST change no data of other users: plans, blocks, exercises (including copies and their `source_*` origin fields), tempo entries and sessions. It MUST also leave Team gallery plans and templates unchanged. Copies of the deleted user's publications, once user publishing exists (wave 006), stay independent and complete and keep the author's name as recorded at copy time.
- **FR-011**: The deleted user's publications MUST disappear from the gallery. At the time of this feature the gallery holds only Team plans, so this applies to whatever user-owned publication records exist. Wave 006 must keep this rule (EC-8.7).
- **FR-012**: Erasure MUST be all-or-nothing. If it fails, no data is removed, the session stays valid, and the user stays on the page with an error notice in plain language (no error code) and a "Try again" action. A successful retry behaves like a first success. While the device is offline, the delete button MUST be disabled and a neutral notice MUST say a connection is needed.
- **FR-013**: Only the signed-in user can delete their own account, and only their own; no input from the client can target another account.
- **FR-014**: The deletion screen and its messages MUST be available in both supported interface languages and be usable with keyboard and assistive technology, consistent with the rest of the product's design.
- **FR-015**: Deletion MUST be immediate and final: there is no grace period or recovery of a deleted account.
- **FR-016**: Deletion MUST happen at most once. A repeated submit, or a submit from another tab after success, MUST go to the sign-in screen with no error and without showing the "account deleted" notice again.
- **FR-017**: On the device that deletes the account, the product MUST discard that account's pending practice facts from its device queue. The server MUST reject facts that arrive later for a deleted account, and they MUST NOT recreate any data. Recordings on the device are not touched.
- **FR-018**: The page has no design system picture. Its composition and states (idle, armed, busy, failed, offline) MUST be recorded in `06-screens.md`, and `/account/delete` MUST be added to the screen registry and the runtime conformance audit.

### Key Entities

- **User account**: the person's identity in the product (name, email, photo, language, preferences); removed entirely on deletion.
- **User-owned content**: exercises, plans, blocks, tempo log entries, completed sessions; all removed with the account.
- **Gallery publication**: a snapshot of a plan shared by the author; withdrawn on deletion.
- **Copy of a plan**: another user's independent plan and exercises, created from a publication; retained, with the author name recorded at copy time.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user can complete the whole deletion (open menu, read, confirm) in under 1 minute without contacting support.
- **SC-002**: After deletion, 100% of the user's exercises, plans, blocks, tempo entries, sessions and publications are gone, and re-signing in shows an empty new account.
- **SC-003**: 100% of plans and exercises copied by other users remain intact and complete after the author's deletion, with the author's name unchanged.
- **SC-004**: In 100% of simulated failures during deletion, the account and data remain exactly as before and the user sees a retry message.
- **SC-005**: No deletion happens without an explicit confirmation: in every test where the confirmation word is missing, wrong or cancelled, no data changes.
- **SC-006**: The deletion screen is fully usable in both interface languages and by keyboard alone.

## Assumptions

- There is no grace period, undo or account recovery; this is explicitly out of scope.
- The confirmation word is "DELETE" in English and "EXCLUIR" in Portuguese (FR-005).
- User publishing does not exist yet (wave 006). Story 3 is proven today through the independence of other users' data and of Team content (FR-010, FR-011).
- The data export (feature 035) already exists and is simply linked from the deletion screen; it is not forced before deletion.
- Local recordings and browser storage on the device cannot be erased by the system, hence the notice.
- Signing in again with the same Google account is always allowed and results in a new, empty account.
- Mandatory email notifications or audit logs of deletions are out of scope.
