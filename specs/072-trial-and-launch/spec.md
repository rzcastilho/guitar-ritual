# Feature Specification: 14-day Pro trial and opening Pro to the public

**Feature Branch**: `feature/072-trial-and-launch`

**Created**: 2027-01-01

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/013-pro-subscription/005-trial-and-launch.md (id 005, trial-and-launch)"

## Clarifications

### Session 2027-01-01

Sources: the breakdown brief `013-pro-subscription/005-trial-and-launch.md`, `11-pro-tier.md` (rules PR-1 to PR-7), the constitution (principle I practice never stalls, IV privacy, V bilingual and accessible, VI agnostic specs, VIII design system, IX free practice and fair Pro), the delivered features 056-honest-free-promise (landing page and FAQ wording), 057-account-tiers (the tier is stored with the account), 058-feature-use-signals (protected team metrics), 068-free-tier-limits and 069-pro-only-tools (what Free lacks), 070-subscribe-to-pro (the closed-by-default sales state, plans page, prices, purchases), 071-manage-subscription (cancel inside the product), the account deletion and data export features, and open question Q-23 of the product specification. The session is non-interactive; every item below is derived from those sources or is an assumed default. The three open questions of the brief are settled as described in the last three items, each with a way to reverse it before sales open. The clarify review that followed found one decision that needed a human (the deletion trace); the operator answered it (option B, see "Operator answers" below), and the items below reflect that answer.

