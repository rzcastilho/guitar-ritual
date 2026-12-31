# Feature Specification: Linked Sign-in Methods

**Feature Branch**: `feature/067-linked-sign-in-methods`

**Created**: 2026-12-31

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/012-sign-in-options/002-linked-sign-in-methods.md (id 002, linked-sign-in-methods)."

## Clarifications

### Session 2026-12-31 (specify)

Each entry is marked **Derived** (settled by a cited source) or **Default** (no source settles it; a conventional, constitution-consistent choice that can change without redesign).

- Q: May two accounts be connected or one account's methods be merged by address alone? → A: **Derived** (constitution 1.9.0, Technology Stack "Identity"). No. A method joins an account only with proof of that method (Google's own sign-in, or opening a link sent to the address). Connecting an existing Google account and an existing email address needs both proofs. Content of two accounts is never merged (breakdown scope boundary).
- Q: How many methods can an account have? → A: **Default.** At most one of each kind, so at most two: one Google and one email. The screen lists both kinds and the user adds "the missing one". Removing leaves the account with exactly one.
- Q: What does "belongs to a different account" mean for an address being added by email? → A: **Default** (same test as 066 FR-020 and FR-021). The address is held by another account when that account has the email method with it, or when it is the stored Google email of another account that has the Google method connected (however that account was created). An account that removed its Google method no longer holds its former Google address. The account's own stored Google email never counts against it, so a Google account can add its own Google address as email.
- Q: When does the "already belongs to another account" answer appear when asking for an email to be added? → A: **Default.** Only after the link is opened, never when asked. Asking always gets the neutral answer of 066 FR-006 and a message, so the screen cannot be used to find out who uses the product; opening the link proves the person controls the mailbox.
- Q: Where must a link that adds an address be opened? → A: **Default.** In any browser that is signed in to the account that asked for it, so a phone with the account open can finish what a laptop started. In any other state (signed out, or signed in to a different account) the link is not used up and a page says to sign in to the account it was asked from and open the link again, showing no address or name.
- Q: What proof does removing a method need? → A: **Default.** An explicit confirmation on the screen, naming the method; the notice to the account's addresses and the sign-out of other devices are the safeguards. No new password or code exists in the product to ask for.
- Q: Which sessions end when a method is removed? → A: **Derived** (breakdown prompt) and **Default.** Every session of the account except the one on the browser that removed it, whichever method each was opened with. They end as in 002 FR-011 semantics: refused on the next server interaction and sent to sign-in.
- Q: Who gets the notice, and when the address is the same? → A: **Default.** Every distinct address (trimmed, lower case) the account knew just before the change, except the address just added; for a removal that includes the removed method's address. At most one message per distinct address; none when there is no address left to tell.
- Q: What does the account's "own address" become after a removal? → A: **Default.** The address of the oldest method still connected. It is the one the account menu, the reminders and the data export show as the account's address.
- Q: What happens to the Google photo and name when Google is removed or added? → A: **Default.** The display name is never overwritten by adding or removing a method. Removing Google erases the photo kept from it (the neutral placeholder is shown); adding Google to an email account keeps the account's chosen display name.
- Q: How long do the proofs held between steps last? → A: **Default.** 15 minutes, single use, bound to the browser that started them: the add-Google step, and the proof that a browser opened an address's link before connecting it to a Google account. This matches the link's own life in 066.
- Q: Does connecting at sign-in (Story 5) or adding an account's own Google address as email send a notice, given the address added equals the only address known? → A: **Default** (clarify review; follows FR-029 literally). No. The only address known before the change is the one just added and proven, so FR-029 leaves no address to tell and no notice is sent; the change still takes effect. Testable: connect `a@example.com` to the Google account whose stored email is `a@example.com` → zero captured notices.
- Q: What happens to the photo when Google is added? → A: **Default** (clarify review). Adding Google stores the photo Google returns, exactly as a Google sign-in does today, and later Google sign-ins keep updating it and the stored Google email; the display name is never taken from Google for an account that already has one. Testable: an email account adds Google → the account menu shows the Google photo and the unchanged display name.
- Q: What does a device whose session was revoked by a removal do with data kept for offline practice (065)? → A: **Default** (clarify review). It behaves exactly as a device whose sign-in expired under 065: on its next connected request it is sent to sign-in, and its kept data is handled by the 065 expired-sign-in rules. No new offline rule is added.
- Q: In which time zone does a notice state the time of the change? → A: **Default** (clarify review). In UTC, written with the label "UTC" and formatted for the account's language, since the change can be made from any device and a stored zone may not exist. Testable: the captured notice's time ends with "UTC".
- Q: Does removing or adding a method require signing in again first? → A: **Default** (clarify review). No. The current session plus the explicit confirmation is enough; the notices (FR-029) and the sign-out of other devices (FR-021) are the safeguards, and adding still requires proof of the new method itself.
- Q: Are these changes part of usage measurement? → A: **Default** (constitution Principle IV, 066 FR-033). No: adding, removing, connecting, link requests and refusals are not counted.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Add email to my Google account (Priority: P1)

