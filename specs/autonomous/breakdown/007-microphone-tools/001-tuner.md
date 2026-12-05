# 007-microphone-tools / 001 — Tuner

**Source:** [§ FR-11 Tuner](../../guitar-ritual/03-functional-requirements.md#fr-11-tuner), [§ J-10 Use the tuner and recorder for the first time](../../guitar-ritual/02-user-journeys.md#j-10-use-the-tuner-and-recorder-for-the-first-time), [§ INT-4 Device microphone](../../guitar-ritual/05-integrations.md#int-4-device-microphone), [§ NFR-9 Timing and audio accuracy](../../guitar-ritual/06-non-functional-requirements.md#nfr-9-timing-and-audio-accuracy), [§ 6 Microphone, tuner, and recorder](../../guitar-ritual/08-edge-cases-and-error-handling.md#6-microphone-tuner-and-recorder)

**Prerequisites:** 001-mvp/006-daily-session, 003-exercise-material/001-tablature (exercise tuning).

## Prompt

> The guitarist picks up the guitar and tunes without leaving the session screen. In the plan, a block can now turn on the "Tuner" tool. The first time, before asking for the microphone, the system explains what it is for and that audio is analyzed on the device itself, never stored or sent. With the microphone allowed, the tuner shows the detected note, the frequency and the deviation from the nearest note, with a needle that sits centered when in tune, and also states "in tune" in text. The user can pick the string they are tuning; the tuner then compares against that string's note, following the tuning of the block's exercise (standard, Drop D or half-step down). It detects all six strings in all three tunings, with 1-cent display resolution and error under 3 cents, and reacts to a plucked string in under 200 ms.
>
> Scenarios: when the exercise is in Drop D and the user picks the sixth string, the reference is D, not E. When permission is denied or there is no microphone, the tuner shows why and how to allow it, and timer, metronome and material keep working. When there is noise or unpitched sound, it shows no note and suggests playing one string at a time. When the metronome or a video is playing, it warns that ambient sound may interfere. When the microphone is disconnected, it returns to the idle state.

## Scope boundary

Does not include custom tunings or seven- and eight-string instruments — out of scope.