- Q: What is "opening Pro" and who does it? → A (brief, PR-6, 070 FR-001): one deliberate action run by the team outside the product (no screen, request or user action can run it). Until it runs, the sales state set by 070 stays closed. The action is the only place that turns sales open for the first time, and running it is what starts the trial for accounts that exist.
- Q: What must be true before the opening action works? → A (derived, 070 FR-001, constitution "Development Workflow": sales MUST NOT open before the final terms and privacy policy are published in both languages): the four prices are set, cancelling inside the product is delivered (feature 071), and the person running the action has stated, as part of running it, that the final terms and privacy policy are published in both languages and that a test purchase of each period and payment method has worked (constitution "Development Workflow"). If any of these is missing the action refuses, changes nothing, and says which one is missing. The product cannot verify the publication itself, nor the test purchases, so each statement is recorded with the date and the name of who made it.
- Q: What does "run twice" do? → A (brief scenario): the second run finds sales already open and every existing account already holding a trial record, and changes nothing: no trial restarts, no email is sent again, no notice reappears. It reports "already open since DATE". The same holds if two runs overlap in time.
- Q: Which accounts get a trial and when does it start? → A (brief): every account with no trial record at the moment sales open gets 14 days of Pro starting at that moment; every account created while sales are open gets 14 days starting at sign-up, with no card asked. "Day" means 24 hours from the start instant, so the end instant is the start plus 14 times 24 hours, the same for everyone whatever their time zone.
- Q: What does a person on trial see, and where? → A (brief): in the account menu, the words "Pro trial, 14 days left" (Portuguese: "Teste do Pro, 14 dias restantes"), with the count of whole days left rounded up, so the last day reads "1 day left". The menu line links to the plans page of 070. Nothing else changes in the product: the person uses Pro tools as any Pro account. The line exists only while sales are open and the account is on trial.
- Q: What does the person on trial not get? → A (derived, PR-7): no payment method is asked at sign-up, during the trial or at its end; nothing is charged without an explicit purchase through the flow of 070.
- Q: What happens when the trial ends? → A (brief, PR-3): at the end instant the account becomes Free under the rules of features 068 and 069: nothing is deleted, whatever exceeds the Free limits becomes read-only and can still be practiced and deleted, and it returns in full with Pro. The daily practice loop (PR-1) is unaffected. The account menu line is replaced by nothing; the plans page offers Pro.
- Q: What is "a session in progress" when the trial ends? → A (derived, PR-5, constitution I): a practice session that was open at the end instant finishes with everything it had: its tools, its takes and its writes are all accepted until the session is completed or left, with an upper bound (a value held in one place with the tier values, default 4 hours) so a session left open cannot keep Pro forever. The person is told about the change only when they next open a session or reload, never during one. A tab that stayed offline is treated the same: the tier the device last received applies until it reconnects, and facts queued on the device are accepted when they arrive if the session they belong to started before the end instant.
- Q: What email is sent before the end, and is it a reminder needing opt-in? → A (brief, constitution IV): one email 3 days (72 hours) before the end instant, in the account's interface language (English if unknown), saying what will change (Pro tools and the larger limits stop; extras become read-only; nothing is deleted) and what will not (the daily loop, the person's data, export and deletion), with a link to the plans page. It is a service notice about a change to the person's own account, sent once per account, not a reminder in the sense of the reminders feature, so it does not depend on the reminder opt-in and is not repeated. It is not sent when the person already subscribed, when the account no longer exists, or while the trial is paused by closed sales (when sales reopen the 72-hour point is judged again from the days then left; if the end is already less than 72 hours away the email is sent at once, since the point has passed unsent).
- Q: What happens when someone subscribes during the trial? → A (brief scenario, 070): Pro continues with no gap and the trial notice disappears at once. The purchase starts its paid period at the moment of payment, as in 070; the remaining trial days are **not** added to it (no extension, brief scope boundary). The plans page, while the account is on trial, says so before the buyer pays: "Your trial ends on DATE. Your paid period starts today." The trial record keeps its dates, so the team can count the conversion.
- Q: What about someone who subscribed, stopped, and later returns? → A (derived): one trial per account. A paid subscriber whose subscription ended never gets a trial; an account whose trial ended never gets another.
- Q: Preventing a second trial after account deletion conflicts with the deletion promise (DR-6, Q-23) and the privacy policy (Q-11). What is done? → A (**operator answer, Q1 = B**; constitution IV, feature 036): the rule is dropped. Deleting an account erases its trial record with everything else, as feature 036 promises; no fingerprint, trace, date or other record of the account or its trial is kept. A person who signs up again after deletion, with the same sign-in or another, is a new account and gets a trial under the same rules as any new account. This is accepted because re-trialling costs the person all their exercises, plans and history, so abuse limits itself, and because it needs no constitution amendment, no new stored data and no new privacy-policy clause. The deletion screen and the privacy policy get no trial-specific wording from this feature.
- Q: One trial per person, or per sign-in? → A (derived, constitution Technology Stack "Accounts MUST NOT be matched or merged by email alone"): per account (operator answer Q1 = B), which in practice means per live sign-in identity. A person who deliberately makes a second account with a different sign-in method (for example a second email address), or deletes the account and signs up again, gets a second trial; the product does not try to prove they are the same person. Linking a method to an existing account (feature 067) does not start a trial. This limit is stated here so nobody assumes more.
- Q: What about founder or lifetime price for accounts created before opening day (open question of the brief)? → A (brief scope boundary, assumed default): not part of this feature, and not offered. Existing accounts are treated as new ones: 14 days of Pro, then Free or a normal purchase. Q-22 of the specification warns that such a price cannot be offered fairly after opening; so the team decides **before** running the opening action, and if it decides to offer one, that is a new feature that must ship first. The opening action does not check this; it is a team decision recorded outside the product.
- Q: How many active users are needed before opening (open question of the brief)? → A (brief, assumed default): not a product rule. The estimate of about 3,300 active users for 100 subscribers is a team decision taken outside the product; nothing in the action compares a threshold. The team reads the number of accounts from the figures of FR-033 when it decides.
- Q: What do existing accounts get told, and how? → A (brief): on opening day every existing account gets one email and one notice on screen. Both say, in the account's language: sales are open, what Free and Pro are, that the account has 14 days of Pro starting today, the end date, that nothing is charged without an explicit purchase, that nothing is deleted when Pro ends, and where the plans page is. The screen notice shows on the person's next visit, stays until they dismiss it, and reappears only by the menu line. Accounts whose email cannot be sent still get the notice on screen. New accounts get no such announcement: their sign-up is the start, and the menu line says so.
- Q: What do the landing page and its FAQ say after opening? → A (brief, 056): once sales are open, the landing page describes Free and Pro side by side and shows both prices (dollars and reais, each period) read from the same single place as the plans page, and the FAQ answer to the price question gives the prices, the trial and the statement that the daily loop stays free. They say "14 days of Pro, no card asked". Before opening they keep exactly the wording of feature 056 ("Free to start"). Visitors who are not signed in see the same prices, because the landing page is public. The "Start free" button stays.
- Q: What happens if the team closes sales again after opening? → A (derived, PR-6, 070 "sales closed again"): the product returns to the closed state: every account is on Pro, and no trial notice, plan page, price or limit is visible. Running trials are **paused**: the days left are the same when sales reopen, so a person never loses trial days because of the team's pause. Accounts created while closed hold no trial until reopening, when they get one as an existing account does. Subscriptions keep working as in 070 and 071. Reopening is the same action and follows the same rules (idempotent, nobody's 14 days restart). The notice and the email about the opening are sent only once per account, not again on reopening.
- Q: What exactly does the team see? → A (brief, 058): through the same protected team access as feature 058, no screen: the number of accounts on trial, on Free and on Pro with a subscription (counted by the tier each account has **now**, never by a hidden state) and the share of trials that became subscriptions. "Became a subscription" means the account paid for Pro during its trial or within 7 days after it ended (value held in one place); trials still open and trials ended less than 7 days ago without a purchase are not yet decided, so they are excluded from the share and reported as a separate count. The figures are also split between "existing at opening" and "signed up after opening". No figure reveals a person.

### Clarify review 2027-01-01