A person who signs in with Google opens the account menu, goes to "Sign-in methods", adds an email address, opens the link sent to it, and is back on the screen with both ways listed. They sign out, sign in by email and find the same exercises and plans.

**Why this priority**: It is the point of the feature: losing a Google account must not mean losing exercises, history or a future subscription.

**Independent Test**: With a Google account holding an exercise and a plan, add an address, open the captured message's link in the same browser, sign out, request a sign-in link for that address, open it and check the same exercise and plan are there and no second account exists.

**Acceptance Scenarios**:

1. **Given** a signed-in Google account with no email method, **When** the person adds an address and opens the link in time while signed in to that account, **Then** the email method is listed with the address and today's date, and a confirmation is announced.
2. **Given** that account now has both methods, **When** the person signs out and signs in with a link for the added address, **Then** they are signed in to the same account with the same exercises, plans, history, tier and language.
3. **Given** the same account, **When** the person signs in with Google again, **Then** it is also the same account.
4. **Given** the add form, **When** an address that is not well formed is sent, **Then** the screen asks for a valid address and sends nothing.
5. **Given** an address asked for, **When** the screen answers, **Then** the answer is the same whether or not the address belongs to any account.

---

### User Story 2 - Add Google to my email account (Priority: P1)

A person who signs in by email goes to "Sign-in methods", presses "Add" on the Google row, signs in with Google's own sign-in and returns to the screen with Google listed. From then on Google opens the same account.

**Why this priority**: The mirror of Story 1; an email-only account must be able to gain the other way in too.

**Independent Test**: With an email account holding an exercise, add Google through the Google stand-in used by existing sign-in scenarios, sign out, sign in with Google and check the same exercise is there and no new account exists.

**Acceptance Scenarios**:

1. **Given** a signed-in email account with no Google method, **When** the person adds Google and completes Google's sign-in with a Google identity that belongs to no account, **Then** the Google method is listed with its address and today's date and a confirmation is announced.
2. **Given** that account, **When** the person later signs in with that Google identity, **Then** the same email account opens, with its chosen display name unchanged.
3. **Given** the person leaves Google's sign-in without finishing, **When** they return, **Then** nothing is added and the screen says so.
4. **Given** the browser is no longer signed in to the account when Google's sign-in returns, **When** it returns, **Then** nothing is added and the usual Google sign-in runs.

---

### User Story 3 - Remove a method, never the last one (Priority: P1)

A person removes a method they no longer trust or use. The product asks them to confirm, removes it, signs out their other devices and tells their other known addresses. If only one method is left, removing it is refused with an explanation.

**Why this priority**: Without removal a lost or shared Google account or mailbox stays a way in; without the last-method rule the person could lock themselves out.

**Independent Test**: With an account holding both methods and a second open session, remove one, check the second session is refused on its next interaction, the current browser stays signed in, the removed method no longer opens the account, and removing the remaining method is refused.

**Acceptance Scenarios**:

1. **Given** an account with two methods, **When** the person chooses "Remove" and confirms, **Then** the method disappears from the list, the confirmation is announced and the current browser stays signed in.
2. **Given** a cancelled confirmation, **When** it is dismissed, **Then** nothing changes and focus returns to the button that opened it.
3. **Given** an account with one method, **When** the person looks at its row, **Then** "Remove" is unavailable and says why, and a removal that reaches the server anyway is refused with the same explanation and changes nothing.
4. **Given** the same account open in two tabs of two browsers, **When** both remove a different method at the same moment, **Then** at least one method remains and one request is refused.
5. **Given** sessions of the account open on other devices, **When** a method is removed, **Then** each is refused on its next server interaction and sent to sign-in.
6. **Given** a removed email method with an unused link already sent to it, **When** that link is opened, **Then** the "expired or already used" page of 066 is shown and no account is created.
7. **Given** a removed method, **When** the person tries to use it, **Then** it does not open the account (a link for the removed address or the removed Google identity starts a new account, as for any unknown method).

