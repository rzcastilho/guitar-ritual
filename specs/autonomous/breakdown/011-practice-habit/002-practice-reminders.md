# 011-practice-habit / 002 — Practice reminders

**Source:** [§ What the code says about monetization](../../feature-map-and-pro-split.md#what-the-code-says-about-monetization), [§ Pro candidates not built yet](../../feature-map-and-pro-split.md#pro-candidates-not-built-yet), [§ Order of work before charging](../../feature-map-and-pro-split.md#order-of-work-before-charging)

**Prerequisites:** 001-mvp/005-weekly-plan, 011-practice-habit/001-week-streak.

## Prompt

> A guitarist can ask Fretmonk to remind them to practice on the days their plan has something to do. In the account menu, a "Reminders" setting, off by default, lets them turn reminders on and pick a time of day. On each day with at least one block in an active plan, a short email goes to the account's address at that time, in the user's language, naming the plan, the number of blocks and the total minutes, with one button that opens today's practice. No reminder is sent on rest days, when no plan is active, or when that day's session is already complete. Every email has a link that turns reminders off in one step, without signing in. Reminders are free for everyone.
>
> Scenarios: when a user sets 19:00 and Tuesday has 3 blocks of 45 minutes in total, an email arrives around 19:00 on Tuesday, within 10 minutes. When the user finishes Tuesday's session at 18:00, no reminder is sent that day. When the user travels and opens Fretmonk in another time zone, the settings screen shows the zone in use and offers to change it. When the user follows the link to turn reminders off, they stop at once and a page confirms it, even if the link is opened twice. When an address repeatedly rejects messages, reminders stop and the setting explains why. When a user deletes the account, no further email is sent. When sending fails for a moment, it is retried, and a reminder more than two hours late is dropped rather than sent.

## Scope boundary

Does not include marketing messages, notifications pushed to the device, or summaries by email.

## Open questions

- The source does not name a channel. Email is proposed because it reaches every device; push could follow once the app can be installed (003).
- Fretmonk sends no email today: it needs a sending service and a verified domain (see Manual items in the README).