- Q: Does the deletion trace fit the constitution as written? → A (derived, constitution IV): not without change. Principle IV lists what the product MAY store beyond name, email and photo (a display name, reminder settings, subscription and payment records); a trace kept after deletion is not in that list, and feature 036 promises that after deletion "nothing that identifies the person remains" and that a returning person "starts from scratch". Keeping the trace therefore needs a constitution amendment to principle IV and a change of the 036 wording, which is why it was escalated as Q1 rather than defaulted; the operator answered B (drop the rule), so no amendment is needed.
- Q: What states does a trial have? → A (derived, FR-032 pause rule): exactly four: running, paused (sales closed while it ran), ended (end instant passed without a purchase), converted (paid during the trial or within the conversion window). FR-018 and the Trial entity use this same list; the export shows the state as one of these four words, translated.
- Q: How does the opening action know feature 071 is delivered? → A (assumed default, simplest testable check): the action asks the running release whether in-product cancelling is available (the capability 071 added); if the release reports it absent, the action refuses and names it. A test replaces that answer with "absent" and checks the refusal.
- Q: What does the menu line show in the last 3 days? → A (derived, FR-009): the count plus the end date in the account's language, e.g. "Pro trial, 2 days left (ends Jan 4)" / "Teste do Pro, 2 dias restantes (termina em 4 de jan.)"; before the last 3 days, the count alone. On the final day it reads "1 day left".
- Q: If the 72-hour email was already sent and sales then close and reopen, is it sent again? → A (derived, FR-023 "MUST NOT be repeated"): no. The email is sent at most once per trial; the pause rule only applies to trials whose email was not yet sent.
- Q: Does the opening action run against test accounts made by team tooling? → A (derived, Assumptions): yes, like any account; they get a trial and the announcement, and they are counted in the figures under their origin.

### Clarify review 2027-01-01 (second pass)

- Q: Is the seller's name also a precondition of the opening action? → A (derived, 071 Clarifications "sales MUST NOT open while it is unset"): yes. The action refuses, changes nothing and names it when the seller's name held with the prices is unset, exactly as for an unset price. FR-002 and User Story 2 scenario 2 now list it.
- Q: For how long is a failed email retried ("a bounded time")? → A (assumed default, simplest bound consistent with 070 "the email is retried"): for up to 24 hours from the first attempt (a value held in one place with the tier values), after which it is recorded as failed and not sent. A 72-hour email that could not be sent in that window is not sent later; the menu line and the plans page still show the end date. A test that makes every attempt fail checks that exactly one failure is recorded after 24 hours and nothing is sent afterwards.
- Q: When an account converts during its trial and its paid Pro later stops before the original trial end (e.g. a refund reported by the payment company), when does Pro end? → A (derived, FR-017 "the latest of them", 071 "a refunded payment changes nothing automatically"): the trial record becomes converted at payment and shows nothing afterwards (FR-015), but the account stays on Pro until the latest of the trial end instant, the paid period end and any renewal grace end. Because 071 makes a refund change nothing automatically, in practice the paid period decides; the rule only guarantees no account loses trial days it was given. No trial line, email or notice returns in that case.

### Operator answers 2027-01-01 (round 1)

- Q1: Keep a minimal trace of deleted accounts to block a second trial, or drop the rule? → A (**operator, option B**): drop the rule. Deletion erases everything as feature 036 promises, and a re-signup with the same sign-in after deletion gets a new trial. Rationale given: it honours the delivered deletion promise and constitution IV with no amendment, adds no stored data, and abuse is self-limiting because re-trialling costs the person all their exercises, plans and history. Consequences in this spec: User Story 5 is rewritten to "one trial per account, deletion keeps nothing"; FR-004, FR-010, FR-022 and FR-026 no longer mention a trace or fingerprint; FR-019 and FR-020 now state the erase-everything rule; FR-021 is withdrawn; the Trial trace entity and the trace retention value are removed; SC-007 is rewritten; no constitution amendment is needed.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - A new account starts with 14 days of Pro and no card (Priority: P1)

After sales are open, a guitarist who signs up finds their account already on Pro. The account menu says "Pro trial, 14 days left". They are never asked for a card, and they can use every Pro tool from their first practice.

**Why this priority**: This is the reason for the feature: feeling what Pro adds before deciding, without risk. Everything else supports it.

**Independent Test**: With sales open, sign up a new person by each sign-in method and check the menu line, the tools available and that no payment information was requested.

**Acceptance Scenarios**:

1. **Given** sales are open, **When** a person signs up, **Then** their account shows "Pro trial, 14 days left" in the account menu, Pro tools and Pro limits are available, and no payment method is asked at any step.
2. **Given** the person's trial started 5 days ago, **When** they open the menu, **Then** it shows "9 days left".
3. **Given** the interface language is Portuguese, **When** the menu is opened, **Then** the line, the count and its plural are in Portuguese.
4. **Given** a person on trial, **When** they follow the menu line, **Then** they reach the plans page, which shows their trial end date.
5. **Given** sales are open, **When** a person links a second sign-in method to an account that already has a trial, **Then** no new trial is started.
6. **Given** the screen is read with a screen reader, **When** the menu line is focused, **Then** it is announced as text with the days left, with no information carried by colour alone.

