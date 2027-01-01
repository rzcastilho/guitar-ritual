# Feature Specification: Subscribe to Pro

**Feature Branch**: `feature/070-subscribe-to-pro`

**Created**: 2027-01-01

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/013-pro-subscription/003-subscribe-to-pro.md (id 003, subscribe-to-pro)"

## Clarifications

### Session 2027-01-01

Sources: the breakdown brief `013-pro-subscription/003-subscribe-to-pro.md`, `11-pro-tier.md` (rules PR-1 to PR-7 and the tier table), the constitution (principle I practice never stalls, IV privacy and untrusted content, V bilingual and accessible, VI agnostic specs, VIII design system, IX free practice and fair Pro), the delivered features 057-account-tiers (tier stored with the account), 068-free-tier-limits and 069-pro-only-tools (what Free lacks), and the neighbouring briefs 004 (manage, cancel, failed renewals) and 005 (trial, opening sales). Every item below is derived from those sources or is an assumed default; none needed a human answer.

- Q: What can a person buy? → A (brief): Pro, as a monthly or a yearly plan. Card: US$5 a month or US$39 a year, renewing by itself until cancelled. Brazil: a lower price in Brazilian reais, by card or by Pix. Pix buys exactly one month or one year and never renews by itself.
- Q: How is "in Brazil" decided? → A (assumed default): the buyer says it. The plans page offers "I am paying from Brazil" choice, preselected when the interface language is Portuguese, and never guessed from the network address (constitution IV). Choosing it switches the prices to reais and adds Pix; the card stays available. The buyer can change the choice before confirming.
- Q: What is the Brazilian price? → A (brief open question, assumed default): the brief leaves it unset. It is a value the team sets before sales open, in the same single place as the dollar prices. While any price is unset, sales cannot be opened and no price is shown. Working placeholder for tests and review only, not a decision: R$ 19,90 a month and R$ 149 a year.
- Q: Where are prices kept? → A (derived, constitution IX): in one place, with the tier values, so a price can change without hunting for constants. The plans page, the confirmation before paying, the confirmation email and every record read the same value. A price change affects only purchases made afterwards.
- Q: What does the buyer see before confirming? → A (brief): the full price, the currency, the period, and the date of the next charge (card) or the date Pro ends (Pix). Taxes: the shown price is the price charged (assumed: any tax is included and never added afterwards).
- Q: How is the minimum age handled? → A (brief open question Q-12, assumed default): 18 is a placeholder held in one place. The buyer confirms being at least that age with an unticked box; without it the purchase cannot start. The date of the confirmation is recorded with the payment. The product does not verify age.
- Q: Where is the payment typed? → A (brief, constitution IV): on the payment company's own secure page. Card numbers, security codes and bank details never reach or stay in the product, in any screen, record, message or log. The product keeps only what it needs to know who paid what and until when.
- Q: Which payment company? → A (brief open question): not chosen here. This spec names none; the plan must pick one that supports cards, Pix, both currencies and subscriptions, and must record the choice (constitution VI).
- Q: When does Pro start and end? → A (brief): Pro starts the moment the payment is confirmed. A card subscription runs one period (month or year) and each successful renewal adds one more. A Pix payment runs one period from confirmation and then ends. Failed renewals, the seven-day grace, cancelling, switching plan and changing card belong to 004; in this slice an unpaid renewal simply means Pro ends when the paid period ends.
- Q: What about an expired Pix purchase and renewing with Pix? → A (derived from the brief): a Pix code is valid for 30 minutes (assumed), shown on screen with its remaining time. An unpaid code creates no charge and no Pro; the buyer can ask for a new one. A Pix user who asked for it is reminded by email 7 days before Pro ends; every Pix user can buy another period from the plans page from that moment; the new period starts when the current one ends, so no paid day is lost.
- Q: Is the 7-day Pix reminder allowed by the opt-in rule for reminders? → A (derived, constitution IV "Reminders MUST be opt-in, with a way to stop them in every message"): only as an opt-in. The Pix summary offers an unticked box "Email me 7 days before Pro ends", next to the statement that Pix does not renew by itself; that label is the notice before paying of what will be sent. The reminder is sent only if the box was ticked for the purchase that set the current end, each message carries a way to stop it, and neither ticking nor stopping changes Pro.
- Q: What happens to a payment that arrives when the page is closed, late or twice? → A (brief): the account is credited from the payment company's confirmation, not from the page. A confirmation that arrives after the code expired but carries a real payment is honored, because a paid buyer must never be left on Free. The same confirmation twice, or in any order, grants Pro once and leaves one charge.
- Q: How are forged confirmations handled? → A (brief): a confirmation whose authenticity cannot be verified is rejected with no effect on any account and no detail in the answer, and the attempt is recorded for the team.
- Q: Who sees the plans page? → A (brief, PR-6): only signed-in people, and only after the team opens sales with a deliberate action outside the product (feature 005). Before that, the page, its links, prices and buttons do not exist for anyone, and a direct address answers as any page that does not exist. Payment confirmations already on their way are still honored after sales are closed again.
- Q: Does this slice change anything for accounts today? → A (derived, PR-6): no. Every account is on Pro until sales open, so no one sees anything new. This feature is verified with sales marked open by the team or the test tooling, and with accounts placed on Free by the same means.

