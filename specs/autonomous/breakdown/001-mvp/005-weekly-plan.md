# 001-mvp / 005 — Weekly plan in blocks

**Source:** [§ FR-8 Study plan — Week and blocks](../../guitar-ritual/03-functional-requirements.md#week-and-blocks), [§ FR-2 Exercise library](../../guitar-ritual/03-functional-requirements.md#fr-2-exercise-library), [§ J-4 Build the weekly plan](../../guitar-ritual/02-user-journeys.md#j-4-build-the-weekly-plan), [§ DM-7 Plan](../../guitar-ritual/04-data-model.md#dm-7-plan), [§ DM-8 Block](../../guitar-ritual/04-data-model.md#dm-8-block), [§ 4 Integrity rules](../../guitar-ritual/04-data-model.md#4-integrity-rules), [§ 3 Plan](../../guitar-ritual/08-edge-cases-and-error-handling.md#3-plan), [§ 5 Connection](../../guitar-ritual/08-edge-cases-and-error-handling.md#5-connection)

**Prerequisites:** 001-mvp/003-exercise-library.

## Prompt

> The guitarist turns the library into a routine: a one-week plan, Monday to Sunday, that repeats. On the Plan screen, the week appears with today marked (in the user's time zone). They select a day and pick an exercise from the library alongside (with search by name, category filter and a shortcut to create an exercise); the system creates a block at the end of that day and selects it. The selected block shows category, day and name, and lets them adjust duration (5 to 120 min), starting and target tempo (40 to 240); those values start equal to the exercise defaults and changing them affects only that block — the screen explains the rule. Each block has personal notes and turns on the tools to show during practice (in this wave, the metronome). Blocks move up and down within the day, move to the previous or next day (landing at the end), are duplicated (the copy goes right below and becomes selected) or removed. The same exercise can appear in several blocks. A day with no blocks shows as a rest day. The screen shows total minutes for the week, days with study, and each day's total, updated on every change. Everything is saved with no save button and appears on screen immediately. "Practice today" goes to today's session.
>
> With no plan, the screen offers to create an empty plan. In this wave the user has a single plan, which is the active one.
>
> Scenarios: when the block is the first one on Monday, "move to previous day" and "move up" are unavailable. When a day exceeds 4 hours, its total is highlighted without blocking. When the user deletes an exercise used in 3 blocks, the confirmation says "used in 3 blocks" and, once confirmed, removes those blocks. When a save fails (or the connection drops), the change stays on screen marked as unsaved, is resent, and the user is warned if they try to leave or close the browser.

## Scope boundary

Does not include multiple plans, switching the active plan or starting from a ready-made plan — those are in 002-ready-made-plans.