---

### User Story 2 - The team opens Pro with one deliberate action (Priority: P1)

The team runs a single action outside the product. From that moment the plans page is visible, the landing page and FAQ describe Free and Pro with prices, new accounts start a trial, and every existing account gets its own 14 days of Pro and is told by email and on screen.

**Why this priority**: Nothing earns money and nothing is visible until this exists; it is also the riskiest moment, so it must be safe to run and to repeat.

**Independent Test**: On an environment with many accounts and sales closed, run the action with a missing precondition (it must refuse), then with all present (it must open), then again (it must change nothing).

**Acceptance Scenarios**:

1. **Given** sales are closed and all four prices are set and feature 071 is delivered, **When** the team runs the opening action and states that the final terms and privacy policy are published in both languages and that a test purchase of each period and payment method has worked, **Then** sales open, the time and both statements are recorded, and the action reports how many accounts received a trial.
2. **Given** a price or the seller's name is unset, in-product cancelling is reported absent, or the publication statement or the test-purchase statement is missing, **When** the action runs, **Then** it refuses, changes nothing, and names what is missing.
3. **Given** accounts existed before opening, **When** the action opens sales, **Then** each one gets a trial starting at that moment, ending 14 days later, one email and one screen notice, in its own language.
4. **Given** the action already ran, **When** it runs again, or two runs overlap, **Then** no trial restarts, no account is emailed again, no notice reappears, and the answer says it is already open since the first date.
5. **Given** sales just opened, **When** a signed-in person reloads, **Then** the plans page, its menu entry and the notice appear without a new release of the product.
6. **Given** a practice session is in progress at the moment of opening, **When** sales open, **Then** the session continues untouched; nothing changes until it is completed and the person next opens the product.
7. **Given** an account that is not a person at a keyboard (no reachable email), **When** the action runs, **Then** it still gets its trial, and the failure to send is recorded without stopping the action.
8. **Given** the action is attempted from the product (any screen, request or user), **When** anyone tries, **Then** it is refused and nothing changes.

---

### User Story 3 - The trial ends and the account becomes Free, losing nothing (Priority: P1)

Three days before the end the person gets an email saying what will change and what will not. When the trial ends without a purchase, the account becomes Free: nothing is deleted, the daily practice loop keeps working, and a session in progress finishes with everything it had.

**Why this priority**: The fairness of the whole model rests on this moment; a trial that punishes people would damage the product's promise (constitution IX).

**Independent Test**: With an account whose trial ends in 3 days, check the email; move the clock to the end and check the tier, the data, the daily loop and a session that started before the end.

**Acceptance Scenarios**:

1. **Given** a trial ending in 72 hours without a purchase, **When** that point is reached, **Then** the person gets one email, in their language, that says what will change and what will not, with a link to the plans page.
2. **Given** the email was sent, **When** the end approaches, **Then** no second email is sent for the same trial.
3. **Given** a trial reaches its end without a purchase, **When** the end instant passes, **Then** the account is Free, nothing is deleted, whatever exceeds the Free limits becomes read-only and returns with Pro, and the menu line disappears.
4. **Given** the account now Free, **When** the person uses the weekly plan, timer, fixed metronome, tuner, tempo log, progress, gallery, export and deletion, **Then** all of it works.
5. **Given** a practice session open at the end instant, **When** the trial ends, **Then** the session finishes with all the tools and writes it had and nothing is interrupted, and the new tier shows when the person next opens a session or reloads.
6. **Given** a device offline at the end instant with a session started before it, **When** it reconnects, **Then** the queued facts are accepted and none is lost or duplicated.
7. **Given** the person subscribed before the 72-hour point, **When** that point passes, **Then** no email is sent.
8. **Given** the account was deleted before the end, **When** the end passes, **Then** no email is sent and nothing about its trial remains (FR-019).
9. **Given** the account is now Free, **When** the person opens the plans page, **Then** they see the offers of 070 and not a trial.

---

### User Story 4 - Subscribing during the trial (Priority: P2)

A person on trial who decides to subscribe on day 5 keeps Pro without a gap, and the trial notice disappears.

**Why this priority**: It is the conversion path the business depends on, but it reuses feature 070 and only needs the trial to end cleanly.

**Independent Test**: On day 5 of a trial, complete a purchase and check the tier, the menu, the notice and the emails at every later date, including the original trial end.

**Acceptance Scenarios**:

