# 002-ready-made-plans / 002 — Ready-made plans gallery

**Source:** [§ FR-15 Public gallery — Find and copy](../../guitar-ritual/03-functional-requirements.md#find-and-copy), [§ FR-16 Team content](../../guitar-ritual/03-functional-requirements.md#fr-16-team-content), [§ J-2 Start from a ready-made plan](../../guitar-ritual/02-user-journeys.md#j-2-start-from-a-ready-made-plan), [§ P-1 The beginner](../../guitar-ritual/01-personas-and-jobs.md#p-1-the-beginner), [§ DM-12 Publication](../../guitar-ritual/04-data-model.md#dm-12-publication), [§ INT-7 Team operations](../../guitar-ritual/05-integrations.md#int-7-team-operations), [§ 8 Gallery](../../guitar-ritual/08-edge-cases-and-error-handling.md#8-gallery)

**Prerequisites:** 001-mvp/009-template-exercises, 002-ready-made-plans/001-multiple-plans.

## Prompt

> The beginner does not know how to build a routine and gives up when a tool demands setup. Here she finds ready-made plans written by the team. The main menu gains the Gallery destination; in this wave the gallery shows only the team's plans, in an area of their own labeled "from the team". Each plan appears with title, author (the team), level (beginner, intermediate, advanced), topics, study days per week and minutes per week. She searches the title and description as she types, filters by level and topic, and the list is ordered newest first. Opening a plan shows the full week, block by block, and each exercise read-only, with instructions and video clips — no editing. The gallery is visible only to signed-in users. Search and filtering respond within 2 seconds across thousands of publications.
>
> The team loads and updates ready-made plans outside the product screens, through the same restricted and audited operation used for template exercises. Updates do not change copies already made.
>
> Scenarios: when the beginner filters by "beginner", she sees only plans at that level, showing "4 days a week · 80 min a week". When a search for "pentatonic" finds nothing, the gallery suggests clearing filters. When the Plan screen is empty on first visit, it shows two paths — pick a ready-made plan from the gallery or create an empty plan — and the first one leads straight to this area.

## Scope boundary

Does not include copying the plan into the account (002-ready-made-plans/003) nor plans published by users (wave 006-community-gallery).

## Open questions

- Gallery topic list (Q-5) and whether the gallery should sort by popularity (Q-6).
- How many ready-made plans at launch and who writes them (Q-18).
