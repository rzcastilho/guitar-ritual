# Feature Specification: Sign in with Email

**Feature Branch**: `feature/066-email-sign-in`

**Created**: 2026-12-30

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/012-sign-in-options/001-email-sign-in.md (id 001, email-sign-in)."

## Clarifications

### Session 2026-12-30 (specify)

Each entry is marked **Derived** (settled by a cited source) or **Default** (no source settles it; a conventional, constitution-consistent choice that can change without redesign).

- Q: Is email allowed as an identity method? → A: **Derived** (constitution 1.9.0, Technology Stack "Identity" and Principle IV). From wave 012 the product accepts a single-use, expiring email link, stored only as a hash. An account has one or more sign-in methods, each identified by method plus provider identifier; for the email method that identifier is the confirmed address. Accounts are never matched or merged by email alone.
- Q: Which words describe the link's life? → A: **Derived** (breakdown prompt). The link works once and expires 15 minutes after it was asked for.
- Q: How many links may be asked for? → A: **Default.** At most 5 links per address and 20 per place (network origin) in any rolling hour, and at most one link per address every 60 seconds. These are configuration values. The limits apply the same way to addresses with and without an account, so a refusal never reveals an account.
- Q: What happens to an older link when a newer one is asked for? → A: **Default.** Only the newest link for an address works; every older one then shows the "expired or already used" page. This keeps at most one live credential per address.
- Q: When is a link "opened on the same device"? → A: **Default.** When the browser that opens the link is the browser that asked for it. Any other browser, such as a phone mail app's built-in browser or a link-scanning service, is a different device and gets the confirmation step, so a scanner that only loads the page never uses up the link.
- Q: What does the first sign-in with a new address do? → A: **Default.** Opening the link creates the account holding only the confirmed address and signs the person in, but every internal screen leads to a "Choose your display name" step until a name is saved. The account has no name until then, and nobody else can see it.
- Q: What is a valid display name? → A: **Default.** 1 to 60 characters after trimming spaces, shown as plain text, and not shaped like an email address (a value with "@" and a dot after it is refused), because the name appears on published plans and the email must never be shown.
- Q: Where does the person land after the link? → A: **Derived** (spec 002 FR-008). On the page they tried to open when asked for the link or, with none, on the Plan. The destination is saved with the request and has to be a same-site internal screen; anything else is ignored.
- Q: What does an email account's menu show? → A: **Default.** Same as Google's: neutral photo placeholder (the display name is its accessible name), name, the account's own email, the method ("Email") and "Sign out". The email is visible only to its owner.

### Session 2026-12-30 (clarify)

