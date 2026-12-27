# 015-import-and-export / 001 — Import tablature from Guitar Pro

**Source:** [§ Pro candidates not built yet](../../feature-map-and-pro-split.md#pro-candidates-not-built-yet)

**Prerequisites:** 003-exercise-material/001-tablature, 013-pro-subscription, wave 014 (tunings and instruments).

## Prompt

> Guitarists and teachers already have tablature in Guitar Pro files, and typing it again note by note is slow. In the exercise editor, a Pro user can now choose a Guitar Pro file, see its tracks with name, instrument and tuning, pick one track and a range of measures, and preview the result before accepting it. The result becomes a normal tablature of the exercise, or one more variation, and can be edited like any other. The range is up to 16 measures, the same as every tablature. Tuning and time signature come from the file. Fretmonk's tablature shows positions, not rhythm: 16 per 4/4 measure and 12 per 3/4 or 6/8. Notes that fall between positions go to the nearest free one, and the preview counts what was moved, simplified or left out. Hammer-ons, pull-offs, slides, bends, vibrato and muted notes are kept. The file itself is read and discarded, never stored or shared.
>
> Scenarios: when a user picks measures 9 to 16 of the lead track, the preview shows those eight measures and accepting adds them. When a range has a time signature Fretmonk does not support, such as 7/8, the user is told which measures and can choose others. When a file is damaged, protected, over 5 MB or not a Guitar Pro file, a clear message appears and the exercise is unchanged. When the exercise already has 8 tablatures, the user is told before choosing a file and can replace one. When the user leaves without saving the exercise, nothing is imported. When a Free user opens the option, the Pro explanation appears.

## Scope boundary

Does not include exporting to Guitar Pro, MusicXML or MIDI, importing a whole song as several exercises, rhythm or playback.

## Open questions

- Which generations of the Guitar Pro format to support is for the plan phase; the most recent and the widely shared older ones matter most.
- Files shared online are often transcriptions of protected songs. The terms (Q-2) must say that users answer for what they import and publish.