1. **Given** an account on day 5 of its trial, **When** its payment is confirmed, **Then** Pro continues with no gap, the trial line disappears at once, and the confirmation email of 070 is sent.
2. **Given** the plans page of an account on trial, **When** it is opened, **Then** before the buyer pays it says when the trial ends and that the paid period starts today.
3. **Given** the person subscribed on day 5, **When** the original trial end date arrives, **Then** nothing changes, no email about the trial is sent, and the account stays on Pro under its subscription.
4. **Given** a subscriber whose subscription ended, **When** they open the plans page, **Then** no trial is offered.

---

### User Story 5 - One trial per account, and deletion keeps nothing (Priority: P2)

An account gets at most one trial in its life. A person who deletes their account loses everything, trial record included, exactly as the deletion promise says; if they come back, they are a new account like any other.

**Why this priority**: Without the one-trial rule, an account could restart its trial by cancelling or waiting, and Pro would never be bought. Keeping the deletion promise whole is required by constitution IV. It is below P1 because the core loop works without it.

**Independent Test**: Let a trial end, check that no second trial can start on that account; then delete the account, inspect what remains, sign up again with the same sign-in, and check the tier.

**Acceptance Scenarios**:

1. **Given** an account whose trial ended without a purchase, **When** the person signs in again, sales reopen, or the opening action runs again, **Then** it stays Free, shows no trial, and the plans page offers Pro.
2. **Given** an account that had a paid subscription that ended, **When** anything in this feature runs, **Then** it gets no trial.
3. **Given** an account that had a trial and was deleted, **When** the stored data is inspected, **Then** nothing about its trial remains (no trial record, no fingerprint, no date), and what else remains is exactly what features 036 and 071 already define.
4. **Given** an account that had a trial and was deleted, **When** the same sign-in signs up again while sales are open, **Then** it is a new account and gets a 14-day trial starting at sign-up, with no card asked (the accepted consequence of the operator answer Q1).
5. **Given** the deletion screen of an account with a trial record, **When** the person reaches the final step, **Then** it shows the same wording as feature 036, with nothing added about trials.
6. **Given** a person exports their data before deleting, **When** the export is read, **Then** it holds their trial record (origin, start, end, state).

---

### User Story 6 - The landing page and FAQ tell the truth about Free and Pro (Priority: P2)

Once sales are open, a visitor reading the landing page sees Free and Pro side by side with their prices, and the FAQ answers the price question with those prices and the 14-day trial. Before opening, the pages keep the honest "free to start" wording of feature 056.

**Why this priority**: The public pages must never promise what the product no longer does, and must not show prices before they exist.

**Independent Test**: View the landing page and FAQ as a visitor in both languages with sales closed and then open, and compare text, prices and links.

**Acceptance Scenarios**:

1. **Given** sales are open, **When** a visitor opens the landing page in either language, **Then** it describes Free and Pro, shows both prices for both periods in both currencies as the plans page does, mentions 14 days of Pro with no card, and keeps "Start free".
2. **Given** a price changes in the single place, **When** the pages are read, **Then** the landing page, FAQ, plans page and emails all show the new value and no other.
3. **Given** sales are closed, **When** a visitor opens the landing page, **Then** the wording is exactly that of feature 056 and no price, plan, trial or "Pro" appears.
4. **Given** sales are open, **When** the FAQ price question is read, **Then** it states the prices, the trial and that the daily loop stays free, with no claim that nothing is paid.
5. **Given** sales are open, **When** a visitor follows the links to the terms and the privacy policy, **Then** both are reachable in both languages.

---

### User Story 7 - The team sees trials, Free, Pro and conversion (Priority: P3)

The team asks for its protected figures and sees how many accounts are on trial, on Free and on Pro, and what share of trials became subscriptions.

**Why this priority**: It lets the team judge the launch, but the launch works without it.

**Independent Test**: With a known set of accounts in each state and trials that converted or lapsed, request the figures with a valid team identity and compare with hand-calculated values; request them without identity and check refusal.

**Acceptance Scenarios**:

1. **Given** 40 accounts on trial, 300 on Free and 25 subscribers, **When** the team asks, **Then** the answer shows those three counts and they sum to the accounts that exist.
2. **Given** 10 decided trials of which 3 paid during the trial or within 7 days after, **When** the team asks, **Then** the share shows 30.0% and the undecided trials are shown as a separate count.
3. **Given** there are no decided trials, **When** the team asks, **Then** the share is shown as not available, never as 0%.
4. **Given** accounts that existed at opening and accounts that signed up later, **When** the team asks, **Then** the figures are split between the two origins.
5. **Given** a request without a team identity, **When** it arrives, **Then** it is refused and nothing is returned; a signed-in person's own session grants nothing.
6. **Given** the figures, **When** they are read, **Then** they hold only counts and shares, no account, email or name.

---

### User Story 8 - Until the team opens, nothing is visible (Priority: P2)

Before the opening action, every account stays on Pro and no trial, price, limit or mention of buying is visible to anyone.

**Why this priority**: The constitution promises it, and it keeps every delivered feature safe until the business is ready.

