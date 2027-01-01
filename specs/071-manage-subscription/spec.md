# Feature Specification: Manage, cancel and renew a subscription

**Feature Branch**: `feature/071-manage-subscription`

**Created**: 2027-01-01

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/013-pro-subscription/004-manage-subscription.md (id 004, manage-subscription)"

## Clarifications

### Session 2027-01-01

Sources: the breakdown brief `013-pro-subscription/004-manage-subscription.md`, `11-pro-tier.md` (rules PR-1 to PR-7), the constitution (principle I practice never stalls, IV privacy, V bilingual and accessible, VI agnostic specs, VIII design system, IX free practice and fair Pro: "cancelling MUST be possible inside the product"), the delivered feature 070-subscribe-to-pro (purchases, card subscriptions, Pix periods, payment records, the closed-by-default sales state, prices held in one place), 057-account-tiers, 068-free-tier-limits and 069-pro-only-tools (what Free lacks), 061 data export and the account deletion feature, and the neighbouring brief 005 (trial and opening sales). Every item below is derived from those sources or is an assumed default; none needed a human answer.

- Q: Where is the Subscription screen and who sees it? → A (brief, PR-6): an entry "Subscription" in the account menu, for signed-in people only. It exists for any account that has ever paid (a card subscription, or a current or past Pix period), **even if sales were closed again afterwards**, because cancelling MUST stay possible inside the product (constitution IX). For an account that has never paid, the entry leads to the plans page of 070 while sales are open, and does not exist while sales are closed (a direct address answers as any page that does not exist). Accounts on Pro without a payment (for example a trial from 005) have no payment items to show; they follow the never-paid rule (plans page while sales are open, no entry while closed; see the review session below).
- Q: What does "payment method in short form" mean? → A (assumed default, constitution IV "Card data MUST NOT reach the product"): only the kind of card and its last four digits (for example "Visa ending 4242"), or "Pix". The card number, security code and bank login data are never seen, kept or shown. The short form is a display label given back by the payment company after a payment or a card change.
- Q: What can a Pix payer manage? → A (derived from 070): a Pix period never renews, so there is nothing to cancel, switch or charge. The screen shows the plan, the price paid, the date Pro ends, the payments and receipts, and a link to buy another period (070, starting when the current one ends). Switching plan, changing card and cancelling are shown only to card subscribers.
- Q: When does a switch between monthly and yearly take effect, and what is "the amount due"? → A (assumed default, no proration and no paid day lost): the switch is a change to the **next renewal**. Nothing is charged today. The confirmation shows the new plan, its full price at today's price, the currency, and the date it will be charged (the current period end); it is the amount due on that date. Until that date the account keeps the current plan with Pro uninterrupted. The subscriber can undo the switch until that date. The currency stays that of the subscription.
- Q: What does "cancel in two presses" mean? → A (brief): press "Cancel subscription", then press "Confirm cancellation" on the screen that states what will happen (the last Pro day, that nothing more is charged, and that nothing is deleted). No email, call, form or reason is required; the product does not ask for a reason in this version (an optional one may be added later, never required).
- Q: What does cancelling change, and what can be undone? → A (brief): cancelling stops every later charge, keeps Pro until the paid period ends, and the screen shows that date. Until then "Keep my subscription" undoes the cancellation with no charge, no new period and the next charge date as before. After the period ends the subscription is over; coming back is a new purchase (070).
- Q: What is a failed renewal and how long does the grace last? → A (brief): a renewal charge that the payment company could not complete on its due date. Pro continues for 7 days from that due date (the number 7 held in one place with the other tier values) while the payment company retries. The retry schedule is the payment company's or the plan's choice but MUST try again at least three times inside the 7 days, the last one on the final day.
- Q: What happens when the card is fixed during the grace? → A (brief): the person changes the card (from the screen or from the email). The failed charge is retried straight away on the new card. If it succeeds: Pro continues without a gap, the renewed period counts from the original due date (not from the day of payment), and the person is charged once for it. If it fails again, the person is told and the grace keeps running.
- Q: What happens when the grace ends unpaid? → A (brief): the subscription ends, the account moves to Free under the usual rules (nothing deleted, extras read-only, PR-3), no more charge attempts are made, and the screen says why ("your renewal on DATE could not be charged"). An email says the same. A payment that still arrives afterwards for that renewal is honored as in 070 (a paid buyer is never left on Free) and restores Pro from the original due date.
- Q: Which emails are sent, and are they allowed by the opt-in rule for reminders? → A (derived, constitution IV): only messages about something that happened to the person's own subscription, each sent once per event: cancellation confirmed, cancellation undone, plan switch scheduled or undone, renewal failed (how to fix it, with the date the grace ends), Pro ended (and why), card changed. These are service messages, not reminders, so no opt-in is needed, and there is no "last chance" or marketing reminder. The language is the account's interface language at the moment of sending, falling back to English.
- Q: What is a receipt and who has one? → A (assumed default): for each confirmed payment, a page the person can open, print or save, with: date, plan and period covered, amount and currency, payment method in short form, the payment company's reference, and the seller's name as set by the team. It is for the person, not an invoice for a company (out of scope). It is available for card and Pix payments from the screen only for the owner.
- Q: What about refunds? → A (brief, scope boundary): no refund is made inside the product. A payment that the payment company reports as refunded or charged back is labelled as such in the history, and nothing else changes automatically (as in 070). The refund policy and any legal right of withdrawal (Q-11) are a legal answer written in the terms before sales open; this feature links the terms from the screen and the cancellation confirmation.
- Q: What happens when an account with a subscription is deleted? → A (brief): the deletion confirmation says, before the final step, that the subscription ends and that no refund is made inside the product for the unused period (pointing to the terms). The subscription is cancelled with the payment company as part of the deletion and no charge is made afterwards. If the payment company cannot be reached at that moment, the deletion still completes (deletion never depends on the tier or on a peripheral, constitution IX and I), the cancellation is retried until the payment company confirms it, and any charge that still goes through for a deleted account is recorded for the team (070 payment issue, "unknown or deleted account").
- Q: What does the data export contain about money? → A (brief, constitution IV): the subscription (plan, state, period dates, next charge or end date, currency) and every payment (date, amount, currency, plan, method type, state), as plain data. No card data at all: not a number, not a security code, not the last four digits, not the payment company's private identifiers.
- Q: What if the payment company is unavailable? → A (brief, PR-5, constitution I): the person keeps the tier they have and practice is unaffected. The screen shows what the product already knows (plan, dates, history) marked as "last known", tells the person that actions needing the payment company cannot be done now and to try again later, and never shows a made-up state. An action that cannot be confirmed by the payment company is reported as **not done**, in plain words, and changes nothing in the product. A cancellation that could not be confirmed says clearly that the subscription is **still active and will still be charged** on its date.
- Q: What if cancelling, switching or changing the card happens during a failed-renewal grace? → A (assumed default): cancelling is allowed and stops the retries; Pro then ends when the grace ends (the 7 days promised are kept), with no further charge. Switching plan is not offered until the payment is fixed (the screen says to fix the card first). Changing the card is the main action.
- Q: What about price changes? → A (070, repeated): a renewal is at the price the subscriber bought. A plan switch is charged at the price of the target plan shown at confirmation. A later change by the team does not change a scheduled switch after confirmation.
- Q: What is recorded when Pro ends? → A (derived): the reason (period ended after cancellation, renewal not fixed within 7 days, Pix period ended, account deleted) and the date, so the screen can say why and the team can count. It contains no card data.