- Q: An address can be held both by an email account and by a Google account (the Google account was created later with the same address, see Edge Cases). Which wins when a link for it is opened? → A: **Default** (constitution Technology Stack "Identity": an account is identified by method + provider identifier). The email-method account always wins: FR-020 applies whenever an account with the "Email" method and that address exists. FR-021 applies only when no email-method account holds the address and at least one Google account's stored email equals it. Testable: with both accounts present, opening the link signs into the email account and no "Continue with Google" page appears.
- Q: How is "held by an account created with Google" decided? → A: **Default.** The Google account's currently stored email, trimmed and compared in lower case with the normalized address (FR-005). Google sign-in keeps refreshing that stored email as it does today; no other matching (no "+" or dot removal).
- Q: When is that decided, and what happens to the link? → A: **Default.** Only when the link is used: in the same browser on opening, in another browser only after "Sign in on this device" is pressed, so a page load reveals nothing (FR-016). Showing the Google-account page uses the link up; asking again needs a new link.
- Q: Does a later Google sign-in with an address already held by an email account change? → A: **Derived** (FR-037, constitution "MUST NOT be matched or merged by email alone"). No. The Google flow is unchanged and creates or opens the Google account by its provider identifier; connecting the two is feature 002.
- Q: Which requests count toward the limits? → A: **Default** (convention: count work done, not refusals, so a refused person is not locked out for longer). Only accepted requests, those for which a message is queued, count toward the per-address and per-place windows and start the 60-second wait. Malformed addresses and refused requests count toward nothing. The checks run in this order: address format (FR-005), then the limits (FR-025), then sending.
- Q: How is the wait in a refusal worded when several limits apply? → A: **Default.** The longest remaining wait is shown. Minutes are rounded up and never shown as 0; under 60 seconds it is shown in seconds, rounded up.
- Q: What is "one place"? → A: **Default.** The network address the request arrives from as the application sees it after the deployment's trusted proxy handling; the plan fixes how it is read. Only its one-way hash is kept (FR-027).
- Q: Which language is a new email account given? → A: **Derived** (current Google sign-in behavior, 034). The interface language detected when the link is used, stored on creation only; an existing account keeps its language. The message's language follows FR-011.
- Q: Which screens does the display name step block? → A: **Default.** Only screens that need a signed-in account. Public pages (landing, public gallery, public plan pages, terms, privacy) stay reachable as for a signed-out visitor; every signed-in screen, including export and account deletion, leads to the name step, and only "Sign out" is offered beside it.
- Q: Must display names be unique, and can they be changed later? → A: **Default.** Not unique: two accounts may share a name, as Google names may. Changing the name after it is saved is out of scope for this feature.
- Q: Where does "a way to leave" on the confirmation page go? → A: **Default.** To the landing page, signed out. The link stays usable until its 15 minutes end.
- Q: Is creating an email account counted in usage measurement? → A: **Default** (feature 029). Yes, exactly as a Google account creation is counted, with no method recorded. FR-033 still excludes link requests, openings and refusals.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Return to my account with an emailed link (Priority: P1)

A person who already has an email account opens the sign-in screen, types their address, presses the send button, opens the message and presses its link in the same browser. They are signed in and land on the page they originally wanted.

**Why this priority**: This is the whole point of the feature: a second way in that needs no Google account and no password.

**Independent Test**: With an existing email account, open a restricted address while signed out, request a link on the sign-in screen, read the captured message, open its link in the same browser and check the person lands on the restricted address, signed in.

**Acceptance Scenarios**:

1. **Given** a signed-out visitor who was sent to sign-in from a restricted address, **When** they ask for a link for their address and open it in the same browser within 15 minutes, **Then** they are signed in and land on that address.
2. **Given** a signed-out visitor with no destination, **When** they open the link, **Then** they land on the Plan.
3. **Given** a signed-in session started by link, **When** the person closes the browser and comes back within 14 days, **Then** they are still signed in, as with Google.
4. **Given** a signed-in person, **When** they press "Sign out", **Then** only that browser's session ends and the sign-in screen offers both ways in again.

---

### User Story 2 - Create my account with a new address (Priority: P1)

A person who has never used the product asks for a link with their address, opens it and is asked for a display name, which other people see on published plans. After saving it they land where they wanted.

**Why this priority**: Without it nobody can start with email; the first link has to be enough to begin.

**Independent Test**: Request a link for an address with no account, open it, check that the only reachable screen is the name step, save a valid name and check the account menu and a published plan show the name and never the address.

**Acceptance Scenarios**:

1. **Given** an address with no account, **When** its link is opened in time, **Then** one account is created for that address, the person is signed in and shown the "Choose your display name" step.
2. **Given** the name step, **When** the person saves a valid name, **Then** they land on their destination (or the Plan) and the name is what other people see.
3. **Given** the name step, **When** the person saves an empty name, a name longer than 60 characters or a name shaped like an email address, **Then** nothing is saved and the screen says what to fix.
4. **Given** an account still waiting for its name, **When** the person opens any screen that needs a signed-in account, **Then** they are led back to the name step, and "Sign out" stays available; public pages still open as for a signed-out visitor.
5. **Given** two links for the same new address opened at the same moment in two tabs, **When** both are processed, **Then** at most one account exists for the address.

