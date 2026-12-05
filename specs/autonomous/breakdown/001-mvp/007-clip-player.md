# 001-mvp / 007 — Video clip player

**Source:** [§ FR-9 Practice session — Exercise material](../../guitar-ritual/03-functional-requirements.md#exercise-material), [§ FR-4 Exercise editor: video clips](../../guitar-ritual/03-functional-requirements.md#fr-4-exercise-editor-video-clips), [§ INT-2 Video platform](../../guitar-ritual/05-integrations.md#int-2-video-platform), [§ NFR-9 Timing and audio accuracy](../../guitar-ritual/06-non-functional-requirements.md#nfr-9-timing-and-audio-accuracy), [§ 4 Practice session](../../guitar-ritual/08-edge-cases-and-error-handling.md#4-practice-session)

**Prerequisites:** 001-mvp/004-video-clips, 001-mvp/006-daily-session.

## Prompt

> During practice, the guitarist watches exactly the clip that matters without leaving the screen. When the block's exercise has video clips, the session shows the material section with an embedded YouTube player. The user picks the clip; playback starts at the clip start and ends at the clip end. The player shows the position within the clip and offers play/pause, back to clip start, loop clip, and speed of 0.5×, 0.75× or 1×. "Loop clip" starts as defined in the exercise and can be changed during practice without changing the exercise. A button opens the video on YouTube at the clip start. The same player is available in the exercise editor to preview each clip. Playback starts less than 1 second from the defined start and stops or loops less than 1 second from the end. The player loads after the rest of the session, without blocking the timer.
>
> Scenarios: when the clip runs from 2:15 to 2:45 with loop on, reaching 2:45 jumps the video back to 2:15. When the defined end is past the real video length, playback ends at the end of the video and the clip is treated as finished. When the video does not load (removed, private, region-blocked), the player area shows the failure and offers to open it on the platform, and the rest of the session works. When the exercise was edited in another tab, the updated material appears on reopening the block. When the block has no material at all, the section does not appear.

## Scope boundary

Does not include backing audio or tablature in the session (wave 003-exercise-material).
