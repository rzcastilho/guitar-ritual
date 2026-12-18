# Note Reader practice tool (#104)

## Summary

- New practice tool `note_reader`: a well in the practice session that listens to the microphone and shows the note being played (name, octave, frequency, cents) with a trail of the last eight stable notes.
- Plan blocks get a Note Reader chip; the tool is copied, duplicated and exported with the block, and never published in snapshots.
- Microphone permission explanation is shared with the tuner (`fretmonk:tuner:explained`); only one microphone tool listens at a time (tuner, recorder, Note Reader).
- Nothing about readings, notes or the trail is sent or stored (FR-018).
- Documentation updated: `02-components.md` §11, `03-domain-components.md` §§27, 29, 30, `04-patterns.md` §§4.4, 5.3, `06-screens.md`.

## Pre-merge manual verification (to be done by the operator; results go here)

- [ ] Real guitar on a laptop microphone and on a phone: open strings in standard, drop D (D2) and half-step down (flats), fret 12 of the sixth string, fret 22 and fret 24 of the first string; note and octave correct, deviation consistent with a reference tuner within 3 cents.
- [ ] Pluck-to-reading delay under 200 ms, measured from a screen recording at 60 fps or more.
- [ ] Vibrato and slides on a real guitar: the trail does not fill with passing notes.
- [ ] Screen reader (VoiceOver and NVDA): a stable note is announced once; frequency, cents and clearing are not.
- [ ] Visual comparison of the `/practice` well with the composition recorded in `06-screens.md` and `03-domain-components.md` §30 at 1440 and 320 points, in both themes.
- [ ] Unplug a USB microphone while listening: the disconnection message shows and nothing restarts.
