# 013-pro-subscription / 001 — Free limits that never delete anything

**Source:** [§ Proposed split for built features](../../feature-map-and-pro-split.md#proposed-split-for-built-features), [§ Order of work before charging](../../feature-map-and-pro-split.md#order-of-work-before-charging)

**Prerequisites:** 009-pro-groundwork/002-account-tiers.

## Prompt

> A Free account has generous but real limits, and reaching one is never a dead end. On Free, a user can have 30 exercises of their own, 3 plans with 1 active, 3 video clips and 1 tablature per exercise, 1 kept take per exercise on the device, and can look back over the last 4 weeks in Progress, counting the current one. Reaching a limit shows what it is, what the user can do now and that Pro raises it. All-time tempo progress per exercise stays visible. Exercises that arrive with a copied gallery plan do not count towards the 30, and may exceed the clip and tablature limits, so a copied plan is always complete.
>
> When an account moves from Pro to Free, nothing is deleted. The 3 plans and 30 own exercises changed most recently stay editable; the rest are marked read-only and can still be opened, practiced and deleted. The first active plan stays active and the others become inactive. Extra clips, tablatures, takes and older weeks are kept, and return in full with Pro.
>
> Scenarios: when a Free user with 30 own exercises tries to create another, they see the limit and keep what they typed. When a user with 12 plans moves to Free, 3 are editable, 9 are read-only, and any one can be activated and practiced. When that user deletes enough plans to be back under the limit, the rest become editable. When an exercise has 6 clips, all 6 still play and can be removed, but none can be added. When a user returns to Pro, everything is as before. When the tier changes during a session, the session finishes unaffected.

## Scope boundary

Does not include tools that Free lacks altogether (002), or any purchase; no account is on Free until 005 opens Pro to the public.

## Open questions

- Not counting copied exercises, and keeping the most recently changed items editable, are proposals; the source only says that copies must work and extras become read-only.