---

### User Story 4 - A method that belongs to another account is refused (Priority: P1)

A person tries to add an address or a Google identity that already belongs to a different Fretmonk account. The attempt is refused, with an explanation, nothing is merged and both accounts stay exactly as they were.

**Why this priority**: Merging by accident would hand one person another's data or mix two people's histories; the safe outcome must be certain.

**Independent Test**: With two accounts A and B, try to add B's Google identity to A and B's address as email to A, and check both refusals, that A and B keep the same methods, content and sessions, and that nothing about B is shown to A.

**Acceptance Scenarios**:

1. **Given** a Google identity that belongs to account B, **When** account A adds Google and completes Google's sign-in with it, **Then** the attempt is refused, A stays signed in as A, and neither account's methods, content or sessions change.
2. **Given** an address held by account B's email method, **When** A asks for a link for it and opens it, **Then** the neutral answer was shown on asking, the opening is refused with an explanation, and nothing changes in A or B.
3. **Given** an address that is the stored Google email of account B (not A), **When** A opens a link for it, **Then** it is refused the same way and the page names no account.
4. **Given** A's own stored Google email, **When** A adds it as email, **Then** it is accepted.
5. **Given** two accounts that try at the same moment to add the same address or Google identity, **When** both are processed, **Then** at most one succeeds and the other is refused.
6. **Given** a refusal, **When** it is shown, **Then** it names no person, no display name, no address other than the one the person typed, and no content of the other account.

---

### User Story 5 - Connect a Google account and an email address instead of being turned away (Priority: P2)

A person asks for an email link with an address that already belongs to a Google account, opens it and gets the page from 066 telling them to continue with Google. That page now also offers to connect the two. After completing Google's sign-in as that account they are signed in to it, and the address is connected as a method.

**Why this priority**: It removes the last dead end of email sign-in, with no duplicate account and no merging, because both proofs are given in one short flow.

**Independent Test**: With a Google account whose stored email is `a@example.com`, request and open a link for it, press "Connect", complete Google's sign-in with that account and check the email method is listed, no second account exists and a link for the address now signs in to it.

**Acceptance Scenarios**:

1. **Given** the Google-account page, **When** it is shown, **Then** it offers "Continue with Google" and "Connect this address to that account", signs nobody in, creates nothing and still uses up the link.
2. **Given** that page, **When** the person presses "Connect" and completes Google's sign-in with the Google account whose stored email is the address, **Then** the email method is added, they are signed in and land on their destination (or the Plan), and no notice is sent, because the only address the account knew is the one just connected (FR-029).
3. **Given** that page, **When** the person completes Google's sign-in with a different Google account, **Then** they are signed in to that account as usual, nothing is connected, and a message says the address was not connected because that Google account does not use it.
4. **Given** a Google account that already has an email method with another address, **When** the person completes Google's sign-in with it from the connect step, **Then** nothing is connected and a message says that account already has an email address and that one can be removed first.
5. **Given** more than 15 minutes since the link was opened, **When** Google's sign-in returns from the connect step, **Then** nothing is connected, the usual Google sign-in runs and the person is told to ask for a new link.
6. **Given** Google's sign-in used without having opened a link, **When** it completes, **Then** no email method is ever added by it.

---

### User Story 6 - A stranger's change gets noticed (Priority: P2)

Whenever a method is added, removed or connected, a message goes to the account's other known addresses saying what changed and when, so an owner who did not do it can see it and act.

**Why this priority**: Adding or removing a way into an account is exactly what an intruder with a stolen session would do; the message is the only alarm the owner gets.

**Independent Test**: With a Google account (address g) adding email (address e): capture the messages and check one goes to g, none to e; remove the email method and check messages go to g and e; check the contents.

**Acceptance Scenarios**:

1. **Given** an account known by address g, **When** an email method with address e is added, **Then** one message goes to g saying that an email sign-in method was added, with e, the time (in UTC, labelled) and the account's language, and none goes to e.
2. **Given** an account with methods at g and e, **When** one is removed, **Then** one message goes to each distinct address, saying which method was removed and when.
3. **Given** both methods use the same address (in any letter case), **When** a change is made, **Then** at most one message goes to that address.
4. **Given** a change with no other address to tell, **When** it is made, **Then** no message is sent and the change still takes effect.
5. **Given** the sending service fails, **When** a method is added or removed, **Then** the change still takes effect, the screen does not claim a message was delivered, and the message is retried as in 066 FR-012.
6. **Given** any notice, **When** it is read, **Then** it contains no link to sign in or to act, no display name and no marketing, and says where in the product to review the methods.

