# 003-exercise-material / 005 — Backing audio by link

**Source:** [§ FR-5 Exercise editor: audio](../../guitar-ritual/03-functional-requirements.md#fr-5-exercise-editor-audio), [§ FR-9 Practice session — Exercise material](../../guitar-ritual/03-functional-requirements.md#exercise-material), [§ INT-3 External audio](../../guitar-ritual/05-integrations.md#int-3-external-audio), [§ DM-4 Audio](../../guitar-ritual/04-data-model.md#dm-4-audio), [§ 2 Exercises](../../guitar-ritual/08-edge-cases-and-error-handling.md#2-exercises), [§ 6 Trust boundaries](../../guitar-ritual/07-architecture-overview.md#6-trust-boundaries)

**Prerequisites:** 001-mvp/003-exercise-library, 001-mvp/008-metronome-and-clean-tempo.

## Prompt

> The guitarist plays over a backing track or compares against a reference recording without leaving the session. In the editor, they add audio by giving the link to an external file and, optionally, start, end (minutes:seconds) and name. The product never receives or stores audio files: it keeps only the address, interval, name and type. With no start or end, the whole audio applies; with only a start, it applies from there on. Each audio item has a type, "Backing track" or "Reference", switchable in the list, and appears with name, source (the link's domain) and interval; audio with no name takes the domain as its name. The exercise summary counts the audio items. Addresses are accepted only over a secure protocol and are always displayed as text, never executed.
>
> In the session, audio items appear with name, type and interval. When the link points directly at a file the browser can play, it plays in an embedded player that honors start and end; otherwise it opens in another tab. The option to mute the metronome during media now applies to audio as well. Plan copies carry the audio links.
>
> Scenarios: when the user enters "www.site.com/track.mp3" without a protocol, or with an insecure one, the editor refuses with "enter a complete, secure link". When they enter start 1:30 and end 0:45, it refuses because the end does not come after the start. When the link is a web page rather than a file, or the origin server does not allow playback on another site, the session shows "couldn't play here" and a button to open it in another tab. When the link stops existing, the same notice appears.

## Scope boundary

Does not include uploading audio files — out of the product's scope.

## Open questions

- Should the product check audio and video links when entered and periodically (Q-10)?
