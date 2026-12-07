# Feature Specification: Google Sign-In

**Feature Branch**: `feature/002-google-sign-in`

**Created**: 2026-12-07

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/001-mvp/002-google-sign-in.md (id 002, google-sign-in)."

## Clarifications

### Session 2026-12-07 (clarify reviewer)

Each entry is marked **Derived** (settled by a cited source) or **Default** (no source settles it; conventional, constitution-consistent choice). Defaults are configuration values or local edge handling and can be changed without redesign.

- Q: What else must the sign-in screen keep showing? → A: **Derived** (product FR-1.1, FR-1.2, NFR-8.2, skeleton FR-002/FR-003). The introduction and the working links to the terms of use and the privacy policy delivered by the skeleton stay on the sign-in screen, now alongside the single "Sign in with Google" button and the account-data statement. The button follows Google's brand guidelines (INT-1) and its label comes from the text catalog.
- Q: Does the button change after a provider failure, not only after a cancel? → A: **Derived** (product FR-1.8). After "Couldn't sign in" the button also reads "Try again with Google", same as after "Sign-in canceled".
- Q: How are outcome notices presented to assistive technology? → A: **Derived** (NFR-5.9, Principle V). Every outcome notice (canceled, couldn't sign in, window blocked, restricted area) is announced to assistive technologies without moving focus away from the button, and all of its text comes from the pt-BR catalog (skeleton FR-010).
- Q: What if the person declines at Google's own consent screen? → A: **Default.** Declining at Google is a user choice, so it is handled as a cancel: "Sign-in canceled", nothing changed, button "Try again with Google". "Couldn't sign in" is reserved for refusal or unavailability on Google's side, invalid or rejected results, and expired attempts. Rationale: the message says what happened (Principle I) and does not tell a person who chose to stop to check their connection.
- Q: How long is the inactivity period, and what counts as activity? → A: **Default.** **14 days** of inactivity, set by configuration. Activity is any request or interaction a signed-in screen sends to the server. Each one renews the session, with at most one renewal write per hour. There is no absolute maximum lifetime. Rationale: practice timing runs on the device with few server calls (Principle II), so a short timeout (for example 30 minutes) would expire sessions in the middle of normal practice. 14 days is a common consumer default. Testable: a session last active 14 days + 1 minute ago is expired; one last active 13 days ago is valid, and acting renews it.
- Q: How is "expiry during use" detected on an already-open screen? → A: **Default.** The check happens on the user's next interaction with the server, or when an open screen reconnects. An expired session then sends the user to sign-in with the restricted-area notice and remembers the screen they were on. No background timer signs a person out while the screen is idle.
- Q: Who receives the failure alert, at what threshold, and how? → A: **Default.** The failures counted are provider refusal or unavailability, rejected results (forged, replayed, mismatched, expired) and errors while creating or recognizing the account. User cancels, declines and blocked windows are not counted. When **more than 10 counted failures happen in a rolling 15-minute window**, the system emits **one** team alert. The alert is a distinctly tagged, error-level operational event in the application's operational log, which the team's monitoring watches (the team channel is still undefined, Q-1). No further alert is sent until the count has stayed at or below the threshold for a full window. Threshold and window are configuration values. Testable: 11 counted failures in 15 minutes produce exactly one alert; 10 produce none; cancels never count.
- Q: What may sign-in logs and alerts contain? → A: **Derived** (NFR-7.2, Principle IV). Sign-in events, failures and alerts contain at most the internal user identifier and the outcome category, never email, name, photo address, provider identifier or provider tokens.
- Q: Which provider data is refreshed on later sign-ins? → A: **Default** (extends product FR-1.5, which names name and photo). Name, photo **and email** are refreshed on every successful sign-in, so the account menu never shows the owner a stale address. Identity remains provider + provider identifier only. The email is never used for matching, and changing it never creates or merges accounts.
- Q: What if Google omits name, email or photo, or sends a photo address that is not secure? → A: **Default.** Missing photo, or a photo address that is not secure (not `https`): the account is created or refreshed without a photo, and the menu shows a neutral placeholder with the user's name as its accessible name. Missing or blank name: the generic display name from catalog key `account.default_name` is used. The email is never used as a fallback name, because the name appears to other users (NFR-4.2). Missing email: the attempt fails with "Couldn't sign in" and no account is created, because email is one of the three required values (FR-1.5). The provider's email-verified flag is not checked, because email is not used for identity.
- Q: What does the account hold beyond the three provider values? → A: **Derived** (DM-1, Principle IV). It holds internal identifier, provider (single value "Google"), provider identifier, display name, email, photo address, language, creation time and last access. Nothing else is requested from or stored from Google, and no provider tokens are kept after sign-in completes. Language is set to Brazilian Portuguese at creation, the only shipped language (skeleton FR-010); switching it belongs to wave 005. Last access is updated on every successful sign-in and session renewal. The active-plan reference belongs to the plan features.
- Q: What counts as a valid destination after sign-in? → A: **Default** (product FR-1.6, open-redirect convention). It is the address of an internal screen of this product (a same-site path, with its query string), remembered only for the page the visitor actually tried to open. Anything else falls back to the Plan, silently: absolute addresses, other sites, protocol-relative addresses, malformed values, the sign-in screen itself, or the sign-out address.
- Q: What happens with repeated button presses or a slow attempt? → A: **Default.** While a provider window is open, pressing the button again brings that window to the front and does not start a second attempt. Only the most recent attempt on the device is valid. An attempt not completed within **10 minutes** expires: a late result is rejected with "Couldn't sign in" and no session starts. Concurrent first sign-ins for the same Google identity always end with exactly one account.
- Q: How does a second tab showing the sign-in screen react to a sign-in in another tab of the same browser? → A: **Default.** Without a reload, it proceeds to the Plan, at the latest when that tab regains focus. Testable: after sign-in in tab A, focusing tab B shows the Plan.
- Q: How does sign-out behave on the same device and across devices? → A: **Default** (product FR-1.10, NFR-3.4). Each sign-in creates an independent session for that browser. "Sign out" revokes only that session on the server, so a copied cookie cannot be reused. Other open tabs of the same browser lose access on their next server interaction and go to sign-in. Sessions on other devices are unaffected. After sign-out the sign-in screen is shown without the restricted-area notice. Back-button or direct visits to internal addresses go to sign-in with the notice, and internal content is never served from cache (responses for internal screens are marked non-cacheable).
- Q: What happens to the sign-in screen and the terms/privacy pages when the user is already signed in? → A: **Default.** Opening the sign-in screen while signed in goes straight to the Plan. The terms and privacy pages, the health check and the not-found page stay reachable whether signed in or not.
- Q: How are pending device changes handled across expiry, given no producer exists yet? → A: **Derived + Default** (Principle I, Principle II, EC-1.4/EC-1.5; the offline queue arrives with the practice features, 006/008). This feature guarantees four things. (a) Neither expiry, re-sign-in nor sign-out clears data stored on the device. (b) After re-sign-in, the device is again signed in as the same user and returns to the screen it was on, so queued facts can be resent. (c) The server accepts durable facts only from the signed-in owner, and facts queued under one account are never sent under another account on the same device. They wait until their owner signs in again. (d) Sending and de-duplication of the facts themselves are verified by the features that produce them. In this feature, acceptance scenario US5-4 is verified as (a)+(b).
- Q: How is the simulated Google kept away from the published product, and what happens in production before real credentials exist? → A: **Default** (FR-019/FR-020; README manual items say production goes live before the production OAuth client exists). The simulated provider and its addresses exist only in development and test builds. In a production build its addresses answer "not found" and it cannot be selected by configuration. If production starts without Google credentials, it still boots and serves every other page and the health check. A sign-in attempt then ends in "Couldn't sign in", is counted toward the alert, and the missing configuration is logged at error level once at startup.
- Q: Minimum age (Q-12) and account merging / lost-account recovery (Q-3)? → A: **Derived** (breakdown open questions and scope boundary). Out of scope. No age gate and no merge or recovery path is built. The identity model (provider + provider identifier) already allows a second provider later.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - First sign-in with Google and landing on the Plan (Priority: P1)

A guitarist opens Guitar Ritual for the first time. The sign-in screen offers a single "Sign in with Google" button and explains that access uses a social account (Google only, for now) and that the product uses only name, email and photo. They click the button, Google opens in a separate window, they confirm, and the sign-in screen, which stayed open behind, reacts by itself and takes them to the Plan. No registration and no password are involved. On the very first confirmed sign-in, the account is created from name, email and photo.

**Why this priority**: Without sign-in, nothing else in the product is reachable. It is the entry point for every user and every later feature.

**Independent Test**: Against a simulated Google, open the sign-in screen, press the button, confirm in the simulated provider window, and verify the person ends up on the Plan with an account that holds the three values.

**Acceptance Scenarios**:

1. **Given** a visitor with no account on the sign-in screen, **When** they press "Sign in with Google" and confirm in the provider window, **Then** an account is created with name, email and photo, and the screen moves to the Plan without a manual reload.
2. **Given** a visitor on the sign-in screen, **When** they view it, **Then** they see the introduction, exactly one sign-in button, the statement that only Google is supported for now, the statement that only name, email and photo are used, and working links to the terms of use and the privacy policy.
3. **Given** an existing user whose name or photo changed at Google, **When** they sign in again, **Then** the same account is recognized (by provider plus provider identifier) and the stored name, photo and email are refreshed, with no second account created.
4. **Given** an existing user whose email changed at Google, **When** they sign in again, **Then** they still reach their same account, not a new one, and the menu shows the new email.
5. **Given** a signed-in user, **When** another user views anything that shows them, **Then** their email is never shown.

---

### User Story 2 - Restricted areas and return to the intended screen (Priority: P1)

Internal screens are available only to signed-in users. A signed-out visitor who opens an internal address (for example the Plan) is sent to the sign-in screen with a restricted-area notice, and after signing in lands on the screen they tried to open. With no particular destination, they land on the Plan.

**Why this priority**: Gating the product is the purpose of sign-in; the return-to-destination behavior is what makes it feel seamless.

**Independent Test**: As a signed-out visitor open the Plan address, verify redirection with the notice, sign in via the simulated Google, and verify landing on the Plan; repeat with another internal address and with the sign-in screen opened directly.

**Acceptance Scenarios**:

1. **Given** a signed-out visitor, **When** they open the Plan address, **Then** they are taken to the sign-in screen with the restricted-area notice.
2. **Given** that visitor on the sign-in screen, **When** they complete sign-in, **Then** they land on the Plan.
3. **Given** a signed-out visitor who tried to open another internal screen, **When** they sign in, **Then** they land on that screen.
4. **Given** a visitor who opened the sign-in screen directly, **When** they sign in, **Then** they land on the Plan.
5. **Given** an already signed-in user, **When** they open the sign-in screen, **Then** they are taken onward to the Plan rather than asked to sign in again.

---

### User Story 3 - Account menu and sign-out (Priority: P2)

Every internal screen shows an account menu at the top with the user's photo and name. Opening it shows photo, name, email, the provider ("Google") and a "Sign out" action. It closes on a second click on the trigger, a click outside, or Esc. "Sign out" ends the sign-in session on this device only; afterwards internal screens are no longer reachable without signing in again.

**Why this priority**: Users need visible identity and a way to end their session, especially on shared devices. It is not needed for the first sign-in to work.

**Independent Test**: Sign in, open any internal screen, open the menu and check contents, close it three ways, then sign out and verify internal addresses redirect to sign-in.

**Acceptance Scenarios**:

1. **Given** a signed-in user on any internal screen, **When** they look at the top, **Then** they see their photo and name in the account menu.
2. **Given** the menu is closed, **When** the user opens it, **Then** it shows photo, name, email, provider and a "Sign out" action.
3. **Given** the menu is open, **When** the user clicks the trigger again, clicks outside it, or presses Esc, **Then** it closes.
4. **Given** the menu is open, **When** the user chooses "Sign out", **Then** the session on this device ends (revoked on the server) and they are taken to the sign-in screen without the restricted-area notice; other open tabs of the same browser go to sign-in on their next server interaction.
5. **Given** a user signed in on two devices, **When** they sign out on one, **Then** the other device stays signed in.
6. **Given** a signed-out device, **When** the user uses the browser's back button or opens an internal address, **Then** they are sent to sign-in and no internal content is shown.

---

### User Story 4 - Sign-in problems are explained and recoverable (Priority: P2)

When sign-in does not complete, the sign-in screen says what happened and what to do, with no error codes. If the user closes the Google window before finishing, it shows "Sign-in canceled", says nothing was changed, and the button becomes "Try again with Google". If Google refuses or is unavailable, it shows "Couldn't sign in" and suggests checking the connection. If the browser blocks the provider window, it explains how to allow it.

**Why this priority**: Failure paths are common for a popup-based flow and must not leave people stuck.

**Independent Test**: Against the simulated Google, trigger each outcome (window closed, refusal/unavailable, window blocked) and verify the matching message and recovery action; then retry successfully.

**Acceptance Scenarios**:

1. **Given** the provider window is open, **When** the user closes it before finishing or declines on Google's consent screen, **Then** the screen shows "Sign-in canceled", states nothing was changed, and the button reads "Try again with Google".
2. **Given** Google refuses or is down, **When** the attempt ends, **Then** the screen shows "Couldn't sign in", suggests checking the connection and trying again, and the button reads "Try again with Google".
3. **Given** the browser blocks the provider window, **When** the user presses the button, **Then** the screen explains the window was blocked and how to allow it.
4. **Given** any of these failures, **When** the user tries again and succeeds, **Then** the failure message disappears and they proceed normally.
5. **Given** a canceled or failed attempt, **When** it ends, **Then** no account is created or modified and no session starts.

---

### User Story 5 - Session expiry returns the user to where they were (Priority: P3)

A sign-in session expires after a period of inactivity. If it expires during use, the user is sent to the sign-in screen with the restricted-area notice; after signing in again they return to the screen they were on, and changes pending on the device are sent.

**Why this priority**: Important for continuity and security, but only matters after the core flow exists. Full pending-changes queueing belongs to the features that produce those changes; this feature guarantees the session and return behavior they rely on.

**Independent Test**: Sign in, let the session pass the 14-day inactivity limit (simulated clock), act on an internal screen, verify redirect with notice, sign in, and verify return to the same screen.

**Acceptance Scenarios**:

1. **Given** a signed-in user idle for more than 14 days (the configured inactivity limit), **When** they next act or the open screen reconnects, **Then** they are taken to sign-in with the restricted-area notice.
2. **Given** that user signs in again, **When** sign-in completes, **Then** they return to the screen they were on.
3. **Given** a user who acts at least once every 14 days, **When** time passes, **Then** the session does not expire (each interaction renews it).
4. **Given** data was stored on the device when the session expired, **When** the same user signs in again, **Then** that data is still on the device and the device is signed in as the same user on the screen it was on, so pending facts can be resent. Sending and de-duplicating the facts is verified by the features that produce them (see Clarifications).

---

### Edge Cases

- The user presses the button repeatedly: the open provider window is brought to the front, only the most recent attempt is valid, and no duplicate accounts result. An attempt not completed within 10 minutes expires and a late result shows "Couldn't sign in".
- The user signs in on one tab while another tab of the same browser shows the sign-in screen: the other tab proceeds to the Plan without a reload, at the latest when it regains focus.
- The provider returns a result that is forged, replayed or does not match the attempt that started it: it is rejected, the screen shows "Couldn't sign in", and no session starts.
- The provider omits the photo or sends one at an address that is not secure: the account is still created without a photo and the menu shows a neutral placeholder. A missing name uses the display name from catalog key `account.default_name` (never the email). A missing email fails the attempt with "Couldn't sign in" and creates nothing.
- The person declines on Google's consent screen: treated as a cancel ("Sign-in canceled").
- The requested destination after sign-in points outside the product, is protocol-relative or malformed, or is the sign-in or sign-out address: it is ignored and the user lands on the Plan.
- The user loses access to their Google account: no other way to sign in exists (recovery is through Google; see open questions).
- Sign-in failures spike: more than 10 counted failures in a rolling 15 minutes produce exactly one team alert (cancels, declines and blocked windows are not counted).
- The simulated Google is reachable on the published product: it must not be (its addresses answer "not found" in production builds).
- Production runs before real Google credentials are configured: the product boots and serves everything else; sign-in attempts end in "Couldn't sign in" and the missing configuration is logged once at startup.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The system MUST let a person sign in with their Google account, with no registration and no password.
- **FR-002**: The sign-in screen MUST keep the skeleton's introduction and terms-of-use and privacy-policy links. It MUST offer a single "Sign in with Google" button that follows Google's brand guidelines, state that access uses a social account (Google only, for now), and state that only name, email and photo are used. All texts come from the catalog.
- **FR-003**: The button MUST open Google in a separate window while the sign-in screen stays open and reacts to the outcome without a manual reload.
- **FR-004**: On the first confirmed sign-in, the system MUST create an account holding name, email and photo, and nothing else from the provider, plus the provider ("Google"), provider identifier, language (Brazilian Portuguese), creation time and last access. Provider tokens MUST NOT be kept after sign-in completes. A missing photo or a photo address that is not secure is stored as no photo. A missing name uses the display name from catalog key `account.default_name`. A missing email fails the attempt with "Couldn't sign in".
- **FR-005**: On later sign-ins, the system MUST recognize the account by the pair provider + provider identifier, never by email. It MUST refresh name, photo and email and update last access. Concurrent sign-ins for the same identity MUST yield exactly one account.
- **FR-006**: The user's email MUST NOT be shown to other users.
- **FR-007**: All internal screens MUST be available only to signed-in users; a signed-out visitor opening one MUST be sent to the sign-in screen with a restricted-area notice.
- **FR-008**: After signing in, the user MUST land on the screen they tried to open or, with no destination, on the Plan. Only same-site internal-screen addresses are accepted as destinations. Absolute, other-site, protocol-relative or malformed addresses, and the sign-in and sign-out addresses, MUST be ignored in favor of the Plan. A signed-in user opening the sign-in screen MUST go to the Plan. The terms, privacy, health-check and not-found pages stay reachable whether signed in or not.
- **FR-009**: Every internal screen MUST show an account menu at the top with photo and name.
- **FR-010**: The open account menu MUST show photo (or a neutral placeholder), name, email, provider ("Google") and a "Sign out" action. It MUST close on a second click on the trigger, a click outside, or Esc. It MUST NOT include account deletion, data export or language switching (wave 005).
- **FR-011**: "Sign out" MUST revoke the current browser's session on the server and only that session. Other open tabs of the same browser MUST go to sign-in on their next server interaction. Sessions on other devices MUST be unaffected. Internal screens MUST be marked non-cacheable so the back button never shows internal content after sign-out.
- **FR-012**: The sign-in session MUST expire after 14 days without activity (configurable). Every server interaction from a signed-in screen counts as activity and renews the session, with at most one renewal write per hour. Expiry is detected on the next interaction or reconnect. It MUST send the user to sign-in with the restricted-area notice and, after signing in again, back to the screen they were on. Neither expiry, re-sign-in nor sign-out MUST clear data stored on the device. Facts queued on the device are accepted only from their owner's session and MUST never be sent under another account.
- **FR-013**: If the user closes the provider window before finishing or declines on Google's consent screen, the screen MUST show "Sign-in canceled", say nothing was changed, and change the button to "Try again with Google".
- **FR-014**: If Google refuses or is unavailable, or the result is rejected (FR-017), the screen MUST show "Couldn't sign in", suggest checking the connection and trying again, and change the button to "Try again with Google".
- **FR-015**: If the browser blocks the provider window, the screen MUST explain that and how to allow it.
- **FR-016**: Failure messages MUST say what happened and what to do, without error codes, and every outcome notice (canceled, couldn't sign in, blocked, restricted area) MUST be announced to assistive technologies.
- **FR-017**: A sign-in result MUST be accepted only if it belongs to the most recent attempt started from this product on this device within the last 10 minutes. Forged, replayed, mismatched or expired results MUST be rejected. Pressing the button while a provider window is open MUST bring that window to the front instead of starting a new attempt.
- **FR-018**: The team MUST be alerted with exactly one distinctly tagged, error-level operational event when more than 10 counted sign-in failures occur in a rolling 15-minute window (both configurable). Counted failures are provider refusal or unavailability, rejected results, and account errors. Cancels, declines and blocked windows are not counted. The alert re-arms after the count stays at or below the threshold for a full window.
- **FR-019**: Every scenario in this specification, successful sign-in included, MUST be verifiable automatically against a simulated Google. The simulation MUST exist only in development and test builds; in production builds its addresses MUST answer "not found" and it MUST NOT be selectable by configuration.
- **FR-020**: The product MUST NOT depend on real Google credentials or a real Google account for build or acceptance. Without Google credentials, production MUST still boot and serve every other page. Sign-in attempts then end in "Couldn't sign in", and the missing configuration is logged once at startup.
- **FR-021**: Sign-in logs, failure records and alerts MUST contain at most the internal user identifier and the outcome category, never email, name, photo address, provider identifier or provider tokens.

### Key Entities *(include if feature involves data)*

- **User**: A person's account. Holds name, email, photo (optional), the provider and the provider's identifier for that person, language (Brazilian Portuguese at creation), creation time and last access. Identified by provider + provider identifier (unique pair). Email is private to the owner.
- **Sign-in session**: The signed-in state of one user in one browser. Expires after 14 days of inactivity and can be revoked server-side by that user on that device without affecting other devices.
- **Sign-in attempt**: One try to sign in, started on the sign-in screen, ending as success, canceled, refused/unavailable, rejected or blocked. Valid for 10 minutes; only the most recent per device counts. Remembers the intended destination.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A first-time visitor can go from the sign-in screen to the Plan in a single button press plus provider confirmation, with no form fields and no reload.
- **SC-002**: 100% of the scenarios listed in this specification (success, cancel, refusal/unavailable, blocked window, restricted-area redirect, session expiry, sign-out) pass in automated acceptance runs against the simulated Google.
- **SC-003**: 100% of internal addresses opened while signed out lead to the sign-in screen and show no internal content.
- **SC-004**: Repeated sign-ins by the same person, including after a name, photo or email change at Google, always yield exactly one account.
- **SC-005**: After sign-in, 100% of users land on their intended screen, or on the Plan when none was given.
- **SC-006**: In every failure outcome, the user sees a plain-language message and a way to retry within the same screen, without reloading.
- **SC-007**: The user's email appears in zero views visible to other users.
- **SC-008**: In an automated check, 11 counted sign-in failures within 15 minutes produce exactly one team alert, 10 produce none, and cancels never count.

## Assumptions

- Google is the only provider for now; merging accounts across future providers and recovery for lost Google accounts are open questions outside this feature.
- Minimum age of use is an open question and is not enforced here.
- Google credentials are created manually outside this work; this feature is built and accepted solely against a simulated Google.
- The inactivity period (14 days), attempt validity (10 minutes) and failure-alert threshold and window (more than 10 in 15 minutes) are configuration values with the defaults in Clarifications, adjustable without redesign. The concrete team channel is undefined (Q-1), so the alert is an operational log event that monitoring watches.
- "Sign out" affects only the current device; other devices' sessions are unaffected.
- Deleting the account, exporting data and language switching in the account menu belong to a later wave (account and languages) and are out of scope.
- The Plan and other internal screens already exist as navigable placeholders from the skeleton feature.
- Practice-session continuity during session expiry (timer and metronome continuing, entries kept pending, sending and de-duplicating them) is delivered by the features that produce those entries. This feature provides the guarantees they depend on: device data survives expiry and sign-out, the device returns as the same user, and facts are accepted only from their owner.
