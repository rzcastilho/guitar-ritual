# 002-ready-made-plans / 001 — Multiple plans and the active plan

**Source:** [§ FR-8 Study plan — Plans](../../guitar-ritual/03-functional-requirements.md#plans), [§ DM-1 User](../../guitar-ritual/04-data-model.md#dm-1-user), [§ DM-7 Plan](../../guitar-ritual/04-data-model.md#dm-7-plan), [§ 4 Integrity rules](../../guitar-ritual/04-data-model.md#4-integrity-rules), [§ 3 Plan](../../guitar-ritual/08-edge-cases-and-error-handling.md#3-plan)

**Prerequisites:** 001-mvp/005-weekly-plan, 001-mvp/006-daily-session.

## Prompt

> The guitarist can now have more than one routine: for example, a technique plan for the semester and a repertoire plan for a gig, or a plan copied from someone else and saved for later. They see the list of their plans, with an indication of which one is active, and switch the active plan at any time; exactly one plan is active, and that is the one "Practice" uses. They create a new empty plan, rename, duplicate (with all blocks, tools and notes) and delete plans, with confirmation. The Plan screen keeps showing and editing the week of the selected plan. A user's active plan is always their own: it never points to someone else's plan. The product supports at least 50 plans per user.
>
> Scenarios: when the user marks "Repertoire" as active, "Practice" starts building the day's session from that plan's blocks. When they duplicate "Technique" and rename the copy, the two plans are independent: changing the copy does not change the original. When they delete the active plan, they are left with no active plan and the system offers to pick another; "Practice" with no active plan leads to that choice. When they delete a plan, completed sessions already recorded remain in the history, even when they point to the deleted plan.

## Scope boundary

Does not include starting from a ready-made plan or copying from the gallery (002-ready-made-plans/002 and 003), nor the published-plan indicator (006-community-gallery).