---

### User Story 3 - Understand a link that no longer works (Priority: P1)

A person opens a link that is more than 15 minutes old, was already used, or was replaced by a newer one. A page says the link no longer works and offers to send another.

**Why this priority**: Single-use, short-lived links will often fail on real mailboxes; the person needs a one-step way out.

**Independent Test**: Open a link twice, open a link after 15 minutes, and open an older link after asking for a newer one; each time the page shows the same message and a working "Send me another link" action.

**Acceptance Scenarios**:

1. **Given** a link used once, **When** it is opened again, **Then** the page says the link has expired or was already used and offers to send another, and nobody is signed in by it.
2. **Given** a link asked for 15 minutes ago, **When** it is opened, **Then** the same page is shown.
3. **Given** two links asked for the same address, **When** the older one is opened, **Then** the same page is shown and the newer link still works.
4. **Given** that page, **When** the person presses "Send me another link", **Then** they reach the sign-in screen with the email field ready and the reason noted.
5. **Given** a malformed or invented link address, **When** it is opened, **Then** the same page is shown, which says nothing about any address or account.

---

### User Story 4 - Never end up with two accounts for one person (Priority: P2)

A person whose address already belongs to an account created with Google asks for an email link and opens it. No second account is created; the page tells them to continue with Google.

**Why this priority**: It protects people from losing their plans and history to a duplicate, and keeps accounts from being merged without proof of both methods (002 handles connecting).

**Independent Test**: With a Google account whose stored email is `a@example.com`, request and open a link for that address, and check no account was added, nobody was signed in, and a "Continue with Google" action is offered.

**Acceptance Scenarios**:

1. **Given** an account created with Google that holds the address, **When** a link for that address is opened, **Then** the page says the address belongs to an account that signs in with Google, offers "Continue with Google", signs nobody in and creates nothing.
2. **Given** that page, **When** the person continues with Google, **Then** the normal Google flow runs and they reach their destination.
3. **Given** the address in different letter case or with surrounding spaces, **When** it is typed, **Then** it is treated as the same address.
4. **Given** an address held both by an email account and by a Google account, **When** its link is opened, **Then** the email account is signed in and the Google-account page is not shown.
5. **Given** the Google-account page was shown, **When** the same link is opened again, **Then** the expired page of User Story 3 is shown.

---

### User Story 5 - Sign in on a different device from the one that asked (Priority: P2)

A person asks for a link on a laptop and opens it on a phone. The phone shows a confirmation page and is signed in only after the person presses its button.

**Why this priority**: Signing in a device the person did not start from is a risk (someone forwarding or a scanner opening the message); an explicit press keeps the link safe without blocking the common phone case.

**Independent Test**: Ask for a link in one browser, open it in another, check the second browser is not signed in until it presses the confirm button, and check that loading the page without pressing leaves the link usable.

**Acceptance Scenarios**:

1. **Given** a link asked for in browser A, **When** browser B opens it, **Then** B shows a confirmation page with a "Sign in on this device" button and a way to close without signing in, and shows no address or name.
2. **Given** that page, **When** B presses the button, **Then** B is signed in as in User Stories 1 or 2, the link is used up and A is not signed in by it.
3. **Given** that page, **When** B only loads it, **Then** the link is not used up and can still be confirmed within its 15 minutes.
4. **Given** that page, **When** the person walks away, **Then** nothing changes and the link expires on time.

---

### User Story 6 - Same answer for every address (Priority: P2)

Whoever asks for a link sees the same screen and the same wording whether or not the address has an account, so the screen cannot be used to find out who uses the product.

**Why this priority**: Privacy of other people's accounts (Principle IV); also keeps the first request easy to understand.

**Independent Test**: Request a link for an existing address and for an address with no account and compare the screens element by element.

