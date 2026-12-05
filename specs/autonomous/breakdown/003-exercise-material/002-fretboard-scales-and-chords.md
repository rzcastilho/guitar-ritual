# 003-exercise-material / 002 — Fretboard: scales, chords and degrees

**Source:** [§ FR-7 Content](../../guitar-ritual/03-functional-requirements.md#content), [§ FR-7 Degrees](../../guitar-ritual/03-functional-requirements.md#degrees), [§ FR-7 Region and display](../../guitar-ritual/03-functional-requirements.md#region-and-display), [§ FR-12 Fretboard & scales during practice](../../guitar-ritual/03-functional-requirements.md#fr-12-fretboard--scales-during-practice), [§ DM-6 Fretboard diagram](../../guitar-ritual/04-data-model.md#dm-6-fretboard-diagram), [§ 2 Exercises](../../guitar-ritual/08-edge-cases-and-error-handling.md#2-exercises), [§ NFR-5 Accessibility](../../guitar-ritual/06-non-functional-requirements.md#nfr-5-accessibility)

**Prerequisites:** 003-exercise-material/001-tablature (exercise tuning).

## Prompt

> Someone studying a scale or arpeggio wants to see the notes on the fretboard, with the degrees that matter highlighted, to understand the shape instead of memorizing it. In the editor, the user chooses what to show: scale, chord/arpeggio, or scale with chord in layers. They choose the root among the twelve notes; for a scale, one of twelve (major, Dorian, Phrygian, Lydian, Mixolydian, natural minor, Locrian, harmonic minor, melodic minor, minor pentatonic, major pentatonic, blues); for a chord, one of sixteen (major, minor, diminished, augmented, sus2, sus4, maj7, 7, m7, m7♭5, dim7, m(maj7), 6, m6, add9, 9). In layers, they choose scale and scale root, chord and chord root; the chord sits in the foreground and the rest of the scale is smaller and dimmed, with degrees counted from the chord root. A grid of the twelve intervals (1, ♭2, 2… 7) lets them show and highlight: intervals in the scale/chord are always shown; others come in as "extra". Highlighted root, thirds, fifths and sevenths have their own colors, always with text in the note and a legend. Shortcuts highlight thirds, fifths, sevenths or everything, clear extras, and add the missing seventh (minor when the third is minor). The user turns strings on/off, picks the note text (interval, note name or none) and mirrors for left-handed players. The whole neck (frets 0 to 17) is the region in this slice. A status line says how the diagram appears in practice and how many notes it has; reopening restores the full configuration.
>
> In the session, the "Fretboard & scales" tool (turned on per block in the plan) shows the diagram with the same colors, text, orientation and legend, cropped to the frets used (minimum five). Plan copies carry the diagram.
>
> Scenarios: when the user picks A minor pentatonic and highlights thirds, the ♭3 (C) appears in the third color with the text "♭3". When they turn off every string, the status line says "no notes marked". When the block has the tool on but the exercise has no diagram, the session says so and links to editing the exercise.

## Scope boundary

Does not include fret range, CAGED and notes per string (003-exercise-material/003) nor manual drawing (003-exercise-material/004).
