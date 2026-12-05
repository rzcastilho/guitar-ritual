# 004-progress / 001 — Weekly progress screen

**Source:** [§ FR-14 Tempo log and progress](../../guitar-ritual/03-functional-requirements.md#fr-14-tempo-log-and-progress), [§ J-6 Track progress](../../guitar-ritual/02-user-journeys.md#j-6-track-progress), [§ DM-10 Completed session](../../guitar-ritual/04-data-model.md#dm-10-completed-session), [§ DM-11 Tempo log entry](../../guitar-ritual/04-data-model.md#dm-11-tempo-log-entry), [§ 7 Progress](../../guitar-ritual/08-edge-cases-and-error-handling.md#7-progress)

**Prerequisites:** 001-mvp/006-daily-session, 001-mvp/008-metronome-and-clean-tempo, 002-ready-made-plans/001-multiple-plans.

## Prompt

> At the end of the week, the guitarist wants to see how much they studied and what improved, to stay motivated and adjust the plan. The main menu gains the Progress destination. The screen shows three numbers for the current week (Monday to Sunday, in the user's time zone): minutes in completed sessions, completed sessions, and tempos logged. Below, minutes per day of the week, with today highlighted and each day's exact value available on hover or focus (not only visually). For each exercise with entries, the screen shows the last clean tempo, the target, the first tempo, the number of entries, how far is left to the target, and a bar representing the path from the first entry to the target; a reached target is stated in text. The target used is the one in the exercise's most recent block in the active plan; with no block, the exercise's default target. The end-of-session summary gains a link to this screen.
>
> Scenarios: when the exercise went from 80 to 104 bpm with a target of 120, the row shows "104 · target 120 · 16 to go" and the bar covers 24 of the 40-bpm path. When the last entry exceeds the target, the bar is full with "target reached". When the last entry is lower than the first, the bar is empty and the numbers show the drop without judgment. With a single entry, it shows the value, the target and "1 entry". When the exercise was deleted, it appears under the name it had, marked as deleted. With no session or entry at all, the screen explains how data appears and leads to practice.

## Scope boundary

Does not include previous weeks (004-progress/002) nor study streaks (Q-16).

## Open questions

- Show study streaks (Q-16)?
- How do other days' blocks practiced today count (Q-17)?
