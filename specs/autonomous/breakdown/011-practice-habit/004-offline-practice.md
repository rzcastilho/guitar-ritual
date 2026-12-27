# 011-practice-habit / 004 — Start practice without a connection

**Source:** [§ What the code says about monetization](../../feature-map-and-pro-split.md#what-the-code-says-about-monetization), [§ Pro candidates not built yet](../../feature-map-and-pro-split.md#pro-candidates-not-built-yet)

**Prerequisites:** 011-practice-habit/003-installable-app, 001-mvp/006-daily-session (queue of practice facts).

## Prompt

> Practice rooms often have poor signal. Today a session that is already open survives losing the connection, but opening Fretmonk without one shows only an offline notice. Now the device keeps the current week's sessions ready: with no connection, a user who has opened Fretmonk on that device before can open today's practice, with the timer, metronome, speed trainer, tuner, Note Reader, recorder, instructions, tablature, fretboard and chord diagrams. Completed blocks, logged tempos and the finished session are kept on the device, shown as pending, and sent once when the connection returns. The screen says how recent the kept plan is. Videos and linked audio need a connection and say so. Other screens show the existing offline notice with a way back to practice. It is free for everyone.
>
> Scenarios: when a user opens Fretmonk in a basement with no signal, today's blocks appear and the timer starts. When they finish the session and later reconnect, the session and tempos appear in Progress on the day they were practiced, exactly once. When the plan was changed on another device meanwhile, the offline session uses the kept version, its facts are still accepted, and the newer plan appears after reconnecting. When the user signs out, everything kept on the device for that account is removed, except the recorder's takes, which follow their existing rule; if facts are still waiting to be sent, the user is warned first. When another person signs in on the same device, they never see the previous person's plan.

## Scope boundary

Does not include editing plans or exercises offline, browsing the gallery offline, or downloading videos or audio.