**Independent Test**: With sales closed, use the product as a visitor, as a new account and as an old account, and look for any sign of a trial, price or limit.

**Acceptance Scenarios**:

1. **Given** sales are closed, **When** a new person signs up, **Then** the account is on Pro, has no trial record, and no trial line, price, limit or plans mention is seen.
2. **Given** sales are closed, **When** an account deletion or export is done, **Then** nothing about trials is shown, and nothing about trials is kept after deletion.
3. **Given** sales are closed, **When** the address of the plans page is requested, **Then** it answers as a page that does not exist (feature 070).
4. **Given** sales were opened and closed again, **When** anyone uses the product, **Then** every account is on Pro and nothing is visible, and trial days do not run.
5. **Given** sales are reopened, **When** an account with a paused trial opens the menu, **Then** it shows the same days left as when sales closed, and no new opening email is sent.

---

### Edge Cases

- Two people sign up at the very moment the opening action runs: each gets exactly one trial, starting at the moment seen by the product, never two and never none.
- The opening action is interrupted halfway: running it again completes the missing accounts and emails, and no account already handled is touched.
- An account is deleted in the middle of the opening action: it gets no email, and its deletion still completes.
- A person's clock or time zone is wrong: days left come from the server's time, not the device's.
- The trial ends in the middle of a change of plan or of a payment on its way: the confirmed payment is honored as in 070 and the account ends on Pro.
- The email service is down at the 72-hour point: the email is retried for a bounded time; if it is never sent, the menu line and the plans page still show the end date (FR-009); nothing else waits on it.
- A person reads the email after the trial already ended: the page it links to offers Pro and says nothing false about days left.
- A person on trial signs in from two devices: both show the same days left.
- A Free account created with a limit already exceeded (copied from the gallery) keeps everything read-only as in 068; the trial does not change that.
- The trial ends while the account is over Free limits: the extras become read-only and are restored on purchase, with nothing deleted.
- An account subscribes and its paid Pro stops before the original trial end: the trial record stays converted and shows nothing, and Pro ends at the latest of the trial end, the paid period end and any grace end (Clarifications, second pass).
- The trial ends at the same instant a renewal grace of 071 ends: the later of the two decides, never a gap in which an account is Pro by neither.
- A person deletes the account during the trial: no email is sent, the trial record is erased with the rest of the account, and the deletion is not delayed or made conditional on the trial.
- A person deletes the account and signs up again with the same sign-in while sales are closed: the new account is on Pro as all accounts are and holds no trial record; at the next opening it gets a trial as an existing account does.
- The team runs the action on a test environment: it behaves the same, on that environment's own accounts and state.

## Requirements *(mandatory)*

### Functional Requirements

**Opening**

- **FR-001**: The system MUST provide one deliberate opening action, run only by the team outside the product, that turns the sales state of feature 070 to open. No screen, request, session or user action MUST be able to run it.
- **FR-002**: The action MUST refuse, change nothing and name what is missing when any of these is not true: the four prices and the seller's name (071) are set; cancelling inside the product (feature 071) is reported available by the running release; the person running it has stated, as part of running it, that the final terms and privacy policy are published in both languages; the person running it has stated, as part of running it, that a test purchase of each period and payment method has worked. Each statement, its date and the name of who made it MUST be recorded.
- **FR-003**: The action MUST be idempotent: a second run, or two runs in overlap, MUST change no trial, send no email again and show no notice again, and MUST report the date sales first opened.
- **FR-004**: When sales open, every account with no trial record MUST receive a trial starting at that instant and ending 14 times 24 hours later; an account that already has a trial record or a subscription history MUST NOT receive a new one.
- **FR-005**: The action MUST be safe to interrupt and repeat: running it again MUST complete any account or message left undone, and touch none already done.
- **FR-006**: The action MUST report, when it finishes, how many accounts received a trial and how many emails were sent or failed.
- **FR-007**: Opening MUST NOT interrupt any practice session in progress and MUST NOT change any account's data except the addition of its trial record.

**The trial**