### Review session 2027-01-01 (clarify reviewer)

Resolved by the clarify reviewer from the same sources; each item is a derived answer or an assumed default, and the requirement text below was realigned to match. No item needed a human answer.

- Q: Where does the entry lead for an account on Pro without any payment (e.g. a 005 trial) while sales are closed? → A (derived, constitution IX "every account on Pro, with no Free limit or price visible, until the team opens sales"; 070 FR-001): exactly the never-paid rule. While sales are closed the entry does not exist and the address answers as a page that does not exist; while sales are open the entry leads to the plans page. "Has ever paid" means the account has at least one payment record of 070 in any state (paid, refunded, disputed).
- Q: When is "Change card" offered? → A (assumed default): for every card subscription that has not ended: active, in a failed-renewal grace, and cancelled but before its end date (so that "Keep my subscription" renews on a working card). Never for a Pix payer or an ended subscription.
- Q: What happens to a scheduled plan switch when the subscriber cancels? → A (assumed default, simplest consistent state): cancelling discards the scheduled switch (recorded as "switch undone", no separate email: the cancellation email says the switch will not happen). "Keep my subscription" restores the renewal on the **current** plan; the subscriber may schedule the switch again afterwards. A switch may be scheduled and undone any number of times before the renewal date; only the last confirmed one applies.
- Q: Do cancellation undo and plan switch work while sales are closed? → A (derived, edge case "sales closed again … keeps working", constitution IX): yes. Undoing a cancellation, switching plan and changing the card act on an existing subscription and are not purchases; they stay available whatever the sales state. Starting a new subscription after one ended is a purchase (070) and follows the sales state.
- Q: Which "Pro ended" emails are sent? → A (assumed default, constitution IV — no unrequested reminders): only when Pro ends because a renewal was not fixed within the grace, since the person did not choose it. A cancelled subscription reaching its end sends no further email (the cancellation email already stated the date); a Pix period ending sends nothing beyond 070's opt-in reminder; a deleted account gets no email. In every case the screen says why Pro ended.
- Q: What exactly is the grace window? → A (assumed default, 070 calendar rule): the grace ends at the renewal's due instant plus 7 calendar days (same instant of day); the account is Free from that instant, which is "the eighth day" of SC-006. At least three retries happen inside the window, the last within its final 24 hours. A retry that succeeds at any instant before the grace end counts as fixed.
- Q: What happens to a late payment that arrives after the grace expired and the account became Free? → A (assumed default, 070 "a paid buyer is never left on Free", constitution IX "no charge without an explicit purchase"): it is honored once: Pro is restored for the one period it pays, counted from the original due date. The subscription stays ended: no later charge is made automatically, the screen shows "Pro until DATE — does not renew" and, while sales are open, a link to subscribe again.
- Q: How does the screen know the payment company is unavailable, without stalling? → A (assumed default, constitution I): the screen always renders at once from the product's own records. It then asks the payment company for the current state with a bounded wait (a value held in one place, default 5 seconds). If that read fails or times out, the data stays on screen marked "last known" with the message of FR-022; if it succeeds and differs, the product's record is corrected and a payment issue of kind "state mismatch" is recorded (FR-030). An action whose confirmation does not arrive within the same bounded wait is reported as not done, and its real outcome is read again later (FR-023).
- Q: Which payments have a receipt, and where does the seller's name come from? → A (assumed default): every payment record, including refunded or disputed ones, which the receipt labels as such. The seller's name (and the seller's identification the team chooses to show) is held in one place with the prices; sales MUST NOT open while it is unset, as for prices in 070 FR-001/FR-004.
- Q: When an account is deleted, is the subscription cancelled at period end or at once? → A (derived, brief "no charge is made afterwards"): at once. Pro ends with the account (reason "account deleted"), any scheduled switch or grace retries are dropped, and no refund is made inside the product.
- Q: What if the owner leaves the payment company's card page without returning to the product? → A (derived, 070 "credited from the payment company's confirmation, not from the page"): the outcome is applied from the payment company's confirmation whether or not the owner comes back; the screen shows it on the next visit.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - See my plan, price, next charge and payments at a glance (Priority: P1)

A subscriber opens "Subscription" from the account menu. One screen says which plan they have, its price and currency, how they pay (short form), the date of the next charge or the date Pro ends, and lists past payments each with a receipt.

**Why this priority**: People stop fearing a subscription when they can see it. It is also the place every other action starts from.

**Independent Test**: With sales open and accounts in each state (card monthly, card yearly, Pix, never paid, ended), open the screen in both languages and check every item shown.

**Acceptance Scenarios**:

1. **Given** an account with an active card subscription, **When** its owner opens the Subscription screen, **Then** it shows the plan (monthly or yearly), the price and currency, the payment method in short form, the date of the next charge, the list of past payments and the actions cancel, switch and change card.
2. **Given** an account with a Pix period, **When** its owner opens the screen, **Then** it shows the plan, the amount paid, "Pix", the date Pro ends with the statement that nothing renews by itself, the payments, and a link to buy another period; it offers no cancel, switch or change card.
3. **Given** a past payment, **When** its owner opens its receipt, **Then** the receipt shows the date, plan and period covered, amount and currency, payment method in short form and the payment company's reference, and can be printed or saved; only the owner can open it.
4. **Given** an account that has never paid and sales are closed, **When** the person looks for the screen or requests its address, **Then** nothing about subscriptions, plans or prices is shown and the address answers as a page that does not exist.
5. **Given** an account that paid once and sales were later closed again, **When** the owner opens the screen, **Then** it works, so cancelling stays possible.
6. **Given** the interface language is Portuguese or English, **When** the screen is shown, **Then** every text, price, date and plural is in that language.

---

### User Story 2 - Cancel in two presses and change my mind (Priority: P1)

A subscriber who wants to stop presses "Cancel subscription", reads what will happen and presses "Confirm cancellation". Pro stays until the paid period ends, nothing more is charged, and until then they can undo it with one press.

**Why this priority**: The constitution promises that paying is as easy to stop as to start; without it sales cannot open (070 clarification).

**Independent Test**: With an active card subscription, cancel with two presses, check the screen, the email and that no charge happens at the next date; then undo a second cancellation and check the next charge is unchanged.

**Acceptance Scenarios**:

1. **Given** an active card subscription, **When** the owner presses "Cancel subscription", **Then** a confirmation states the last day of Pro, that nothing more will be charged, that nothing is deleted, and offers "Confirm cancellation" and "Keep my subscription".
2. **Given** the confirmation, **When** the owner presses "Confirm cancellation", **Then** the subscription is marked as cancelled, the screen shows "Pro until DATE" and no next charge, an email confirms it, and Pro continues to that date without interruption.
3. **Given** a yearly subscriber who cancels in March with a paid period ending in November, **When** they look at the screen any day until November, **Then** Pro is active and the screen shows the November date as the end.
4. **Given** a cancelled subscription before its end date, **When** the owner presses "Keep my subscription", **Then** the cancellation is undone, no charge is made, the next charge date is the one before, and an email confirms it.
5. **Given** a cancelled subscription, **When** the end date arrives, **Then** the account becomes Free under the usual rules, no charge is made, and the screen says it ended because it was cancelled.
6. **Given** the owner presses "Confirm cancellation" twice or from two devices, **When** both arrive, **Then** there is one cancellation and one email, and the screen shows the same state on both.
7. **Given** a person who did nothing but open the screen, **When** they leave it, **Then** nothing changed: no action happens without its explicit press.
8. **Given** a subscription with a scheduled switch to yearly, **When** the owner confirms the cancellation, **Then** the switch is discarded (the email says so), and after "Keep my subscription" the next renewal is on the current monthly plan.
9. **Given** a cancelled subscription and sales closed again by the team, **When** the owner presses "Keep my subscription", **Then** the cancellation is undone as in scenario 4.
10. **Given** a cancelled subscription, **When** its end date arrives, **Then** no "Pro ended" email is sent; the screen alone says it ended because it was cancelled.

---

### User Story 3 - A failed renewal gives time to fix it, then ends fairly (Priority: P1)

When a renewal cannot be charged, the subscriber keeps Pro for 7 more days while the charge is retried, and is told by email and on the screen what happened and how to fix it. If they fix it in time they lose nothing and pay once; if not, the account becomes Free and says why.

**Why this priority**: Failed renewals are the most common way people lose access by accident; this story protects them and the product's income without surprises.

**Independent Test**: Make a renewal fail, check the notices and that Pro continues; fix the card on day 3 and check no gap and one charge; in a second run leave it unfixed for 7 days and check the account becomes Free with the reason shown.

**Acceptance Scenarios**:

1. **Given** a renewal that cannot be charged on its due date, **When** the failure is recorded, **Then** the account stays on Pro, the screen shows a notice with the reason in plain words, the date the grace ends and a "Change card" action, and an email says the same.
2. **Given** the grace is running, **When** the owner changes the card on day 3, **Then** the failed charge is retried on the new card at once, Pro continues without a gap, the renewed period counts from the original due date, the person is charged once, and the notice disappears.
3. **Given** the grace is running, **When** a retry by the payment company succeeds before any action by the owner, **Then** the same outcome as above happens: no gap, one charge, notice gone.
4. **Given** the grace runs 7 days from the due date with no successful payment, **When** the seventh day ends, **Then** the account becomes Free under the usual rules (nothing deleted, extras read-only), no more attempts are made, the screen says the renewal could not be charged and why, and an email says the same.
5. **Given** the owner changes the card and the new card is also refused, **When** the result arrives, **Then** the person is told, the old state stays and the grace keeps running.
6. **Given** the grace is running, **When** the owner cancels, **Then** retries stop, Pro stays until the grace ends, and nothing more is charged.
7. **Given** the grace is running, **When** the owner looks for "switch plan", **Then** it is not offered and the screen says to fix the card first.
8. **Given** the account became Free after an unfixed renewal, **When** a late confirmation of that very payment arrives, **Then** it is honored once as in feature 070, Pro is restored for that one period from the original due date, no later charge is made automatically, and the screen shows "Pro until DATE — does not renew".
9. **Given** any of the above, **When** a practice session is in progress, **Then** it is not interrupted by any tier change, notice or email.

---

### User Story 4 - Switch between monthly and yearly and see what I will pay (Priority: P2)

A card subscriber chooses the other plan. Before confirming they see the amount due, the currency and the date it is charged. Nothing is charged today.

**Why this priority**: People move to yearly to save or back to monthly to spend less; it keeps subscribers who would otherwise cancel.

**Independent Test**: As a monthly subscriber, start a switch to yearly and check the amounts and date before confirming; confirm; check that nothing is charged now and that the next renewal is yearly; undo a scheduled switch.

**Acceptance Scenarios**:

1. **Given** a monthly subscriber, **When** they choose "Switch to yearly", **Then** a summary shows the new plan, the full price and currency, that nothing is charged today, and the date it is charged (the current period end); it offers "Confirm switch" and "Keep my plan".
2. **Given** the summary, **When** the owner confirms, **Then** the screen shows the current plan until the date and the new plan from that date, Pro is uninterrupted, and an email confirms it.
3. **Given** a scheduled switch, **When** the date arrives and the payment succeeds, **Then** the new plan's price is charged once and the next date is one new period later.
4. **Given** a scheduled switch, **When** the owner presses "Keep my plan" before the date, **Then** the switch is undone and the renewal is unchanged.
5. **Given** a yearly subscriber, **When** they choose "Switch to monthly", **Then** the same flow applies with the monthly price and the date the monthly charge begins.
6. **Given** a cancelled subscription, **When** the owner looks at the switch action, **Then** it is not offered; they must keep the subscription first.
7. **Given** the team changes a price after the summary was shown but before confirming, **When** the owner confirms, **Then** the summary is shown again with the new price before anything is applied.

---

### User Story 5 - Change the card without contacting anyone (Priority: P2)

A card subscriber replaces the card used for renewals, on the payment company's own secure page, and returns to the screen to see the new short form.

**Why this priority**: Cards expire and get replaced; without this, every such case becomes a failed renewal or a cancellation.

**Independent Test**: Change the card and check the short form updates, the next renewal uses it and no card data appears in any product record, screen or log.

**Acceptance Scenarios**:

1. **Given** an active or failed subscription, **When** the owner presses "Change card", **Then** they are taken to the payment company's secure page to enter the new card, and nothing about the card is typed in the product.
2. **Given** the new card is accepted, **When** the owner returns to the screen, **Then** it shows the new short form and an email confirms the change; the next renewal uses the new card.
3. **Given** the owner abandons the payment company's page or the new card is refused, **When** they return, **Then** the old card and the subscription are unchanged and the screen says so.
4. **Given** the change happens, **When** the product's records, messages and logs are checked, **Then** they hold no card number, security code or bank data.
5. **Given** a cancelled subscription before its end date, **When** the owner opens the screen, **Then** "Change card" is offered; for a Pix payer or an ended subscription it is not.
6. **Given** the new card is accepted at the payment company, **When** the owner never returns to the product, **Then** the change is applied from the payment company's confirmation and shown on the next visit.

---

### User Story 6 - Deleting the account or exporting data covers the subscription (Priority: P2)

Someone who deletes their account with a subscription is told it ends and is never charged again. Someone who exports their data finds their subscription and payment history, and no card data.

**Why this priority**: Privacy and trust: leaving must be as safe as arriving, and the export must be complete without leaking payment details.

**Independent Test**: Delete an account with an active subscription and check the confirmation text, the payment company's cancellation and that no later charge lands; export data of a subscriber and inspect it.

**Acceptance Scenarios**:

1. **Given** an account with a card subscription, **When** its owner starts account deletion, **Then** the confirmation says the subscription ends, that nothing more will be charged and that no refund is made inside the product (with a link to the terms).
2. **Given** the deletion is confirmed, **When** it completes, **Then** the subscription is cancelled with the payment company at once (not at period end), no "Pro ended" email is sent, and no charge is made afterwards.
3. **Given** the payment company cannot be reached during deletion, **When** the owner confirms, **Then** the deletion completes, the cancellation is retried until confirmed, and a charge that still goes through is recorded for the team.
4. **Given** an account without any subscription, **When** the owner starts deletion, **Then** the confirmation shows no subscription text.
5. **Given** a subscriber requests a data export, **When** the file is made, **Then** it includes the subscription and every payment with dates, amounts, currency, plan, method type and state, and contains no card data of any kind.
6. **Given** a Free account that never paid, **When** it exports its data, **Then** the payment part says there is none.

---

### User Story 7 - When the payment company is down, nothing breaks (Priority: P2)

If the payment company cannot be reached, the screen says so, the person keeps the tier they have, and practice goes on.

**Why this priority**: The constitution says a peripheral failure must never interrupt practice or leave the person believing something happened that did not.

**Independent Test**: Make the payment company unavailable, open the screen, try each action, and check tier, messages and practice.

**Acceptance Scenarios**:

1. **Given** the payment company is unavailable, **When** the owner opens the screen, **Then** the product's plan, dates and payments are shown at once and, after the bounded wait (default 5 seconds) fails, are marked "last known", with a message that actions needing the payment company cannot be done now.
2. **Given** the payment company is unavailable, **When** the owner presses "Confirm cancellation", **Then** the screen says plainly that the cancellation was **not done**, that the subscription is **still active and will be charged on DATE**, and how to try again; nothing changes in the product.
3. **Given** the payment company is unavailable, **When** a practice session is in progress or starts, **Then** it works without any message or change of tier.
4. **Given** the company becomes available again, **When** the owner repeats the action, **Then** it completes normally.
5. **Given** an action could not be confirmed, **When** it is later found to have been done at the payment company, **Then** the product reflects the real state and never shows a state that contradicts it.

---

### Edge Cases

- The owner presses an action twice, or from two devices, or in two tabs: one effect, one email, one consistent state.
- A renewal charge arrives while the owner is pressing cancel: the outcome follows the order the payment company recorded; the screen shows the real state after refresh and never double charges.
- The subscriber cancels and the period ends the same minute as a renewal charge: no charge is made after the cancellation was recorded.
- A cancelled subscription whose owner buys Pix or a new card subscription before its end: handled by the plans page of 070 (no overlap, no lost paid day); the screen shows the current and the scheduled period.
- A yearly subscriber who cancels within the first days: the product does not refund; the terms (Q-11) govern and are linked from the cancellation confirmation.
- Time zones: dates follow the zone the product already uses for the person; the end of a period is the same instant everywhere.
- A subscription bought on the 31st or on 29 February: dates follow the calendar rule of 070.
- The card used for renewals expires before the next renewal: nothing is said in this slice except the failed-renewal flow if it fails (no extra reminder emails).
- A refund or chargeback is reported by the payment company: the history labels the payment and the team is notified as in 070; tier and period do not change automatically.
- A receipt is requested for a payment that is not the owner's, or with a tampered address: it is answered as a page that does not exist.
- Sales are closed again while someone is in grace or scheduled to switch: everything in this feature keeps working for them.
- The email service is down: the action still succeeds and the screen shows the outcome; the email is retried; a missing email never changes a tier.
- A person signs in with another method (066, 067): the subscription belongs to the account, not to the method.
- Accessibility: the screen, each confirmation, the receipts and every message work by keyboard, announce state changes to assistive technology, keep 4.5:1 contrast and 44-point targets, never depend on color alone, and respect reduced motion.
- The screen works from 320 to 1920 points wide; on a small screen the confirm button stays next to the summary of what it will do.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A signed-in person MUST be able to open a "Subscription" screen from the account menu. It MUST exist for every account that has ever paid, whether or not sales are open; for an account that has never paid it MUST lead to the plans page while sales are open and MUST NOT exist (direct address answers as a page that does not exist) while sales are closed. "Ever paid" means at least one payment record of feature 070 in any state; an account on Pro without a payment (e.g. a trial) follows the never-paid rule.
- **FR-002**: For a card subscriber the screen MUST show the plan (monthly or yearly), the price and currency, the payment method in short form (kind of card and last four digits only), the state, and the date of the next charge or, when cancelled, the date Pro ends. For a Pix payer it MUST show the plan, the amount, "Pix", the date Pro ends with the statement that nothing renews, and a link to buy another period.
- **FR-003**: The screen MUST list the account's payments, newest first, each with date, plan and period covered, amount, currency, method type, state (paid, refunded, disputed) and a receipt.
- **FR-004**: A receipt MUST show the date, plan and period covered, amount and currency, payment method in short form, the payment company's reference and the seller's name, MUST be printable or savable, and MUST be reachable only by the account it belongs to (any other request answers as a page that does not exist). Every payment record has a receipt, including refunded or disputed ones, which the receipt labels as such. The seller's name is held in one place with the prices and sales MUST NOT open while it is unset. It is a receipt for a person and not an invoice for a company.
- **FR-005**: A card subscriber MUST be able to cancel in two presses on the screen ("Cancel subscription", then "Confirm cancellation"), with no email, call, form or mandatory reason. The first press MUST show what will happen: the last day of Pro, that nothing more is charged, and that nothing is deleted.
- **FR-006**: Cancelling MUST stop every later charge and keep Pro until the end of the paid period, with that date shown on the screen. Until that date the owner MUST be able to undo it with one press, with no charge and the next charge date unchanged, whatever the sales state. Cancelling MUST discard a scheduled plan switch; undoing the cancellation MUST restore the renewal on the current plan.
- **FR-007**: When a cancelled subscription reaches the end of its paid period the account MUST move to Free under the usual rules and no charge MUST be made.
- **FR-008**: A renewal that the payment company cannot charge on its due date MUST start a grace of 7 days from that due date, held in one place with the other tier values, during which the account stays on Pro and the charge is retried at least three times, the last within the final 24 hours. The grace ends at the due instant plus 7 calendar days (same instant of day) and the account is Free from that instant. Cancelling during the grace MUST stop the retries and keep Pro until the grace end.
- **FR-009**: During the grace the person MUST be told, on the screen and by email, what happened, how to fix it (change the card) and the date the grace ends, in plain words and without an error code.
- **FR-010**: If the charge succeeds during the grace, by a retry or after a card change, Pro MUST continue without a gap, the renewed period MUST count from the original due date, the person MUST be charged once for it, and the notice MUST disappear.
- **FR-011**: If the grace ends with no successful payment, the subscription MUST end, the account MUST move to Free under the usual rules, no further attempts MUST be made, and the screen and an email MUST say why. A payment for that renewal confirmed after the grace ended MUST be honored once, restoring Pro for the one period it pays from the original due date, without resuming automatic renewal; the screen then shows "Pro until DATE — does not renew".
- **FR-012**: When Pro ends for any reason (cancelled period ended, renewal not fixed within the grace, Pix period ended, account deleted) the account MUST move to Free under the usual rules of PR-3: nothing is deleted, what exceeds the Free limits becomes read-only and returns with Pro, and the reason and date MUST be kept so the screen can say why.
- **FR-013**: A card subscriber MUST be able to switch between monthly and yearly. The summary before confirming MUST show the new plan, the full amount due and its currency, that nothing is charged today, and the date it is charged. The change MUST take effect at the next renewal with no paid day lost and MUST be undoable until then.
- **FR-014**: Switching plan MUST NOT be offered to a Pix payer, to a cancelled subscription or during a failed-renewal grace; the screen MUST say why and what to do.
- **FR-015**: A card subscriber whose subscription has not ended (active, in grace, or cancelled before its end date) MUST be able to change the card used for renewals on the payment company's own secure page; it MUST NOT be offered to a Pix payer or an ended subscription. The outcome MUST be applied from the payment company's confirmation even if the owner never returns to the product. On success the screen MUST show the new short form and an email MUST confirm it; on abandon or refusal nothing MUST change and the person MUST be told.
- **FR-016**: Card numbers, security codes and bank login data MUST NOT reach, be stored, logged, shown or exported by the product. Only the short form (kind and last four digits) MAY be kept, for display on the screen and receipts, and MUST NOT appear in the data export.
- **FR-017**: Every action on the screen MUST be applied only on explicit press; opening, leaving or reloading a screen MUST NOT cancel, switch, charge or change anything (constitution IX).
- **FR-018**: Every action MUST be applied exactly once: the same press repeated, at once or from several devices, MUST produce one effect, one record and one email.
- **FR-019**: The account deletion confirmation MUST state, for an account with a subscription, that the subscription ends, that nothing more is charged and that no refund is made inside the product, with a link to the terms. The subscription MUST be cancelled with the payment company at once (not at period end) as part of the deletion, dropping any scheduled switch and grace retries, and no charge MUST be made afterwards.
- **FR-020**: Account deletion MUST complete even if the payment company cannot be reached; the cancellation MUST be retried until confirmed, and any charge that still goes through for a deleted account MUST be recorded for the team as a payment issue (feature 070).
- **FR-021**: The data export MUST include the subscription (plan, state, currency, period dates, next charge or end date) and every payment (date, amount, currency, plan, method type, state), as plain data, and MUST contain no card data of any kind.
- **FR-022**: When the payment company is unavailable the person MUST keep their tier and practice MUST be unaffected. The screen MUST render at once from the product's records and then read the payment company's state with a bounded wait (held in one place, default 5 seconds); if that read fails or times out it MUST show the data marked "last known", explain that actions needing the payment company cannot be done now, and report any action it could not confirm as **not done**, with the consequence stated (for a cancellation: still active and charged on its date).
- **FR-023**: The product MUST never show a state it cannot confirm: after an unconfirmed action, the real state at the payment company MUST be read again and reflected; the product's record and the payment company's record MUST agree after any interruption.
- **FR-024**: Emails MUST be sent once per event for: cancellation confirmed (stating the end date and, if one was scheduled, that the plan switch will not happen), cancellation undone, plan switch scheduled or undone by the owner, renewal failed, Pro ended because a renewal was not fixed within the grace (with the reason), and card changed. A cancelled period reaching its end, a Pix period ending (beyond feature 070's opt-in reminder) and an account deletion MUST NOT send a Pro-ended email. They are service messages about the person's own subscription, in the account's language at the moment of sending, falling back to English, sent only to the account's email. No other email is introduced by this feature.
- **FR-025**: A failure of the email service or the payment company, or a tier change, MUST NOT interrupt a practice session in progress (constitution I, PR-5); a missed email MUST be retried and MUST NOT change a tier.
- **FR-026**: Renewals MUST keep the price the subscriber bought; a price change by the team MUST NOT change an existing renewal or a confirmed scheduled switch. A plan switch MUST use the price shown at confirmation, and the summary MUST be shown again if the price changed before confirming.
- **FR-027**: Refunds, chargebacks, invoices for companies and pausing MUST NOT be part of this feature. A payment the payment company reports as refunded or charged back MUST be labelled so in the history and recorded for the team as in feature 070, with no automatic change of tier or period.
- **FR-028**: The screen and the confirmations MUST link to the terms and the privacy policy, which MUST state the cancellation rule, the grace rule and the refund rule (Q-11) before sales open.
- **FR-029**: Every text, price, date and message MUST exist in Portuguese and English, with correct plurals and interpolation; the screen MUST follow the design system (constitution VIII), work from 320 to 1920 points wide, meet the accessibility rules of constitution V, and keep each action's confirmation next to the summary of what it will do.
- **FR-030**: Every case "recorded for the team" in this feature (an unconfirmed cancellation at deletion, a late charge for a deleted account, a refund or chargeback notice, a state mismatch found when reading the payment company's record) MUST create a durable payment-issue entry as defined in feature 070, never holding card data.

### Key Entities

- **Subscription (card)**: the arrangement that renews by itself, from feature 070; this feature adds its cancellation (requested on, effective on), a scheduled plan switch (new plan, new amount, effective on), the short form of the payment method, and the reason and date it ended.
- **Pro period**: the paid stretch of time from feature 070; this feature ends it on cancellation, failure or deletion and keeps it without gap on a fixed renewal.
- **Failed renewal (grace)**: a renewal not charged on its due date: original due date, grace end date, attempts made, and outcome (fixed, expired).
- **Payment record**: a confirmed payment from feature 070; this feature adds its state (paid, refunded, disputed) and its receipt.
- **Receipt**: the readable proof of one payment for its owner, built from the payment record.
- **Plan switch**: the change of plan at the next renewal, with its summary, state (scheduled, undone, discarded by cancellation, applied) and dates.
- **Subscription event**: a durable entry for each action and outcome (cancelled, cancellation undone, switch scheduled, switch undone, renewal failed, renewal fixed, ended with reason, card changed), used for the emails, the screen's messages and the team; no card data.
- **Short form of payment method**: the kind of card and its last four digits, or "Pix"; display only.
- **Payment issue**: the durable entry for the team defined in feature 070.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A subscriber can go from the account menu to a confirmed cancellation in under 30 seconds and at most two presses after opening the screen, with no other person involved.
- **SC-002**: 100% of cancelled subscriptions make no charge after the cancellation and keep Pro until the paid period ends, with that date shown.
- **SC-003**: 100% of cancellations can be undone until the period ends, with no charge and an unchanged next charge date.
- **SC-004**: For 100% of failed renewals, the account stays on Pro for 7 days from the due date, and the person sees the notice on screen and receives the email within 5 minutes of the failure.
- **SC-005**: For 100% of failed renewals fixed within the 7 days, Pro has no gap and the person is charged exactly once.
- **SC-006**: For 100% of failed renewals not fixed within 7 days, the account is Free on the eighth day, nothing is deleted, and the screen states the reason.
- **SC-007**: In 100% of plan switches the person sees the amount, the currency and the charge date before confirming, and the amount charged later equals the amount shown.
- **SC-008**: Across 100 repeated or simultaneous presses of the same action, 100% result in exactly one effect and one email.
- **SC-009**: Card data appears in 0 product records (beyond the display short form), messages, logs, receipts and exports.
- **SC-010**: For 100% of account deletions with a subscription, the confirmation mentions the subscription and no charge is made afterwards.
- **SC-011**: 100% of data exports of subscribers include the subscription and payment dates and amounts.
- **SC-012**: With the payment company unavailable, 0 practice sessions are interrupted, 0 tiers change, and 100% of unconfirmed actions are reported as not done.
- **SC-013**: With sales closed, 0 screens, links or texts mention subscriptions for accounts that never paid, while 100% of accounts that paid can still open the screen and cancel.

## Assumptions

- Feature 070 delivered purchases, card subscriptions with renewal, Pix periods, payment records, payment issues, the sales state (closed by default) and the prices in one place; this feature builds the management, cancellation, switching, card change, failed-renewal grace and receipts on top of them.
- Sales stay closed in every environment until the team opens them with feature 005's action; this feature is verified with sales marked open by the team or the test tooling and with the payment company simulated.
- The payment company is the one chosen in feature 070's plan; this spec names none. It must support cancelling at period end, plan switching, card change on its own secure page, retries of failed renewals and a way to read a subscription's real state.
- The length of the grace (7 days), the minimum number of retries (3), the bounded wait for the payment company (5 seconds) and the seller's name are values held in one place and may change without hunting for constants; a "reason for cancelling" is not asked in this version.
- A switch of plan takes effect at the next renewal with no proration and no refund, so no paid day is lost; a choice to switch immediately with prorating is out of scope and may be a later feature.
- Receipts are for people; invoices for companies, tax documents beyond the receipt, pausing and refunds inside the product are out of scope.
- Refund policy and the right of withdrawal (Q-11) are a legal answer needed before sales open; this feature links to the terms and does not decide the policy.
- What accounting law requires to be kept after an account is deleted is decided in the terms and the privacy policy; this feature removes the personal link as far as the existing deletion feature does and keeps no card data at all.
- The trial (005), coupons, gift subscriptions, team plans and app-store sales are out of scope; a person on Pro without a payment has no payment items here.
- Dates follow the zone the product already uses for the person; periods follow the calendar rule of feature 070.
- The email service is the existing one; these messages are service messages about the person's own subscription and are not governed by the opt-in rule for reminders.
