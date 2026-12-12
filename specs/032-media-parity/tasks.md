---

description: "Task list for Media Parity"
---

# Tasks: Media Parity

**Input**: `specs/032-media-parity/spec.md`, `plan.md`

**Tests**: Included (ExUnit, Vitest and Playwright).

## Phase 1: Data model (#70 § 1)

- [x] T001 Migration: nullable clip start/end/name with audio-style checks; `audio_items.loop`.
- [x] T002 `VideoClip` optional fields and name normaliser; `AudioItem.loop`.
- [x] T003 `MediaInput` shared by `ClipInput` and `AudioInput`; drop `clip.error.end_required`.

## Phase 2: Server consumers (#70 § 2)

- [x] T004 `Plans.with_audio/1` and `copy_audio/2` carry `loop`.
- [x] T005 Shared interval wording; test-support seeds optional clip fields and audio loop.

## Phase 3: Editor (#70 § 3)

- [x] T006 Clip add without default name; `clip_display_name/2`; recovery with optional values.
- [x] T007 Audio loop chip, `toggle_audio_loop`, `sync_loops` for both media, loop in drafts,
  recovery and baseline; audio preview button and container.

## Phase 4: Client players (#70 § 4)

- [x] T008 Clip model and controller with null start/end; YouTube adapter without an end.
- [x] T009 Audio model loop decision; controller loop and rate; adapter `setRate`.
- [x] T010 Audio view Loop, speed, progress bar and waveform; `AudioPreview` hook.
- [x] T011 Practice payload types, clip "Clip n" fallback and shared interval text.

## Phase 5: Tests (#70 § 5)

- [x] T012 ExUnit: inputs, migrations, plans, editor, components, catalog.
- [x] T013 Vitest: clip model, audio model and controller, waveform, audio preview, practice.
- [x] T014 Playwright: clip add/errors, audio loop/preview, practice loop/speed/waveform.

## Phase 6: Design system (#70, Principle VIII)

- [x] T015 Document the session audio player (03 §14.1), the audio row loop chip and preview
  (03 §15), optional clip bounds and names (03 §14), and update the registry rows in
  `06-screens.md`.

### Pre-merge manual verification

- Compare the exercise editor (audio rows with loop chip and preview open) and the practice
  session (audio player with Loop, speed and waveform) with `exercise-editor.png` and
  `session.png` at 1440 points, and check both at 320 points; record the result in the PR.
- On a real device, play a looping audio item and a clip without an end: the loop restarts
  and the clip stops within 1 s of the limits (Principle III); record in the PR.
- With a real CORS-enabled host and a real host without CORS headers: the waveform shows on
  the first and the progress bar on the second, and both play.