---

### User Story 7 - See my sign-in methods (Priority: P2)

The "Sign-in methods" entry in the account menu opens a screen listing Google and Email with each one's address and the date it was added, or "Not connected" with an "Add" action.

**Why this priority**: Everything else is reached from this screen; it also shows the person at a glance which doors into the account are open.

**Independent Test**: Open the screen for a Google-only, an email-only and a two-method account and check rows, dates, actions and the no-horizontal-scroll rule from 320 to 1920 points in both languages.

**Acceptance Scenarios**:

1. **Given** a signed-in account, **When** the person opens the account menu, **Then** a "Sign-in methods" entry is available by keyboard and leads to the screen.
2. **Given** the screen, **When** it is shown, **Then** it has one row for Google and one for Email, each connected row with its address, its date added in the person's language and a "Remove" action, each missing row with "Not connected" and an "Add" action.
3. **Given** an account that existed before this feature, **When** the screen is opened, **Then** its original method is listed dated by the account's creation date.
4. **Given** an email account that has not yet chosen a display name, **When** any screen is asked for, **Then** the name step of 066 still comes first, as for every signed-in screen.
5. **Given** a signed-out visitor, **When** the screen's address is opened, **Then** they are sent to sign-in with the restricted-area notice.

---

### User Story 8 - Deleting the account frees every method (Priority: P3)

When a person deletes the account, all its sign-in methods are erased and can be used to create a new account or be added to another.

**Why this priority**: People must stay in control of their data; a deleted account must not leave an address or Google identity unusable.

**Independent Test**: Delete an account holding both methods, then sign in with each: each starts a new, empty account.

**Acceptance Scenarios**:

1. **Given** an account with both methods, **When** it is deleted, **Then** both methods, every pending link, pending addition and connect proof are erased.
2. **Given** that deletion, **When** a link for the address is opened or the Google identity signs in, **Then** a new empty account is created as for a first-time person.
3. **Given** the same deletion, **When** another account adds one of the freed methods, **Then** it is accepted.
4. **Given** an account with both methods, **When** its data is exported, **Then** the export lists both methods with their addresses and dates added.

### Edge Cases

- The person adds an address, never opens the link and asks again: the older link stops working (066 FR-009 applies per address); the newest one works.
- The link that adds an address is opened by a mail provider's scanner (signed out, not in the account's browser): it only loads the "sign in to the account you asked from" page and is not used up.
- The link that adds an address is opened while signed in to a different account: the same page is shown, nothing is added to either account, the link stays usable for the account that asked.
- The account the link was asked from already gained the email method meanwhile (another tab): the opening shows that the method is already connected and changes nothing.
- The link that adds an address is opened after the account was deleted: the "expired or already used" page of 066 is shown.
- Google's sign-in returns with a Google identity of a different account while a different account is open: the add is refused, the browser stays signed in as the account that started it, and the other account is not signed in.
- Google's sign-in is started from the sign-in screen (not from the methods screen) with an identity that has an account: the usual Google sign-in runs, unchanged.
- The same person removes a method in one tab and presses "Add" for the same method in another before the first finished: each request is processed in order and the screen reflects the final state.
- The person removes the Google method of an account created with Google: the display name stays, the photo goes back to the neutral placeholder, the account's own address becomes the email's, and reminders go there.
- The person removes the email method of an account created by email: the account is now Google-only, keeps its display name and its content, and the account's own address becomes the Google address.
- Both methods carry the same address: the screen shows it on both rows; the notice goes to it once.
- A person with no working method: recovering the account is not part of this feature; it stays a manual support case.
- The device is offline when a method is added or removed: the screen says a connection is needed, keeps the typed address and changes nothing.
- A stale screen (open before another device removed a method) shows an action that no longer applies: the server answers with the current state and a message; nothing is changed twice.
- A link for the removed address is requested right after removal: it creates a new account on opening, as for an unknown address.

## Requirements *(mandatory)*

### Functional Requirements

**The Sign-in methods screen**