### Session 2027-01-01 (clarify review)

Sources as above, plus the code of feature 057 (the tier is a field of the account and no sales state exists yet) and the brief of 005 (its prerequisites are 001 to 004). No item needed a human answer: the open price, age and vendor questions are values or plan choices behind the sales gate, not product forks this slice must settle.

- Q: Where does the sales state come from, if 005 builds the opening action? → A (assumed default, cross-feature contract): this feature creates the sales state as a single server-side setting, **closed by default** on every environment, readable by the product and changeable only by team tooling outside the product (no screen, no request, no user action changes it). Feature 005 adds the deliberate opening action and its effects (trial, emails, landing page) on top of the same setting. A fresh install, a test database and production all start closed.
- Q: Can sales open before cancelling exists? → A (derived, constitution IX "cancelling MUST be possible inside the product", brief 005 prerequisites 001–004): no. Sales MUST NOT be opened while feature 004 (cancel inside the product) is not delivered, nor while any of the four prices is unset. This feature ships behind the closed gate.
- Q: At what price does an existing card subscription renew after the team changes a price? → A (assumed default, conventional consumer practice): at the price the subscriber bought. A price change applies only to purchases started after it; moving existing subscribers to a new price needs notice and belongs to a later feature. Testable: change the monthly price, renew an existing subscription, the renewal charges the old amount.
- Q: A Pix buyer in the last 7 days of a Pix period — which offers do they get? → A (assumed default): both methods. Pix: a new Pix period starts when the current one ends (FR-019). Card: charged at confirmation; the subscription's first paid period starts when the current Pix period ends, so the next charge date is that end plus one period; the summary shows both dates. No paid day is lost and no period overlaps.
- Q: What happens to older unpaid Pix codes when the buyer makes a new one? → A (assumed default): making a new code voids every earlier unpaid code of that account with the payment company, so at most one usable code exists per account. If a payment still lands on an older code, the buyer paid, so it is honored: it adds one period after the current paid end and is recorded for the team as a possible duplicate.
- Q: What counts as "one month" and "one year" for a Pix period? → A (assumed default): the same calendar rule as a card: the same day one month (or one year) later, or the last day of a shorter month (31 Jan → 28/29 Feb; 29 Feb → 28 Feb next year), at the same instant of day as the confirmation.
- Q: What does "recorded for the team" mean? → A (assumed default): a durable payment-issue entry (kind, account if known, payment company reference, amount, currency, time), never holding card data, that the team can list with its own tooling. No in-product team screen in this slice. Kinds: forged confirmation, unknown or deleted account, amount/currency/plan mismatch, duplicate paid purchase, refund or chargeback notice.
- Q: What if the payment company reports a refund or a chargeback? → A (assumed default, 004 excludes in-product refunds): the notice is verified like any confirmation, recorded for the team, and does not change the account's tier or paid period automatically in this slice.
- Q: Does the buyer accept the terms separately? → A (assumed default): no extra box. The summary states, next to the continue button, that continuing accepts the terms and the privacy policy, with links to both (FR-025). The age box is the only required box; the optional Pix reminder box (FR-019) starts unticked.
- Q: What is kept when a visitor signs in to subscribe? → A (assumed default): the plan (monthly or yearly), the "paying from Brazil" choice and the method come back selected; the age box (and the optional Pix reminder box) comes back unticked and must be ticked by the signed-in account.
- Q: In which language are the payment emails? → A (assumed default): the account's interface language at the moment the email is sent, falling back to English; the same for the Pix reminder.
- Q: Can someone outside Brazil choose "paying from Brazil" for the lower price? → A (assumed default): the choice is self-declared and not checked by the product (constitution IV forbids guessing from the network address); any check the payment company applies to reais or Pix payments stands, and a refused payment follows FR-013.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Compare Free and Pro and see the full price (Priority: P1)

