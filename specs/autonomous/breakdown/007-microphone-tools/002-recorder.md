# 007-microphone-tools / 002 — Clip recorder

**Source:** [§ FR-13 Recorder](../../guitar-ritual/03-functional-requirements.md#fr-13-recorder), [§ J-10 Use the tuner and recorder for the first time](../../guitar-ritual/02-user-journeys.md#j-10-use-the-tuner-and-recorder-for-the-first-time), [§ INT-4 Device microphone](../../guitar-ritual/05-integrations.md#int-4-device-microphone), [§ INT-5 On-device storage](../../guitar-ritual/05-integrations.md#int-5-on-device-storage), [§ DM-14 Recording](../../guitar-ritual/04-data-model.md#dm-14-recording), [§ 6 Microphone, tuner, and recorder](../../guitar-ritual/08-edge-cases-and-error-handling.md#6-microphone-tuner-and-recorder)

**Prerequisites:** 007-microphone-tools/001-tuner (microphone permission flow).

## Prompt

> While playing, the guitarist does not notice every mistake; recording and listening back fixes that. In the plan, a block can now turn on the "Recorder" tool. With the microphone allowed (same upfront explanation as the tuner), the user starts and stops a recording; while recording, the screen shows that it is recording and the elapsed time. Once stopped, they listen on the same screen and decide to keep or discard it. Kept recordings are tied to the exercise, with date and time, and can be played and deleted in future sessions on this same device. Recordings stay on the device only: the system does not receive, publish or export them, nor include them in plan copies. The screen states that they exist only on this device and may be lost if browser data is cleared. Each recording has a maximum length.
>
> Scenarios: when the recording reaches the maximum length, it stops with a notice and remains available to play. When the microphone is disconnected midway, the recording ends and what was captured so far is offered to the user. When device storage runs out, the recorder says so and asks the user to delete recordings. When the user opens the same exercise on another device, the recordings do not appear and the screen explains why. When permission is denied, the recorder shows why and how to fix it, and the session goes on normally.

## Scope boundary

Does not include syncing recordings across devices (Q-8).

## Open questions

- Maximum length of each recording and whether they should follow the user across devices in the future (Q-8, A-12).