- **FR-001**: The account menu MUST gain a "Sign-in methods" entry, reachable by keyboard, that opens the screen below. The screen is an internal screen: it MUST follow the signed-in rules (restricted-area notice for visitors, the display name step first, non-cacheable responses).
- **FR-002**: The screen MUST show exactly one row for Google and one for Email, in that order. A connected row MUST show the method's name, its address and the date it was added (in the person's language), and a "Remove" action. A row for a method that is not connected MUST say "Not connected" and offer an "Add" action, and MUST show no address.
- **FR-003**: The Google row's address is the address stored from Google's latest sign-in; the Email row's address is the confirmed address. Both are visible only to the account's own owner (066 FR-024).
- **FR-004**: When exactly one method is connected, "Remove" MUST be unavailable, MUST say why in words (not by color alone) and MUST remain reachable by assistive technology. A removal that reaches the server for the only method MUST be refused with the same explanation and change nothing.
- **FR-005**: Every account that exists when this feature ships MUST have its original method (Google for accounts created with Google, Email for accounts created by email) listed, dated by the account's creation date, with no change in how it signs in.
- **FR-006**: The account menu's method line MUST list every connected method; the account's own address MUST be that of the oldest method still connected.

**Adding Google**

- **FR-007**: "Add" on the Google row MUST start Google's own sign-in; the product never receives Google credentials. On return the person MUST land on the Sign-in methods screen with the result announced to assistive technology.
- **FR-008**: The Google method MUST be added only if the Google identity belongs to no account (no account has the Google method with that identity). If it belongs to a different account, the attempt MUST be refused with an explanation that says the Google account already belongs to another Fretmonk account and names nothing about it; neither account changes, and the browser MUST stay signed in as the account that started the step.
- **FR-009**: The step MUST be bound to the browser and account that started it, MUST be single use and MUST expire 15 minutes after it started. If Google's sign-in returns outside it (expired, a different browser, the browser no longer signed in to that account), nothing MUST be added and the usual Google sign-in MUST run.
- **FR-010**: Adding Google MUST NOT change the account's display name, language, content, tier or other sessions. It MUST store the Google identity, the Google email and the photo Google returns; later Google sign-ins keep updating the Google email and photo as they do today.

**Adding email**