- **FR-008**: While sales are open, every account created MUST receive a trial starting at its creation and ending 14 times 24 hours later, with Pro tools and Pro limits, and with no payment method asked at any step.
- **FR-009**: The account menu MUST show "Pro trial, N days left" (Portuguese: "Teste do Pro, N dias restantes") for an account on trial while sales are open, with N the whole days left rounded up and computed by the server, and with the end date added in the last 3 days (format as in Clarifications); the line MUST link to the plans page and MUST be understandable as text alone.
- **FR-010**: An account MUST have at most one trial in its life. A trial MUST NOT be granted to an account that has ever had a subscription or that already has a trial record in any state. Linking a sign-in method to an account MUST NOT start a trial. An account created after the deletion of another account is a new account for this rule, whatever sign-in it uses.
- **FR-011**: At its end instant without a purchase, the account MUST become Free under the rules of features 068 and 069: nothing deleted, whatever exceeds the Free limits read-only and restored in full with Pro, the daily loop (PR-1), data export and account deletion unaffected.
- **FR-012**: A practice session open at the trial's end instant MUST finish with every tool, take and write it had, until it is completed or left, up to an upper bound held in one place (default 4 hours). The new tier MUST show only when the person next opens a session or reloads, never during one.
- **FR-013**: Facts queued on a device for a session that started before the end instant MUST be accepted on reconnect without loss or duplication.
- **FR-014**: The plans page of an account on trial MUST say, before the buyer pays, when the trial ends and that the paid period starts at payment; it MUST NOT offer a trial to an account that has none to give.
- **FR-015**: When an account on trial pays, Pro MUST continue with no gap, the trial line MUST disappear at once, and nothing about the trial MUST be sent or shown afterwards. The remaining trial days MUST NOT be added to the paid period.
- **FR-016**: The tier at any instant MUST be decided by the server from the stored account; the device MUST NOT be able to extend or shorten a trial. The length of the trial (14 days), the notice point (3 days), the session bound and the conversion window (7 days) MUST be held in the one place that holds the other tier values.
- **FR-017**: When the trial ends at the same instant as, or close to, a renewal grace or a paid period, the account MUST stay on Pro until the latest of them; there MUST be no moment in which an account is on Pro by none of them and becomes Free while one applies.
- **FR-018**: A trial MUST be recorded with its origin (existing at opening or signed up after), start, end, and state (running, paused, ended, converted), so the figures of FR-033 and the account export can be computed from it.

**One trial per person**

- **FR-019**: Deleting an account MUST erase its trial record with the rest of the account, as feature 036 promises; after deletion the system MUST keep nothing about the trial (no fingerprint of a sign-in, no trial date, no state), MUST add nothing to what features 036 and 071 already keep or erase on deletion, and MUST NOT use any data of a deleted account to decide a later trial.
- **FR-020**: Account deletion MUST NOT depend on, wait for or be blocked by the trial, and this feature MUST NOT add trial wording to the deletion confirmation of feature 036.
- **FR-021**: *Withdrawn* (operator answer Q1 = B: there is no trace and no trace retention value).
- **FR-022**: The data export MUST include the account's own trial record (origin, start, end, state).

**Messages**

- **FR-023**: One email MUST be sent per account at 72 hours before its trial's end instant, in the account's interface language (English if unknown), saying what will change (Pro tools and larger limits stop, extras become read-only) and what will not (the daily loop, data, export, deletion, nothing is deleted), with a link to the plans page. It MUST NOT be sent to an account that subscribed, was deleted, or whose trial is paused by closed sales at that moment, and MUST NOT be repeated. It is a service notice about the person's own account and MUST NOT depend on the reminder opt-in.
- **FR-024**: Every account that receives a trial at opening MUST receive one email and one notice on screen, in its language, saying that sales are open, what Free and Pro are, that its 14 days of Pro start today with the end date, that nothing is charged without an explicit purchase, that nothing is deleted when Pro ends, and where the plans page is. The screen notice MUST show on the next visit and stay until dismissed, and MUST show even when the email failed. New accounts MUST NOT receive the announcement.
- **FR-025**: A failure to send any email MUST NOT block, delay or undo a trial, a tier change or the opening; it MUST be retried for up to 24 hours from the first attempt (a value held in one place with the tier values), then recorded as failed and not sent later, and the on-screen notice MUST still show.
- **FR-026**: No email, notice or menu line MUST contain card data or another person's data.

**Public pages**

- **FR-027**: While sales are open, the landing page MUST describe Free and Pro, show both prices for both periods and currencies read from the same single place as the plans page, mention 14 days of Pro with no card, keep "Start free", and link the terms and the privacy policy in both languages.
- **FR-028**: While sales are open, the FAQ answer to the price question MUST state the prices, the trial and that the daily practice loop stays free, and MUST NOT claim that nothing is paid or that everything stays free.
- **FR-029**: While sales are closed, the landing page, FAQ, terms and privacy policy MUST show exactly the wording of feature 056, with no price, plan, trial or mention of "Pro".
- **FR-030**: A change of a price in its single place MUST be the only edit needed for the landing page, FAQ, plans page, emails and records to show the new value.

**Closed sales**

- **FR-031**: While sales are closed, every account MUST be on Pro with no limit, trial, price or mention of buying visible to anyone, and new accounts MUST get no trial record.
- **FR-032**: When sales are closed again after opening, running trials MUST be paused: the days left MUST be the same at reopening. Accounts without a trial record at reopening MUST get one as at the first opening (FR-004), and the announcement of FR-024 MUST NOT be sent again to an account that already had it.

**Team figures**

