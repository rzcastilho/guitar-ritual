# 013-pro-subscription / 004 — Manage, cancel and renew

**Source:** [§ Proposed split for built features](../../feature-map-and-pro-split.md#proposed-split-for-built-features), [§ Order of work before charging](../../feature-map-and-pro-split.md#order-of-work-before-charging)

**Prerequisites:** 013-pro-subscription/003-subscribe-to-pro.

## Prompt

> Paying for Fretmonk should be as easy to stop as to start. A "Subscription" screen in the account menu shows the current plan, price, payment method in short form, the next charge or end date, and past payments with their receipts. From there the user can switch between monthly and yearly, change the card, and cancel in two presses without contacting anyone. Cancelling stops the next charge and keeps Pro until the paid period ends; until then the user can undo it. When a renewal fails, Pro continues for 7 days while the charge is retried, and the user is told by email and on screen how to fix it. When Pro ends for any reason, the account moves to Free under its usual rules: nothing is deleted and extras become read-only.
>
> Scenarios: when a yearly subscriber cancels in March with a period ending in November, Pro stays until November and the screen shows that date. When a renewal fails and the user updates the card on day 3, Pro continues without a gap and they are charged once. When it is not fixed within 7 days, the account becomes Free and the screen says why. When a monthly subscriber switches to yearly, they see the amount due before confirming. When a subscriber deletes the account, the confirmation says the subscription ends, and no charge is made afterwards. When a user exports their data, it includes the subscription and payment dates and amounts, but no card data. When the payment company is unavailable, the user keeps their current tier and practice is unaffected.

## Scope boundary

Does not include refunds inside the product, invoices for companies, or pausing a subscription.

## Open questions

- Refund policy, including any legal right of withdrawal for online purchases in Brazil and elsewhere (Q-11), needs a legal answer and must appear in the terms.
