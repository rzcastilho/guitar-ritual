# 001-mvp / 008 — Metronome and clean tempo

**Source:** [§ FR-10 Metronome](../../guitar-ritual/03-functional-requirements.md#fr-10-metronome), [§ FR-14 Tempo log and progress](../../guitar-ritual/03-functional-requirements.md#fr-14-tempo-log-and-progress), [§ FR-9 Practice session — Exercise material](../../guitar-ritual/03-functional-requirements.md#exercise-material), [§ DM-11 Tempo log entry](../../guitar-ritual/04-data-model.md#dm-11-tempo-log-entry), [§ NFR-9 Timing and audio accuracy](../../guitar-ritual/06-non-functional-requirements.md#nfr-9-timing-and-audio-accuracy), [§ 4 Practice session](../../guitar-ritual/08-edge-cases-and-error-handling.md#4-practice-session)

**Prerequisites:** 001-mvp/006-daily-session, 001-mvp/007-clip-player.

## Prompt

> The guitarist raises tempo methodically: they practice with a metronome and, once they play cleanly, log that tempo so next time starts from there. In blocks with the metronome turned on in the plan, the session shows the current tempo, adjustable in steps of 1 and 5 between 40 and 240, a tap button to set the tempo by tapping in rhythm, and the time signature (2/4, 3/4, 4/4 or 6/8). When on, it clicks once per beat, with a distinct sound on the first beat, and lights a visual indicator together with each click. It is independent of the timer. The interval between clicks varies by no more than 5 ms, even with the tab in the background or video playing, and does not accumulate drift: after 10 minutes, total drift is under one click. The user can choose to mute the metronome automatically while a video plays.
>
> In each block, the user logs the current tempo as a "clean tempo"; the entry stores exercise, tempo, date and time, and belongs to the exercise, not the block — different blocks of the same exercise share the history. The block lists previous entries, oldest to newest, with dates, and the user deletes an entry made by mistake. The session summary now includes the tempos logged that day. A deleted exercise's history is kept under the name it had.
>
> Scenarios: when the block opens and the exercise's last entry is 92 bpm, the metronome starts at 92 and the screen says it came from the last clean tempo and shows the target; with no entry, it starts at the block's starting tempo. When the user switches blocks with the metronome on, it keeps playing at the new block's tempo. When the browser blocks sound, the first tap on "turn on" unlocks audio. When the session is open in two tabs, entries are neither duplicated nor lost.

## Scope boundary

Does not include the Progress screen with per-exercise evolution (wave 004-progress).

## Open questions

- The precision limits (5 ms, one click in 10 min) must be confirmed as acceptance criteria (Q-15).