- **FR-033**: Through the same protected team access as feature 058, the system MUST give the number of accounts on trial, on Free and on Pro with a subscription, each counted from the tier the account has now, the number of decided and undecided trials, and the share of decided trials that became subscriptions (paid during the trial or within 7 days after it ended), split between trials of accounts that existed at opening and accounts that signed up after.
- **FR-034**: A share with no decided trials MUST be reported as not available, never as zero. The figures MUST hold only counts and shares, no account, email or name, and MUST be refused without a team identity.
- **FR-035**: The figures MUST be computed from the accounts' own records, MUST NOT require a new kind of usage measurement, and MUST NOT include the content of exercises, notes or plans.

**Quality**

- **FR-036**: Every text, price, date and plural of this feature MUST be available in Portuguese and English, follow the design system, be operable by keyboard, and convey no information by colour alone.
- **FR-037**: A practice session MUST NOT be interrupted or degraded by a trial starting, ending, being announced, emailed, paused or by any failure of email, at any point.

### Key Entities *(include if feature involves data)*

- **Trial**: one per account at most. Origin (existing at opening or signed up after), start instant, end instant, state (running, paused, ended, converted), the date it converted if it did, and a flag for whether the 72-hour email and the opening announcement were sent. Part of the account's own export.
- **Sales opening record**: when sales first opened, by which action run, the publication and test-purchase statements with their date and the name of who made it, and the counts reported. Read-only for the product.
- **Trial notice**: the opening announcement for an account, shown on screen until dismissed; one per account.
- **Tier values**: the one place that also holds the trial length (14 days), the notice point (3 days), the session bound, the conversion window and the email retry window (24 hours); read by every module.
- **Team figures**: counts by tier, decided and undecided trials and conversion share, split by origin, with no personal data.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: With sales open, 100% of new accounts start on Pro, show "Pro trial, 14 days left" on the first visit, and are asked for no payment information at any step.
- **SC-002**: In a test with 1,000 existing accounts, running the opening action twice leaves 1,000 trials, 1,000 announcement emails at most and 0 changed start dates after the second run.
- **SC-003**: 100% of trials that end without a purchase leave the account on Free with 0 items deleted, and the daily practice loop passes its full check with the account on Free.
- **SC-004**: 0 practice sessions open at a trial's end are interrupted or lose a write, in a test with sessions open across the end instant, online and offline.
- **SC-005**: 100% of trials ending in 3 days without a purchase get exactly one email, and 0 get a second; 0 are sent to accounts that subscribed or were deleted.
- **SC-006**: A person who subscribes on day 5 stays on Pro continuously, sees no trial notice within 1 second of the confirmation reaching the product, and gets no trial email at any later date.
- **SC-007**: 0 accounts hold more than one trial record; 100% of accounts whose trial ended or that ever subscribed get no new trial; after deletion of an account that had a trial, 0 records about its trial remain, and a re-signup with the same sign-in gets exactly one new trial.
- **SC-008**: With sales closed, 0 screens, emails, limits, prices or texts mention trials, plans or prices to anyone, and 100% of accounts are on Pro.
- **SC-009**: The landing page, FAQ, plans page and emails show the same prices in 100% of checks in both languages, and changing a price in its one place is the only edit needed.
- **SC-010**: The team figures of accounts on trial, Free and Pro match hand-calculated values in 100% of test cases and sum to the number of accounts, and the conversion share matches the definition in every case, including the case with no decided trials.
- **SC-011**: The opening action refuses in 100% of runs in which a price or the seller's name is unset, in-product cancelling is reported absent, or the publication statement or the test-purchase statement is missing, and changes nothing in those runs.

## Assumptions

- Sales state, plans page, purchases, prices in one place and the tier on the account exist from features 057 and 068 to 071; this feature adds the opening action, the trial and what they change.
- Feature 071 (cancel inside the product) is delivered before the action can run, as its brief and the constitution require; the action checks it.
- The hosting, payment company and email service are those of the earlier features of wave 013; this feature adds no new external company.
- The final terms and privacy policy, including the refund rule, are written before sales open by the team, outside this feature; the publication statement is the gate. The test purchase of each period and payment method is made by the team before opening, outside this feature; the test-purchase statement is the gate.
- The session bound (4 hours), the notice point (3 days) and the conversion window (7 days) are defaults, held in one place, that the team may change without a release.
- Founder and lifetime prices, discounts, trial extensions and a referral program are out of scope and are not offered; a founder price must be decided, and shipped as its own feature, before the action runs.
- The minimum number of active users to open is a team decision outside the product; no threshold is checked.
- One trial per sign-in identity is the achievable meaning of "one trial per person"; matching people by email alone is forbidden by the constitution, so a second account with a different sign-in method may trial again.
- The service emails of this feature are not reminders and do not depend on the reminder opt-in; each is sent once per account per event and states no marketing.
- Existing accounts are all on Pro with no subscription at opening, because no payment can exist while sales are closed; accounts marked for tests by the team tooling are treated like any other.
