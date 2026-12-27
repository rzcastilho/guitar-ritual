# 013-pro-subscription / 003 — Subscribe to Pro

**Source:** [§ Pricing references and break-even](../../feature-map-and-pro-split.md#pricing-references-and-break-even), [§ Order of work before charging](../../feature-map-and-pro-split.md#order-of-work-before-charging)

**Prerequisites:** 013-pro-subscription/001 and 002, 012-sign-in-options.

## Prompt

> A guitarist who wants more depth can now buy Pro. A plans page compares Free and Pro in plain words, says what stays free, and offers a monthly and a yearly subscription: US$5 a month or US$39 a year, with a lower price in Brazilian reais for people in Brazil. The buyer sees the full price, the currency, the period and when the next charge happens before confirming. They pay by card, or in Brazil also by Pix. Payment details are typed on the payment company's own secure page and never reach or stay in Fretmonk. A card subscription renews by itself until cancelled. A Pix payment buys one month or one year without automatic renewal, and the user is reminded by email 7 days before it ends. The buyer confirms being 18 or older. Pro starts as soon as the payment is confirmed.
>
> Scenarios: when a card payment succeeds, the account is on Pro within a minute, with a confirmation on screen and by email. When a card is refused, the user is told, nothing changes and they can try again. When a user generates a Pix code and pays ten minutes later with the page closed, the account still becomes Pro. When a Pix code expires unpaid, no charge exists and a new one can be made. When the same payment confirmation arrives twice, Pro is granted once and only one charge exists. When a subscriber opens the plans page, they see their current plan instead of a second purchase. When a confirmation is forged, it is rejected. Until the team opens sales, the page and its links are not visible to users.

## Scope boundary

Does not include managing or cancelling a subscription (004), the trial (005), coupons, gift subscriptions, team plans or sales through app stores.

## Open questions

- Prices are a hypothesis (US$5 and US$39), and the Brazilian price is not set. Confirm both before sales open.
- Q-12: the minimum age for paying accounts. 18 is a placeholder.
- Whether early users get a lifetime or founder price. Not included; if wanted, decide before 005.
- The payment company is not chosen. It must support cards, Pix, both currencies and subscriptions.