**Acceptance Scenarios**:

1. **Given** any well-formed address, **When** a link is asked for, **Then** the screen says that if the address can receive mail a message with a link is on its way, that the link works once for 15 minutes, and offers "Use another address" and "Send again" (after 60 seconds).
2. **Given** an address that is not well-formed, **When** the form is sent, **Then** the screen asks for a valid address and sends nothing.
3. **Given** an address with no account, **When** a link is requested, **Then** a message is still sent and opening it creates the account (User Story 2).

---

### User Story 7 - Too many requests are refused with a clear message (Priority: P2)

When links are asked for too often for one address or from one place, further requests are refused for a while. The screen says so plainly and says when to try again.

**Why this priority**: Stops the screen from being used to flood someone's mailbox or to guess at accounts.

**Independent Test**: Ask for 6 links for one address in an hour and for 21 from one place in an hour, and check the extra requests send nothing and show the message.

**Acceptance Scenarios**:

1. **Given** 5 links already asked for one address in the last hour, **When** another is asked for, **Then** no message is sent and the screen says too many links were asked for, with the number of minutes until the next one can be asked for.
2. **Given** 20 requests from one place in the last hour, **When** another comes from it, **Then** the same refusal applies whatever the address.
3. **Given** a link asked for less than 60 seconds ago for the same address, **When** "Send again" is pressed, **Then** it is not available yet and shows the remaining seconds.
4. **Given** the wait is over, **When** a link is asked for again, **Then** it is sent normally.
5. **Given** a refusal, **When** the screen is compared with one for an unknown address under the same limit, **Then** both are identical.

---

### User Story 8 - Everything else works as with Google (Priority: P2)

An email account can sign out, stay signed in, export its data and delete the account like a Google account, and has the same free and Pro rights.

**Why this priority**: People should not lose control of their data because of how they signed in.

**Independent Test**: With an email account, export data, check it holds the method and the address; delete the account and check nothing about it remains and links for the address start a new account.

**Acceptance Scenarios**:

1. **Given** an email account, **When** the person exports their data, **Then** the export includes the account's name, the method "Email" and its address, as the Google export does for its provider values.
2. **Given** an email account, **When** the person deletes the account, **Then** all its data is erased as for any account, any unused link for its address stops working, and a later link for that address starts a new account.
3. **Given** an email account with reminders turned on, **When** a reminder is due, **Then** it goes to the account's address under the same rules as for Google accounts.
4. **Given** an email account and a Google account, **When** each uses the product, **Then** both have the same features, tier and limits.

### Edge Cases

