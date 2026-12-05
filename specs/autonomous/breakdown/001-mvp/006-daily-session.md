# 001-mvp / 006 — Day's practice session

**Source:** [§ FR-9 Practice session — Structure](../../guitar-ritual/03-functional-requirements.md#structure), [§ Timer](../../guitar-ritual/03-functional-requirements.md#timer), [§ Wrap-up](../../guitar-ritual/03-functional-requirements.md#wrap-up), [§ J-5 Practice the day's session](../../guitar-ritual/02-user-journeys.md#j-5-practice-the-days-session), [§ DM-9 Day's session state](../../guitar-ritual/04-data-model.md#dm-9-days-session-state), [§ DM-10 Completed session](../../guitar-ritual/04-data-model.md#dm-10-completed-session), [§ 4 Practice session](../../guitar-ritual/08-edge-cases-and-error-handling.md#4-practice-session), [§ 5 Connection](../../guitar-ritual/08-edge-cases-and-error-handling.md#5-connection), [§ NFR-9 Timing and audio accuracy](../../guitar-ritual/06-non-functional-requirements.md#nfr-9-timing-and-audio-accuracy)

**Prerequisites:** 001-mvp/005-weekly-plan.

## Prompt

> When sitting down to study, the guitarist decides nothing: "Practice" builds the session from today's blocks in the active plan, in plan order. The header shows the day, the number of blocks, total minutes and a progress bar (completed minutes over total). The list shows each block with name, category, duration and state — pending, in progress or completed, always as text as well as color — and the user can select any of them. The block in focus shows category, duration, name, the exercise instructions and the block notes.
>
> Each block has a countdown timer starting at the block duration; the user starts and pauses it, and switching blocks pauses it and keeps the remaining time. "Restart timer" resets to the duration and clears completion. At zero, the system plays a sound and shows a message (announced to screen readers) offering to complete or restart. "Complete block" moves to the next pending block; the user can complete early or skip. When the last pending block is completed, the summary appears (blocks and minutes, with links to the Plan) and the session is recorded with date, minutes and number of blocks. The timer does not drift with the tab in the background or the screen locked. The session is usable within 2 seconds.
>
> Scenarios: when today is a rest day, the session says so and offers to practice another day's blocks. When the user leaves mid-session and returns the same day, they continue where they stopped; the next day the session starts over, and a session that crosses midnight is recorded on the day it started. When the connection drops, timer and instructions keep working and completions queue as pending until it returns. When the plan changes during the session, reopening it adds new blocks as pending and drops removed ones. When all blocks are already completed on opening, the session opens on the summary and allows restarting blocks; when a block has no tool turned on, the tools panel says so and points to where to turn one on in the plan.

## Scope boundary

Does not include the video player, metronome or tempo logging (001-mvp/007 and 008), nor other tools (waves 003 and 007).

## Open questions

- Does practicing another day's blocks count as a session on the day practiced? Can there be more than one completed session per day (Q-17)?
