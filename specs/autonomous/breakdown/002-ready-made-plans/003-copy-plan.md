# 002-ready-made-plans / 003 — Copy plan to my account

**Source:** [§ FR-15 Public gallery — Find and copy](../../guitar-ritual/03-functional-requirements.md#find-and-copy), [§ J-2 Start from a ready-made plan](../../guitar-ritual/02-user-journeys.md#j-2-start-from-a-ready-made-plan), [§ J-8 Find and copy someone else's plan](../../guitar-ritual/02-user-journeys.md#j-8-find-and-copy-someone-elses-plan), [§ 4 Integrity rules](../../guitar-ritual/04-data-model.md#4-integrity-rules), [§ 5 Communication patterns](../../guitar-ritual/07-architecture-overview.md#5-communication-patterns), [§ 8 Gallery](../../guitar-ritual/08-edge-cases-and-error-handling.md#8-gallery), [§ NFR-3 Security](../../guitar-ritual/06-non-functional-requirements.md#nfr-3-security)

**Prerequisites:** 002-ready-made-plans/002-ready-made-plans-gallery.

## Prompt

> The beginner picks a ready-made plan and practices the same day. On the plan page, "Copy to my account" creates in her account a new plan and a copy of every exercise it uses, with all the material each exercise has, plus the blocks with their durations, tempos and tools. Copying is a single all-or-nothing operation: a half-copied plan would be unusable. The copy is independent — changes to or withdrawal of the original do not affect it, and changes to the copy do not affect the original — and it records which publication and author it came from, showing that origin to the copy's owner. After copying, the system asks whether the copied plan becomes the active plan; if she declines, it is saved in her list of plans, inactive. If she accepts, she goes on to "Practice today". The product rate-limits copies per user to prevent abuse.
>
> Scenarios: when she already has an exercise named "Chromatic 1-2-3-4" and copies a plan that uses an exercise with the same name, both are kept and the copied one gets a mark in its name identifying its origin. When the copy fails midway, nothing is created in the account and she can try again. When she tries to copy the same plan a second time, the system warns that a copy already exists and asks whether she wants another. When the plan was withdrawn from the gallery while she was viewing it, copying tells her it is no longer available.

## Scope boundary

Does not include notifications of changes to the original or syncing with it (Q-7, outside this specification).

## Open questions

- Should people who copied a plan be notified of updates to the original (Q-7)?