A guitarist who wants more depth opens the plans page from the account menu. In plain words, side by side, it says what Free gives, what stays free forever, and what Pro adds, and it offers a monthly and a yearly subscription. Before anything is paid, the buyer sees the full price, the currency, the period and when the next charge happens.

**Why this priority**: Nobody can buy what they cannot understand. A clear comparison and an honest price are also the promise the constitution makes: fair Pro, nothing hidden.

**Independent Test**: With sales open and a signed-in Free account, open the plans page in both languages and check the comparison, the two offers and the price summary for each, in dollars and in reais.

**Acceptance Scenarios**:

1. **Given** sales are open and a signed-in Free account, **When** the person opens the plans page, **Then** they see a Free column and a Pro column in plain words, a line that the daily practice loop (weekly plan, timer, fixed metronome, tuner, tempo log, this week's progress, gallery browsing, copying and publishing) stays free, and the monthly and yearly offers.
2. **Given** the plans page, **When** the person looks at the limits and tools listed for each tier, **Then** every number and every Pro tool comes from the same single source that enforces them, so the page can never disagree with what the product allows.
3. **Given** the buyer chooses the yearly offer in dollars, **When** the summary before confirming appears, **Then** it says US$39, the currency (US dollars), the period (one year), and the date of the next charge, one year from today.
4. **Given** the buyer says they pay from Brazil, **When** the page updates, **Then** the prices are in reais, Pix appears as a payment method next to card, and for a Pix choice the summary says there is no automatic renewal and shows the date Pro ends instead of a next charge.
5. **Given** the summary, **When** the buyer has not ticked the 18-or-older confirmation, **Then** the button to continue to payment is not usable and the page says why.
6. **Given** the interface language is Portuguese, **When** the page is shown, **Then** every text, price format and date is in Portuguese, and the same holds in English.

---

### User Story 2 - Pay by card and become Pro (Priority: P1)

The buyer confirms a monthly or yearly plan, is taken to the payment company's own secure page, types the card there and returns. The account is on Pro within a minute, with a confirmation on screen and by email. The subscription renews by itself until cancelled.

**Why this priority**: This is the reason for the feature: money in, Pro on. It is also the riskiest flow, so it must be exact.

**Independent Test**: With a test payment company, subscribe by card, return to the product and check the account tier, the on-screen confirmation, the email and the record.

**Acceptance Scenarios**:

1. **Given** the confirmed summary, **When** the buyer continues, **Then** they are sent to the payment company's own page, and no field for card data exists in the product.
2. **Given** a card payment that succeeds, **When** the confirmation arrives, **Then** the account is on Pro within one minute of the payment, the buyer sees a confirmation with the plan, the amount, the currency and the next charge date, and receives the same by email.
3. **Given** the buyer returns to the product before the confirmation has arrived, **When** the page is shown, **Then** it says the payment is being confirmed, updates by itself when Pro starts, and does not offer a second purchase.
4. **Given** a card subscription, **When** the period ends and the renewal is paid, **Then** Pro continues with no gap and one more period is recorded.
5. **Given** a card that is refused, **When** the buyer returns, **Then** they are told the payment did not go through and what to do (try again or use another card), the account is unchanged, no subscription exists, and a new attempt can start at once.
6. **Given** the buyer leaves the payment page without paying, **When** they return to the product, **Then** the account is unchanged and the plans page is shown as before.

---

### User Story 3 - Pay with Pix in Brazil, even with the page closed (Priority: P1)

A buyer in Brazil chooses Pix, gets a Pix code (and a QR image), pays in their bank app, and becomes Pro. The payment may come minutes later with the browser closed; the account still becomes Pro. Pix buys one month or one year and does not renew by itself.

**Why this priority**: Pix is how many buyers in Brazil prefer to pay, and it is the flow where the user is least connected to the product at the moment of payment.

**Independent Test**: Generate a Pix code, close the page, send a confirmed payment ten minutes later, and open the product: the account is Pro. Repeat with a code left to expire.

**Acceptance Scenarios**:

1. **Given** a buyer in Brazil who chose Pix, **When** they continue, **Then** they get a Pix code and a QR image with the amount in reais, the period, the time the code remains valid, and the date Pro will end, all before paying.
2. **Given** a generated code, **When** the buyer closes the page and pays ten minutes later, **Then** the account becomes Pro within one minute of the confirmation, without the page having been open, and the buyer gets the confirmation email.
3. **Given** the page is still open when the payment is confirmed, **When** the confirmation arrives, **Then** the page shows the confirmation by itself, with no reload.
4. **Given** a code that expires unpaid, **When** its time is over, **Then** no charge exists, the account is unchanged, and the plans page offers to make a new code.
5. **Given** a Pix purchase, **When** the paid period ends and nothing else was bought, **Then** Pro ends at that moment with no charge, and the account moves to Free under its usual rules (nothing is deleted, extras become read-only).
6. **Given** a Pix buyer who ticked "Email me 7 days before Pro ends" on the summary, 7 days before Pro ends, **When** the time arrives, **Then** an email says when Pro ends, that nothing renews by itself, and where to buy another period, and a way to stop such messages is in it. A Pix buyer who left the box unticked gets no reminder.
7. **Given** a Pix buyer within the last 7 days of Pro (or after it ended), **When** they open the plans page, **Then** they can buy another period, and a new period bought before the end starts when the current one ends.

---

### User Story 4 - A payment confirmation is trusted only when it is true and counted once (Priority: P1)

Confirmations from the payment company may repeat, arrive out of order, arrive late, or be forged by someone who wants Pro for free. The account must end in the right state in every case, and money must never be taken without Pro or Pro given without money.

**Why this priority**: Money and entitlement together. An error here costs trust or revenue permanently.

**Independent Test**: Send the same confirmation twice, a confirmation with a bad signature, a confirmation for an unknown account, and confirmations out of order; check the accounts and the records after each.

**Acceptance Scenarios**:

1. **Given** a payment confirmation, **When** the same confirmation arrives a second time (even at the same moment), **Then** Pro is granted once, exactly one payment record and one charge exist, and one confirmation email is sent.
2. **Given** a confirmation that cannot be verified as coming from the payment company, **When** it arrives, **Then** it is rejected, no account changes, nothing is recorded as a payment, and the answer gives no detail.
3. **Given** a confirmation for an account that no longer exists, **When** it arrives, **Then** nothing is granted and the case is recorded for the team to resolve, because money may have been taken.
4. **Given** a renewal confirmation that arrives before the confirmation of the first payment, **When** both have arrived, **Then** the account shows the correct final period, with each payment counted once.
5. **Given** a confirmation that arrives after a Pix code expired, **When** it carries a real payment, **Then** Pro is granted, because the buyer paid.
6. **Given** sales were closed again after a buyer started paying, **When** that buyer's confirmation arrives, **Then** it is honored.

---

### User Story 5 - A subscriber sees the current plan, not a second purchase (Priority: P2)

Someone who already subscribes opens the plans page and sees their current plan, its period and what happens next, instead of offers to buy again.

**Why this priority**: Prevents paying twice, which is the fastest way to a refund request and a lost customer.

**Independent Test**: With a card subscriber, a Pix buyer mid-period and a Free account, open the plans page and compare what each sees.

**Acceptance Scenarios**:

1. **Given** an account with an active card subscription, **When** it opens the plans page, **Then** it sees "Your plan: Pro", monthly or yearly, the price, the date of the next charge, and no purchase buttons.
2. **Given** an account with a Pix period running and more than 7 days left, **When** it opens the plans page, **Then** it sees its plan and the date Pro ends, and no purchase buttons.
3. **Given** two browser tabs that both started a purchase, **When** the first is paid, **Then** the second cannot be paid: it is stopped before payment with a message that the account is already on Pro. If a second payment somehow succeeds, it is not lost: it is recorded for the team to resolve and the account is never charged silently again.
4. **Given** an account that is on Pro without having bought (for example during a trial of feature 005), **When** it buys, **Then** Pro continues with no gap and the paid period is counted from the payment.
5. **Given** the buyer's Pro has ended, **When** they open the plans page, **Then** they see the offers again.

---

### User Story 6 - Nothing is visible until the team opens sales (Priority: P2)

Until the team opens sales, no user sees the plans page, its links, prices or any mention of buying.

**Why this priority**: Constitution IX and PR-6: every account is on Pro with no price visible until a deliberate action. Charging must be impossible before that, but the code ships now.

**Independent Test**: With sales closed, look for the page and every link to it as a signed-in user and as a visitor, and request the page directly.

**Acceptance Scenarios**:

1. **Given** sales are closed, **When** a signed-in person or a visitor uses the product, **Then** no menu, button, banner or text mentions plans, prices or buying, and the plans page address answers as a page that does not exist.
2. **Given** sales are closed, **When** anyone tries to start a payment by any other route, **Then** it is refused and nothing is created with the payment company.
3. **Given** sales are opened by the team, **When** a signed-in person reloads, **Then** the plans page and its links appear, with no release of the product needed.
4. **Given** a visitor who is not signed in, **When** they choose to subscribe after sales are open, **Then** they are asked to sign in first and come back to the plans page with their choice kept.

---

### User Story 7 - A payment problem never touches practice (Priority: P2)

When the payment company is slow or down, a card is refused, a code expires or the email fails, the person keeps practicing and keeps the tier they had.

**Why this priority**: Constitution I and PR-5: a failure of payment or email must never interrupt a practice session.

**Independent Test**: Simulate the payment company unavailable, a refused card, a failed email and a tier change during a running session.

**Acceptance Scenarios**:

1. **Given** the payment company is unavailable when the buyer continues, **When** the page answers, **Then** it says the payment could not be started, that nothing was charged and nothing changed, and offers to try again later. No half-made purchase remains.
2. **Given** the confirmation email fails to send, **When** the payment is confirmed, **Then** Pro is still granted and shown on screen, and the email is retried.
3. **Given** a practice session in progress, **When** Pro starts because of a payment, **Then** the session continues untouched and the new tools appear when the person next opens a block or reloads, without stopping the timer or metronome.
4. **Given** the buyer is offline, **When** they open the plans page, **Then** they are told a connection is needed to buy, and practice, including offline practice, is unaffected.

---

### Edge Cases

- The buyer double-clicks "continue to payment": one purchase is started, not two.
- The buyer changes plan or currency after reaching the summary: the summary recalculates, and only the last choice goes to payment.
- The buyer goes back after paying and pays again with the browser's back button: the second attempt is stopped because the account is already on Pro (Story 5).
- A card payment is pending for a long time (extra bank check): the page says it is being confirmed, the account stays as it was, and Pro starts when it is confirmed; the buyer is not asked to pay again.
- A refused card, a cancelled payment and an expired Pix code leave no subscription, no Pro, no charge and no record of a payment.
- The amount or currency in a confirmation does not match the price of the plan bought: the confirmation is not applied and the case is recorded for the team.
- A monthly plan bought on the 31st: the next charge date is the same day one month later, or the last day of a shorter month; the same for yearly on 29 February.
- Time zones: dates shown to the buyer follow the zone the product already uses for the person, and the end of a Pix period is the same instant everywhere.
- A price is changed by the team while a buyer is on the summary: the buyer pays the price shown when they confirmed; a purchase made after the change uses the new price.
- A person who has changed their sign-in method (feature 067) or signs in by email (066) buys normally: the purchase belongs to the account, not to the method.
- The account is deleted after buying: what happens to the subscription belongs to feature 004; in this slice, a confirmation for a deleted account is handled as in Story 4.
- A Pix buyer who opted in to the reminder gets a way to stop it in the reminder email and in the confirmation email, and stopping does not change Pro.
- The email address of the account is the only address used; no payment email is sent to an address typed at the payment company.
- Accessibility: the plans page, the summary, the Pix code (with a button to copy it) and every message work by keyboard, announce state changes to assistive technology, keep 4.5:1 contrast and 44-point targets, and never depend on color alone; the Pix QR image has a text alternative and the copy-paste code is the equal alternative.
- The page works from 320 to 1920 points wide; on a small screen the price summary stays visible next to the button that confirms it.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The sales state MUST be one server-side setting, closed by default on every environment, changeable only by team tooling outside the product, and never by a screen, a request or a user action. Sales MUST NOT open while feature 004 (cancelling inside the product) is not delivered or while any price is unset. While sales are closed, the system MUST show no plans page, link, banner, price or mention of buying to anyone, MUST answer a direct request for the plans page as for a page that does not exist, and MUST refuse to start a payment by any route.
- **FR-002**: While sales are open, a signed-in person MUST be able to open a plans page from the account menu; a visitor who chooses to subscribe MUST be asked to sign in and returned to the page with the choice kept.
- **FR-003**: The plans page MUST compare Free and Pro in plain words, state what stays free (the daily practice loop of PR-1), and offer a monthly and a yearly plan. Every limit and tool it lists MUST be read from the single source of tier values; the page MUST hold no copy of a tier value.
- **FR-004**: Prices MUST come from one place: US$5 a month and US$39 a year, and a team-set price in Brazilian reais for each period. Sales MUST NOT open while any price is unset. The page, the summary, the emails and the records MUST read the same value, and a change MUST affect only purchases started after it; an existing card subscription MUST renew at the price it was bought at.
- **FR-005**: The buyer MUST be able to say they are paying from Brazil, preselected when the language is Portuguese and never guessed from the network address. That choice MUST switch prices to reais and offer Pix alongside card.
- **FR-006**: Before the buyer confirms, a summary MUST show the full price, the currency, the period and, for a card, the date of the next charge, or, for Pix, that nothing renews and the date Pro ends. The charged amount MUST equal the amount shown.
- **FR-007**: The buyer MUST confirm being at least the minimum age (18, held in one place) before paying; without the confirmation the purchase MUST NOT start. The date of the confirmation MUST be recorded with the payment.
- **FR-008**: Payment details MUST be typed only on the payment company's own secure page. Card numbers, security codes and bank login data MUST NOT reach, be stored, logged or shown by the product.
- **FR-009**: A card purchase MUST create a subscription that renews by itself each period until cancelled, and each successful renewal MUST extend Pro by one period without a gap.
- **FR-010**: In Brazil, a Pix purchase MUST buy exactly one month or one year with no automatic renewal, and MUST show the Pix code, a QR image, the amount in reais, the period and the time the code stays valid before the buyer pays.
- **FR-011**: A Pix code MUST stay valid for 30 minutes; an unpaid code MUST create no charge and no Pro, and MUST let the buyer make a new one. Making a new code MUST void every earlier unpaid code of the account, so at most one usable code exists; a payment that still lands on a voided or expired code MUST be honored, add one period after the current paid end, and be recorded for the team.
- **FR-012**: Pro MUST start when the payment is confirmed by the payment company, independent of whether the buyer's page is open, and for a card within one minute of the payment. The buyer MUST get a confirmation on screen (by itself, with no reload, if the page is open) and by email, stating the plan, the amount, the currency and the next charge date or the end date.
- **FR-013**: A refused or cancelled payment MUST leave the account, its tier and its records unchanged, MUST tell the buyer what happened and what to do without an error code, and MUST allow a new attempt at once.
- **FR-014**: A payment confirmation MUST be applied exactly once: the same confirmation received twice, at once or later, MUST grant Pro once, leave one payment record, one charge and one confirmation email.
- **FR-015**: A confirmation whose authenticity cannot be verified MUST be rejected with no effect on any account and no detail in the answer, and the attempt MUST be recorded for the team.
- **FR-016**: A confirmation MUST be applied only if its account, plan, amount and currency match a purchase the product started; a mismatch, or an account that no longer exists, MUST change nothing and MUST be recorded for the team.
- **FR-017**: A confirmation that carries a real payment MUST be honored even if it arrives after the Pix code expired, after sales were closed again, or out of order with another one; the final paid period of the account MUST be the same whatever the order.
- **FR-018**: An account with an active subscription, or with a Pix period having more than 7 days left, MUST see its current plan (plan, period, price, next charge or end date) on the plans page instead of purchase offers, and a second purchase MUST be stopped before payment, including from another tab or device.
- **FR-019**: The Pix summary MUST offer an unticked, optional box to be emailed 7 days before Pro ends, shown before paying with the statement that nothing renews by itself (constitution IV, reminders opt-in). A Pix buyer who ticked it MUST receive an email 7 days before Pro ends, saying when it ends, that nothing renews by itself and where to buy again, with a way to stop such messages in it; a buyer who did not tick it MUST receive no reminder. From that moment until and after the end, the plans page MUST let them buy another period, and a period bought before the end MUST start when the current one ends. Both methods MUST be offered then: a Pix period starts at the current end; a card subscription is charged at confirmation, its first period starts at the current end and its next charge date is that end plus one period, both dates shown in the summary. A Pix month or year MUST follow the same calendar rule as a card (same day, or last day of a shorter month).
- **FR-020**: When a paid period ends with no renewal and no other purchase, the account MUST move to Free under the usual rules (nothing deleted, extras read-only, PR-3) with no charge. Grace time, retries and messages for a failed renewal belong to feature 004.
- **FR-021**: A failure of the payment company, of the confirmation email or of the plans page MUST NOT interrupt a practice session, change a tier, or block any free function (constitution I); a start that fails MUST leave no half-made purchase, and a failed email MUST be retried without affecting Pro.
- **FR-022**: The product MUST keep, per purchase, only what it needs: account, plan, period, amount, currency, payment method type, state, the dates, the payment company's reference and the age confirmation date. It MUST NOT keep card data, and the email of an account MUST NOT be shown to other people.
- **FR-023**: Every text, price format, date and message MUST exist in Portuguese and English, with correct plurals and interpolation; the plans page and its messages MUST follow the design system and the accessibility rules of constitution V and VIII.
- **FR-024**: The plans page MUST work from 320 to 1920 points wide and MUST keep the price summary visible with the button that confirms it.
- **FR-025**: The terms and the privacy policy MUST be reachable from the plans page and the summary. The prices, the renewal rule, the cancellation rule and the refund rule MUST be in the terms before sales open; this feature does not write them.
- **FR-026**: This feature MUST NOT charge anyone without an explicit purchase: no purchase is started by loading a page, by signing in, or by any action that does not show the summary and the confirmation first.
- **FR-027**: Every case "recorded for the team" MUST create a durable payment-issue entry (kind, account if known, payment company reference, amount, currency, time, never card data) that the team can list with its own tooling. Kinds: forged confirmation, unknown or deleted account, mismatch, duplicate paid purchase, refund or chargeback notice. A verified refund or chargeback notice MUST be recorded and MUST NOT change the tier or the paid period in this slice.
- **FR-028**: The summary MUST state, next to the continue button, that continuing accepts the terms and the privacy policy, with links to both; the age confirmation is the only required box (the Pix reminder box of FR-019 is optional and unticked). A visitor sent to sign in MUST come back with plan, "paying from Brazil" and method selected and the age box unticked. Payment emails, including the Pix reminder, MUST use the account's interface language when sent, falling back to English.

### Key Entities

- **Plan offer**: one of monthly or yearly, in a currency, with a price and a period, read from the single place that holds prices.
- **Purchase**: one attempt to buy a plan by a method (card or Pix): its account, plan, period, amount, currency, age-confirmation date, and its state (started, waiting for payment, paid, refused, expired, cancelled).
- **Subscription**: the card arrangement that renews by itself: plan, period, next charge date, state.
- **Pro period**: the stretch of time an account is on Pro because of a payment; it has a start and an end, is created by a confirmed payment, and is extended by renewals or by a later Pix payment.
- **Payment record**: a confirmed payment: amount, currency, method type, date, the payment company's reference; unique per reference so a repeat cannot create a second one.
- **Payment confirmation**: a message from the payment company saying a payment happened; trusted only when verified, and applied once.
- **Pix code**: the code and QR image for one Pix purchase, valid 30 minutes.
- **Sales state**: open or closed, one server-side setting created by this feature, closed by default, changed only by team tooling outside the product; feature 005 adds the deliberate opening action on it. The product reads it and never changes it.
- **Payment issue**: a durable entry for the team about a confirmation or payment that could not be applied normally (forged, unknown account, mismatch, duplicate, refund or chargeback); no card data.
- **Account tier**: Free or Pro, stored with the account since feature 057; this feature writes it only from a verified payment.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: For a successful card payment, 99% of accounts are on Pro within one minute of the payment, with the confirmation on screen and the email sent.
- **SC-002**: For a Pix payment made with the page closed, 99% of accounts become Pro within one minute of the confirmation, whatever the time since the code was made (up to its 30-minute validity).
- **SC-003**: Across 100 repeated and out-of-order confirmations of the same payments, 100% result in exactly one Pro grant, one payment record and one charge per payment.
- **SC-004**: 100% of forged or unverifiable confirmations are rejected with no change to any account.
- **SC-005**: In every purchase, 100% of buyers see the full price, currency, period and next-charge or end date before confirming, and the amount charged equals the amount shown.
- **SC-006**: Card data appears in 0 product records, messages, logs and screens.
- **SC-007**: With sales closed, 0 screens, links or texts mention plans or prices, and a direct request for the page shows a page that does not exist.
- **SC-008**: A buyer can go from the plans page to the payment company's page in under 1 minute, with at most 4 actions after choosing a plan (choose the country, confirm age, confirm the summary, continue).
- **SC-009**: 0 practice sessions are interrupted by a purchase, a refused payment, a payment company failure or a failed email.
- **SC-010**: 100% of accounts with an active subscription see their current plan, with no purchase button, on the plans page.

## Assumptions

- This feature creates the sales state, closed by default; feature 005 adds the opening action and opens sales (after 004 is delivered and all prices are set); this feature reads it and is verified with sales marked open by the team or the test tooling. Until then every account is on Pro and nothing is visible (PR-6).
- Features 068 and 069 define what Free lacks and 057 stores the tier; this feature only grants and ends Pro from payments.
- The prices US$5 and US$39 are a hypothesis; the reais price is unset and team-set (placeholder R$ 19,90 and R$ 149 for tests only). Sales do not open until the team confirms all four prices.
- The minimum age of 18 (Q-12) is a placeholder held in one place; the product asks for a confirmation and does not verify age.
- The payment company is chosen in the plan, must support cards, Pix, both currencies and subscriptions, and no vendor is named here.
- A Pix code is valid 30 minutes (assumed, within the range payment companies offer).
- Prices include any tax; tax handling beyond that, invoices and the refund rule (Q-11, Q-21) are decided outside this feature and written in the terms before sales open.
- The product uses the existing email service; the Pix reminder is opt-in on the Pix summary, is sent from this feature's own schedule and does not depend on the practice-reminder settings.
- Managing or cancelling a subscription, switching plan, changing card, failed-renewal grace, receipts and history (004); the trial and opening sales (005); coupons, gift subscriptions, team plans, founder prices and app-store sales are out of scope.
- A purchase by a person who is already on Pro without a payment (such as a trial in 005) starts the paid period at the payment with no gap in Pro.