- **FR-011**: "Add" on the Email row MUST ask for one address in a labelled field, apply the address rules of 066 FR-005, keep the typed address after any refusal or error, send a link as in 066, and show the neutral answer of 066 FR-006 for every accepted request, whether or not the address belongs to any account. The request MUST NOT reveal whether the address is held by another account.
- **FR-012**: The link MUST be personal, single use, stored only in a form from which it cannot be rebuilt, valid for 15 minutes, and replaced by a newer link for the same address (066 FR-009, FR-013, FR-014); a newer link of either purpose (signing in or adding) for an address MUST replace the older one.
- **FR-013**: The message MUST contain one button-style link, the sentence that it works once for 15 minutes, that it adds this address as a way to sign in to a Fretmonk account, a sentence that it can be ignored if the person did not ask for it, and the product name. It MUST contain no display name, no information about any account and no other link than the terms of use and privacy policy. Its language MUST follow 066 FR-011.
- **FR-014**: The limits of 066 FR-025 to FR-027 MUST apply to these requests exactly, with a single shared count per address and per place across both purposes, and the refusal wording of 066 FR-026.
- **FR-015**: The link MUST be used up only when opened in a browser signed in to the account that asked for it. Opened in any other state (signed out, or signed in to a different account), it MUST NOT be used up and MUST show a page that says to sign in to the account it was asked from and open the link again, with no address, name or other account data, and a way to reach the sign-in screen.
- **FR-016**: On a valid opening the address MUST be added if no other account holds it (as defined in the Clarifications) and the account has no email method; the person MUST land on the Sign-in methods screen with the result announced. If another account holds the address, the opening MUST be refused with an explanation as in FR-008 (naming no account, and for an address held as another account's Google address saying that the way to connect them is to sign out and ask for a sign-in link with that address), and the link is used up. If the account already has an email method, nothing changes and the screen says so.
- **FR-017**: An address's own account's stored Google email MUST NOT block adding it as email to that same account.
- **FR-018**: Adding email MUST NOT change the account's display name, language, content, tier or other sessions.

**Removing**

- **FR-019**: "Remove" MUST open a confirmation that names the method and says that other devices will be signed out, that the method will stop opening the account and that it can be added again later. Cancel, close or Escape MUST change nothing and return focus to the button that opened it. The confirmation MUST be fully keyboard-operable and announced.
- **FR-020**: A removal MUST be accepted only when two methods are connected, and MUST be decided and applied as one step so that concurrent removals never leave an account with no method.
- **FR-021**: On a removal the method MUST be erased, and: every session of the account except the current browser's MUST be revoked; every unused link for the removed address MUST stop working; the removed method's address or Google identity MUST be free to open or create another account or to be added to another account; Google's photo MUST be erased when Google is removed (and stored again from Google when Google is added, FR-010); the display name, language, content and tier MUST NOT change; and the confirmation MUST be announced.
- **FR-022**: Revoked sessions MUST be refused on their next server interaction and sent to sign-in (as in 002 FR-011) with no restricted-area notice about the removed method. A device whose session was revoked MUST be treated as one whose sign-in expired under 065 for its kept offline data.

**One account, any method**

- **FR-023**: From the moment a method is connected, signing in by it MUST open the same account, with the same exercises, plans, history, tier, preferences and language, and update its last access. Sessions MUST remain one per browser, with the lifetime of 002 FR-012.
- **FR-024**: 066 FR-020 applies whenever the account has the email method with the address: the email-method account wins. 066 FR-021 (the Google-account page) applies only when no email-method account holds the address.

**Connecting at sign-in**

- **FR-025**: The Google-account page of 066 FR-021 MUST keep "Continue with Google" and add "Connect this address to that account". The page MUST still use up the link, create nothing and sign nobody in; pressing "Connect" MUST start Google's own sign-in carrying only the proof that this browser opened that address's link.
- **FR-026**: The proof MUST be single use, bound to that browser and valid for 15 minutes after the link was opened. On return from Google, if the account that signed in has a stored Google email equal (trimmed, lower case) to the address, has no email method, and no email-method account holds the address, the email method MUST be added, the person signed in and sent to the saved destination or the Plan; FR-029 applies, which sends no notice here because the address added equals the only address the account knew.
- **FR-027**: In every other return (a different Google account, an account that already has an email method, an address taken meanwhile, an expired proof) nothing MUST be connected. If Google's sign-in completes, the usual Google sign-in MUST run for the account that signed in, and a message MUST say in plain words why the address was not connected and what can be done.
- **FR-028**: Nothing else MUST ever add an email method on its own: an email link alone, a Google sign-in alone, or an address match alone MUST NOT connect or merge anything (066 FR-037 and the constitution's "no matching by email alone").

**Notices**

- **FR-029**: After every addition, removal or connection the product MUST send one message to each distinct address (trimmed, lower case) the account knew just before the change, except the address just added; for a removal that includes the removed method's address. When no address remains to tell, none is sent.
- **FR-030**: The notice MUST say which method was added or removed, with its address, and the time in UTC labelled "UTC", in the account's language; for a change the owner did not make, it MUST say to open the Sign-in methods screen and remove the unknown method. It MUST contain no link to sign in or to act, no display name, no marketing, and no other link than the terms of use and privacy policy.
- **FR-031**: Notices MUST be handed to the sending service within 1 minute in normal operation, be retried without duplication and be dropped after 15 minutes, as in 066 FR-012. A failure to send MUST NOT undo, delay or block the change, and the screen MUST NOT claim that a message arrived. No sending failure MUST interrupt a practice session or any other screen.
- **FR-032**: Notices MUST go only to the account's own addresses, never to any other person, and an address MUST NOT be shown to other people anywhere (066 FR-024).

**Nothing is merged**

- **FR-033**: Adding, removing, connecting or refusing a method MUST NOT move, copy or delete exercises, plans, history, publications or any other content between accounts. A refusal MUST leave both accounts' methods, content and sessions exactly as they were.
- **FR-034**: Concurrent attempts to add one address or one Google identity to different accounts, or to create an account with it, MUST yield at most one holder.

**Account lifecycle**

- **FR-035**: Deleting the account MUST erase every sign-in method, every unused link and every pending addition or connect proof, and every freed method MUST then be usable to create a new account or be added to another one (as in 036 and 066 FR-029).
- **FR-036**: The data export MUST list each connected method with its address and the date it was added.
- **FR-037**: Reminders, tier, limits and every feature MUST be unchanged by which methods are connected; reminders go to the account's own address (FR-006).

**Operation and quality**

- **FR-038**: Logs, failure records and alerts for this flow MUST contain at most the internal user identifier and an outcome category, never an address, link, Google identifier, name or place.
- **FR-039**: Adding, removing, connecting, refusals and link requests MUST NOT be part of publications, plan copies or usage measurement.
- **FR-040**: Every scenario in this specification MUST be verifiable automatically with no real mailbox and no real Google account: messages captured as in 066 FR-032 and Google's sign-in replaced by the same stand-in the existing Google scenarios use in development and test builds only.
- **FR-041**: Every new or changed screen and state (the Sign-in methods screen, the add-email form and its answer, the removal confirmation, the "sign in to the account you asked from" page, the refusals, the changed Google-account page, the messages announced) MUST be fully usable by keyboard with visible focus, announce results and errors without moving focus away from the control in use, name every control, give targets of at least 44 points, show no information by color alone, work from 320 to 1920 points wide and respect reduced motion.
- **FR-042**: All text, including both messages, MUST come from the text catalog in Portuguese and English, with correct plurals and interpolation, no exclamation marks and no error codes.
- **FR-043**: The new screens and states MUST be documented in the design system with route and states, be built from the documented components, and appear in the screen registry.
- **FR-044**: Every existing Google sign-in scenario and every scenario of 066 MUST behave as before, except for the added "Connect" action of FR-025.

### Key Entities

- **Account**: The person's identity and content. Gains a set of one or two sign-in methods; its own address is that of its oldest connected method; display name, language and tier do not depend on any method.
- **Sign-in method**: One way into one account: the kind ("Google" or "Email"), the identifier (the Google identity, or the confirmed address), the address shown, the date added. At most one of each kind per account; each identifier belongs to at most one account.
- **Pending addition**: A short-lived, single-use step bound to one browser and one account, either "adding Google" or "connecting an address after opening its link"; expires in 15 minutes.
- **Sign-in link**: As in 066, gaining a purpose: signing in, or adding the address to the account that asked.
- **Change notice**: One message about an addition, removal or connection, sent to a distinct address the account knew.
- **Session**: As for Google and email; one per browser, revocable individually and, on removal of a method, all except the current one.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A person goes from the Sign-in methods screen to a newly added email method in 4 actions (press "Add", type the address, press send, press the link in the message), and to a newly added Google method in 2 (press "Add", complete Google's sign-in).
- **SC-002**: After any method is added, in 100% of checks the other method opens the same account with the same content and creates no second account.
- **SC-003**: Zero cases in checks, including concurrent ones, of an account left with no method, and 100% of removals of the only method refused with an explanation.
- **SC-004**: In 100% of checks of a refused addition (a method held by another account), both accounts' methods, content and sessions are identical before and after, and nothing about the other account is shown.
- **SC-005**: In 100% of checks every other session of an account is refused on its next server interaction after a method is removed, and the browser that removed it stays signed in.
- **SC-006**: In 95% of changes the notice is handed over for delivery within 1 minute; in 100% of checks no notice goes to the address just added, to a person other than the owner, or twice to one address.
- **SC-007**: A person who asked for an email link with an address held by a Google account completes the connection in 3 actions after the page (press "Connect", complete Google's sign-in, land on their destination), and in 100% of checks no email method is added without both proofs.
- **SC-008**: For any two addresses, one held by another account and one not, the screens and announced texts shown when the link is asked for are identical in both languages.
- **SC-009**: Every new screen passes keyboard, naming, 44-point and no-horizontal-scroll checks from 320 to 1920 points wide in both languages and both themes.
- **SC-010**: Every existing Google sign-in scenario and every email sign-in scenario still passes unchanged, apart from the added "Connect" action.

## Assumptions

- Email sign-in (066), Google sign-in (002 and 013), the sending service with background delivery (011-practice-habit/002, reused by 066), account deletion (036) and data export (035) are delivered; this feature reuses their rules for sessions, links, limits, destinations, messages and failures.
- Terms of use and privacy policy already cover accounts reached by either method; any wording change belongs to the legal documents.
- Accounts keep one address of their own (FR-006) for reminders and export; no new profile data is collected beyond the methods themselves.
- A person who has already lost their only working method cannot be helped by this feature; that stays a manual support case (source Q-3).
- Out of scope: merging the content of two existing accounts, recovering an account with no working method, two-step verification, other providers (Apple, passwords), changing an email method's address in place (remove and add instead), and changing the display name.