- A link is opened while the sending service was slow and the message arrives after 15 minutes: the page says it has expired; the person asks again.
- The address has leading or trailing spaces or capital letters: it is trimmed and compared in lower case; no other change (no removal of "+" parts or dots).
- The address is longer than 254 characters or has no "@": the form asks for a valid address and sends nothing.
- The visitor is already signed in and opens the sign-in screen or a link: they are sent to the Plan (or their destination) without using the link; the link stays usable until its time ends.
- The visitor asks for a link from a restricted address and then opens the link from a different device: the destination still applies after confirmation, if it is a same-site internal screen.
- A destination is absolute, protocol-relative, malformed, or the sign-in or sign-out address: it is ignored and the Plan is used.
- Two different people ask for links for the same address within a minute: the second request is refused by the 60-second rule; the newest valid link is the only one that works.
- The sending service fails: the request is retried without duplicating the link (if an earlier attempt's answer was lost and a second message arrives, only the newest link works, FR-012); the screen still shows the neutral answer, and nothing in practice or on other screens changes.
- The device is offline when "Send me a link" is pressed: the screen says a connection is needed and keeps the typed address.
- A link is opened by a mail provider's scanner: it only loads the page; the link is not used up (see User Story 5).
- A person with an email account later signs in with Google using the same address: this is another account, since accounts are not matched by email alone and the Google flow is unchanged (FR-037); connecting them belongs to feature 002 of this wave. Later email links for that address keep opening the email account (FR-020).
- The display name step is abandoned: the account exists with no visible name; signing in again (a new link) leads back to the same step.
- The person deletes an email account and asks for a link for the same address: a new, empty account is created at the name step.
- Many open tabs sign out and in: each browser's session is independent, as with Google.

## Requirements *(mandatory)*

### Functional Requirements

**The sign-in screen**

- **FR-001**: The sign-in screen MUST keep every element it has for Google (introduction, terms of use and privacy links, account-data statement, the "Sign in with Google" button and its notices) and MUST add a second option below it, separated by a divider reading "or": an email field and a "Send me a link" button.
- **FR-002**: The email field MUST have a visible label, accept the address typed or pasted, and keep its content after any refusal or error. The screen MUST say that the link signs the person in with no password, works once and lasts 15 minutes, and MUST say that the address is never shown to other people.
- **FR-003**: Asking for a link MUST NOT require registration, a password, or any other field.
- **FR-004**: When the screen is opened by a restricted address, the restricted notice and the destination MUST apply to both ways in.

**Asking for a link**

- **FR-005**: An address MUST be trimmed, compared in lower case and accepted only if it is well formed and not longer than 254 characters. Otherwise the screen MUST ask for a valid address and send nothing.
- **FR-006**: For every accepted request the screen MUST show the same neutral answer, whether or not the address has an account of any kind: that if the address can receive mail, a message with a link is on its way, that it works once for 15 minutes, with "Use another address" and "Send again".
- **FR-007**: A message MUST be sent for every accepted, non-throttled request, including addresses with no account and addresses whose account was created with Google.
- **FR-008**: The destination, if any, MUST be saved with the request and re-validated as a same-site internal screen when used (as in the Google flow).
- **FR-009**: Asking for a new link for an address MUST make every older link for that address stop working.

**The message**

- **FR-010**: The message MUST contain one button-style link, the sentence that it works once and for 15 minutes, a sentence that it can be ignored if the person did not ask for it, and the product name. It MUST contain no marketing content, no display name, no information about any account, and no other link than the product's terms of use and privacy policy.
- **FR-011**: The message MUST be written in the language the browser asked for when the link was requested (the same rule on the sign-in screen), with the same wording whether or not an account exists.
- **FR-012**: The message MUST be handed to the sending service within 1 minute in normal operation. A sending failure MUST be retried without duplicating the link: a retry never leaves more than one working link for the request, and a second message can reach the person only when the sending service's answer to an earlier attempt was lost, in which case only the newest message's link works; a message that cannot be handed over within 15 minutes is dropped, and nothing is shown to the person beyond the neutral answer.
- **FR-013**: The link MUST be personal, impossible to guess or derive from the address, and MUST be stored only in a form from which the link cannot be rebuilt.

**Opening a link**

- **FR-014**: A link MUST work once and only for 15 minutes after the request it belongs to, and MUST be refused if a newer link was asked for the same address. Concurrent attempts to use the same link MUST sign in at most one.
- **FR-015**: A link opened in the browser that asked for it, in time, MUST at once sign that browser in, as a new session of the same lifetime as a Google session (14 days without activity, with renewal as in 002 FR-012), and send the person to the saved destination or the Plan.
- **FR-016**: A link opened in any other browser MUST first show a confirmation page with a "Sign in on this device" button and a way to leave, which goes to the landing page signed out and leaves the link usable. Loading that page MUST NOT use up the link and MUST NOT decide which of FR-019 to FR-021 applies; pressing the button MUST sign that browser in as in FR-015. The page MUST show no address, name or other account data. The browser that asked MUST NOT be signed in by the confirmation.
- **FR-017**: A link that is expired, used, replaced or unknown MUST show one page that says the link has expired or was already used and offers "Send me another link". The page MUST NOT say which of those applies, whether an address or account exists, or show any address. The offer MUST lead to the sign-in screen with the email field ready.
- **FR-018**: A signed-in browser opening a link MUST be sent on to the destination or the Plan without using the link.

**Accounts**

- **FR-019**: A link for an address held by no account of any method MUST create one, identified by the method "Email" plus the confirmed address, holding that address, the method, language (the interface language detected when the link is used), creation time and last access, and nothing more. Its creation MUST be counted in usage measurement as a Google account creation is. The first sign-in MUST then lead to the display name step.
- **FR-020**: A link for an address that belongs to an account with the "Email" method MUST sign that account in and update its last access. This applies even when a Google account also holds the address.
- **FR-021**: A link for an address that no email-method account holds, but that equals (trimmed, lower case) the stored email of an account created with Google, MUST use up the link, create no account, sign nobody in, and show a page that says the address belongs to an account that signs in with Google, with a "Continue with Google" action that starts the normal Google flow with the same destination. The accounts MUST NOT be merged or matched by address alone; connecting them is outside this feature.
- **FR-022**: Concurrent first sign-ins for one address MUST yield exactly one account.
- **FR-023**: The display name step MUST ask for one name of 1 to 60 characters after trimming, MUST refuse an empty name, a longer name or one shaped like an email address, and MUST show the name as plain text everywhere it appears. Names need not be unique. Until a name is saved, every screen that needs a signed-in account (export and account deletion included) MUST lead to this step and only "Sign out" MUST be available beside it; public pages stay reachable as for a signed-out visitor. After saving, the person MUST go to the saved destination or the Plan.
- **FR-024**: The account's email MUST NOT be shown to other people in any place: publications, the gallery, reports, or any message sent to someone else. Only the account's own menu and own data export show it.

**Limits**

- **FR-025**: The product MUST refuse, with no message sent, a request that would be the sixth for an address in the last rolling hour, the twenty-first from one place in the last rolling hour, or that comes less than 60 seconds after the last one for the same address. Only accepted requests (a message queued) count toward these limits; malformed and refused requests count toward nothing. The format check (FR-005) runs before the limits. "One place" is the request's network address as the application sees it behind the deployment's trusted proxies. The values MUST be configurable.
- **FR-026**: A refusal MUST say that too many links were asked for, and in how many minutes (or seconds for the 60-second rule) another can be asked for, in plain words with no code. When several limits apply, the longest wait is shown; minutes and seconds are rounded up and never shown as 0. It MUST look and read the same for addresses with and without an account.
- **FR-027**: The records kept for these limits MUST NOT allow the address or place to be read back, MUST hold only what counting needs, and MUST be erased within one hour after the window they serve ends.

**Session, data and operation**

- **FR-028**: Signing out, session expiry, non-cacheable internal screens and the account menu MUST behave as for Google accounts (002 FR-009 to FR-012), showing the method "Email" and the account's address.
- **FR-029**: The data export of an email account MUST include its name, method and address. Deleting the account MUST erase it as for any account, and MUST also erase every pending link and limit record tied to its address.
- **FR-030**: Email accounts MUST have the same tier, limits, reminders and features as Google accounts, with no feature depending on the method. A failure of the sending service MUST NOT interrupt a practice session, queued practice facts or any other screen.
- **FR-031**: Logs, failure records and alerts for this flow MUST contain at most the internal user identifier and an outcome category, never the address, the link, the name or the place.
- **FR-032**: Every scenario in this specification MUST be verifiable automatically with no real mailbox: messages sent in development and test builds MUST be capturable, and in production builds that capture MUST answer "not found" and MUST NOT be selectable by configuration. When the sending service has no credentials, production MUST still boot and serve every other page, and the missing configuration MUST be logged once at startup.
- **FR-033**: Links opened or ignored, link requests and refusals MUST NOT be part of publications, plan copies or usage measurement.

**Quality**

- **FR-034**: Every new or changed screen (the sign-in card, the "check your email" answer, the refusal, the confirmation page, the expired page, the Google-account page, the name step) MUST be fully usable by keyboard with visible focus, announce its result or error to assistive technology without moving focus away from the control in use, name every control, give targets of at least 44 points, show no information by color alone, work from 320 to 1920 points wide and respect reduced motion.
- **FR-035**: All text, including the message, MUST come from the text catalog in Portuguese and English, with correct plurals for minutes and seconds, no exclamation marks and no error codes.
- **FR-036**: The new screens and states MUST be documented in the design system with route and states, be built from the documented components, and appear in the screen registry.
- **FR-037**: Pressing the Google button, and every Google scenario of 002 and 013, MUST behave exactly as before this feature.

### Key Entities

- **Account**: The person's identity in the product. Gains the notion of the sign-in method that created it ("Google" or "Email") and, for email accounts, the confirmed address as its provider identifier; display name; language; creation time; last access. May wait for a display name.
- **Sign-in link**: A single-use credential for one address, with request time, expiry (15 minutes), the destination to return to, the browser that asked for it, whether it was used or replaced, stored only as a one-way hash.
- **Link request record**: A short-lived count of requests per address and per place, used only to apply the limits; erased after the window.
- **Session**: As for Google; one per browser, revocable individually.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A person with a working mailbox goes from the sign-in screen to signed in with 3 actions (type the address, press send, press the link in the message), and a new person adds only the display name step.
- **SC-002**: In 95% of requests the message is handed over for delivery within 1 minute.
- **SC-003**: In automated checks, 100% of links opened a second time, after 15 minutes, or after a newer one was asked for are refused, and no link signs in more than one browser.
- **SC-004**: For any two addresses, one with an account and one without, the screens shown after asking are identical in every visible element and in every announced text, in both languages.
- **SC-005**: The sixth link asked for one address in one hour and the twenty-first from one place in one hour are refused in 100% of checks; a person who asks 5 or fewer times in an hour is never refused except by the 60-second rule.
- **SC-006**: Zero cases in checks of two accounts for one address, of an email link signing into a Google account, and of an email address appearing on any screen a different person can open.
- **SC-007**: A person who opens the link in a different browser stays signed out until pressing the confirmation button in 100% of checks, and a page load alone leaves the link usable in 100% of checks.
- **SC-008**: Every new screen passes keyboard, naming, 44-point and no-horizontal-scroll checks from 320 to 1920 points wide in both languages and both themes.
- **SC-009**: Every existing Google sign-in scenario still passes unchanged.

## Assumptions

- The sending service and the mechanism for sending mail from background work delivered by the practice reminders feature (011-practice-habit/002) are available; this feature reuses them and adds no new mail provider.
- Google sign-in (001-mvp/002) and the sign-in screen (013) are delivered; the sign-in session rules, restricted-area notice and same-site destination rules are reused as they are.
- The terms of use and privacy policy already cover accounts without Google; the agreement line on the sign-in card applies to both ways in. Any wording change belongs to the legal documents, not to this feature.
- A person with an email account and a person with a Google account who share an address are two accounts until feature 002 lets them be connected, and the product tells the Google-account holder to continue with Google rather than creating a duplicate.
- The browser that asked for a link is recognized by a value kept in that browser for up to 15 minutes. If the browser keeps no such value, every opening counts as a different device and gets the confirmation step.
- A person with an abandoned, nameless account (the link was used but no name given) is not treated specially; a new link leads to the same step, and these accounts need no automatic cleanup in this feature.
- The sign-in screen's existing registry row, pictures and design-system components are extended; any new component or state is documented in `docs/system-design/` by this feature.
- Out of scope: passwords, Apple or other providers, connecting two sign-in methods to one account (002), changing the address of an email account, changing the display name after it is saved, and email sign-in through a one-time code typed in the page.
