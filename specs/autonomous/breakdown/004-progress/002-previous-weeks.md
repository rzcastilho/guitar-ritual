# 004-progress / 002 — Previous weeks

**Source:** [§ FR-14 Tempo log and progress](../../guitar-ritual/03-functional-requirements.md#fr-14-tempo-log-and-progress), [§ 2 Assumptions](../../guitar-ritual/09-assumptions-and-open-questions.md#2-assumptions), [§ NFR-2 Scale and availability](../../guitar-ritual/06-non-functional-requirements.md#nfr-2-scale-and-availability)

**Prerequisites:** 004-progress/001-progress-screen.

## Prompt

> A guitarist who has studied for months wants to compare the current week with earlier ones and see whether consistency holds. On the Progress screen, they navigate to the previous and next week (up to the current one) and see that week's numbers: minutes in completed sessions, completed sessions, tempos logged and minutes per day, Monday to Sunday. The screen states clearly which week it shows (for example "Nov 24 – 30"), with dates formatted for the user's language. Per-exercise progress still shows the full history (first and last entry of all time). The product keeps at least five years of tempo history per user and the screen stays usable within 2 seconds.
>
> Scenarios: when the user goes back one week, they see each day's minutes for that week and no day is highlighted as today. On the current week, the forward button is unavailable. When a past week has no sessions, the numbers show zero with a neutral message, without pointing to practice. When they go back to a week before sign-up, navigation stops there.

## Scope boundary

Does not include long-term charts or cross-exercise comparisons — not in the specification.
