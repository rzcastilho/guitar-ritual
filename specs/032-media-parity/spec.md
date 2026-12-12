# Feature Specification: Media Parity

**Feature Branch**: `feature/032-media-parity`
**Created**: 2026-12-11
**Status**: Implemented
**Input**: GitHub issue #70, "Media parity: videos and audios defined and controlled the same
way". Built manually (constitution Principle VII): the issue lists every change, and the work
stays auditable through these three artifacts.

## Context

Video clips and audio items grew apart. A clip needed an end, defaulted its start to 0, needed a
name, and had a stored loop flag, a practice Loop button, speed buttons and an editor preview.
An audio item had an optional start, end and name, a backing/reference type, and none of the
rest. Both media now follow one set of rules; only the audio type stays audio-only.

## Clarifications

### Session 2026-12-11

- Q: What does an unnamed clip show? → A: Its video title when the lookup found one, else
  "Clip n" with `n` its place in the list (index + 1). Practice has no title, so it shows
  "Clip n".
- Q: Where do the speeds come from? → A: The clip player's `SPEEDS` (0.5×, 0.75×, 1×), with the
  same markup and classes; a new block goes back to 1×.
- Q: Waveform without CORS? → A: Playback stays on a plain `<audio>` element with no
  `crossorigin`; the waveform is a separate `fetch` after play, and any failure shows the
  progress bar instead.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - A clip needs only its link (Priority: P1)

A user adds a YouTube link without start, end or name. The row shows the video title (or
"Clip n") and "whole video"; it saves, reopens and plays to the end of the video.

**Acceptance**: no `end` error on an empty end; start/end/name stored as null; the row hides
the length when there is no end; the practice player plays to the video end.

### User Story 2 - Audio loops like a clip (Priority: P1)

An audio row has a loop chip, stored on Save; the practice player starts looping when the
flag is stored, and its Loop button flips it for the play.

**Acceptance**: `audio_items.loop` persisted and copied with plans; at the interval (or file)
end a looping item restarts at its start.

### User Story 3 - Audio speed and preview (Priority: P2)

The practice audio player has the clip speed buttons; the editor has an audio preview player
opened from a row's play button, without a Loop button of its own.

**Acceptance**: speed sets `playbackRate`; opening the editor requests nothing; the preview
plays the draft values and closes when the row changes or goes away.

### User Story 4 - Waveform when allowed (Priority: P3)

After play, a host that allows reading the file shows a waveform: the whole file muted, the
interval highlighted, the played part in the accent colour, and a playhead. Any other host
shows the progress bar.

## Requirements

- **FR-001**: `video_clips.start_seconds`, `end_seconds` and `name` are nullable with the
  audio checks; `audio_items.loop` is a non-null boolean, default false.
- **FR-002**: `ClipInput` and `AudioInput` share `MediaInput` time, name and order rules; error
  keys keep their own prefix. `clip.error.end_required` is removed.
- **FR-003**: Interval wording is shared by both media (`from`, `until`, range, whole).
- **FR-004**: Nothing is requested before play (025 P1); the waveform fetch never sets the
  `failed` state.
