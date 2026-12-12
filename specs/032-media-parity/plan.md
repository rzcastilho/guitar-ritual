# Implementation Plan: Media Parity

**Branch**: `feature/032-media-parity` | **Date**: 2026-12-11 | **Spec**: [spec.md](spec.md)

## Summary

One migration makes clip start, end and name optional and adds the audio loop flag. A shared
`MediaInput` holds the form rules. The editor gains the audio loop chip and preview player,
and an unnamed clip shows its title or "Clip n". The clip player model accepts a null start or
end. The audio controller gains loop and rate, and the audio view gains Loop, speed, a progress
bar and an optional waveform.

## Technical Context

- Migration `20261211231411_media_parity.exs`; down refuses while a clip has no end.
- Server: `MediaInput`, `ClipInput`, `AudioInput`, `VideoClip`, `AudioItem`, `Plans`
  (`with_audio`, `copy_audio`), `ExerciseEditorLive`, `ExerciseComponents`
  (`clip_display_name/2`, `clip_interval/1`), test-support seeding.
- Client: `clip_player/clip_model.ts` (`startOf`, nullable `effectiveEnd`), YouTube adapter
  without `endSeconds`, `audio_player/{audio_model,controller,view,html_audio_adapter}.ts`,
  `audio_player/waveform.ts`, `audio_preview.ts` (`AudioPreview` hook), `media_time.ts`,
  `practice/{session,material,engine}.ts`, `exercise_editor.ts` dirty tuples.
- Catalog: `clip.interval.whole`, `media.field.end_placeholder`, `audio.preview.open`;
  client `audio_player.loop`, `audio_player.progress_label`, `clip.default_name`,
  `clip.interval.whole`.

## Design references, per touched screen

- Exercise editor: `exercise-editor.png`; 02 §2.1 (chip), §2.3 (icon buttons); 03 §14, §15;
  04 §5.3 (media time and range); `06-screens.md` registry row "Exercise editor". The audio
  preview has no picture: its composition is recorded in 03 §15 and the registry row.
- Practice session: `session.png`; 02 §2.1, §2.4 (pill segmented control); 03 §14, §14.1 (new:
  session audio player with Loop, speed and waveform); 04 §5.3; registry row "Practice
  session".
- No route is added or changed, so the registry and the runtime audit keep their routes.

## Constitution Check

- I. Practice never stalls: the waveform is a separate best-effort `fetch`; every failure is
  swallowed and shows the progress bar; playback stays on a plain `<audio>` element.
- II. Server and device split: loop and speed run on the device; only the stored loop flag and
  the optional times are durable, saved through the exercise's own Save.
- III. Timing: clip start/end/loop limits are unchanged; a clip without an end stops at the
  video end. Audio loop restarts at the interval end on the same 100 ms watchdog and `ended`
  event as finishing (Vitest with fake timers, Playwright loop spec); real-device measurement is
  pre-merge manual verification.
- IV. Privacy and untrusted content: the waveform fetch uses `https:` URLs only (`safeUrl`),
  `credentials: "omit"`, a 30 MB cap and a timeout, and happens only after play; names stay
  `textContent`.
- V. Accessibility and languages: the loop chips and Loop button report `aria-pressed`; speed
  options are buttons with `aria-pressed`; changes are announced in the status region; the
  canvas is `aria-hidden` and the progress element keeps its label and value text; targets are
  44; no animation. Every new text is in both catalogs.
- VI. Spec is behaviour-only; technical choices are here; no new infrastructure.
- VII. Manual build of a ready issue (#70), with these artifacts.
- VIII. Tokens only, including the waveform colours (read from `--fm-*` at draw time); the
  audio player and preview are documented in 03 §14.1 and §15 and the registry rows; one
  formatter per format: media times through `ClipTime.format/1` and `formatClipTime`, media
  ranges through `ExerciseComponents` (`audio_interval/1`, `clip_interval/1`) and
  `media_time.ts`.
- Stack: video stays on the YouTube IFrame API; audio on HTML audio; `OfflineAudioContext` only
  decodes for the waveform, never times anything.
- Repository language: artifacts and commit in en-US.

## Complexity Tracking

None.
