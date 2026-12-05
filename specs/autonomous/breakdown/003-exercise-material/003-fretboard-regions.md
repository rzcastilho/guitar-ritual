# 003-exercise-material / 003 — Fretboard regions

**Source:** [§ FR-7 Region and display](../../guitar-ritual/03-functional-requirements.md#region-and-display), [§ DM-6 Fretboard diagram](../../guitar-ritual/04-data-model.md#dm-6-fretboard-diagram), [§ 2 Exercises](../../guitar-ritual/08-edge-cases-and-error-handling.md#2-exercises)

**Prerequisites:** 003-exercise-material/002-fretboard-scales-and-chords.

## Prompt

> Studying a scale across the whole neck is confusing; the guitarist wants to crop the region they are working on. Besides the whole neck (frets 0 to 17), the user chooses among three other regions for the exercise diagram. With a fret range, they set the first and last fret between 0 and 17. With CAGED, they choose the shape — C, A, G, E or D — and the system shows the corresponding region around the root, stating the frets it covers. With notes per string, they choose the position: seven-note scales use three notes per string and pentatonics use two; the option is unavailable for chords and the blues scale. The region is part of the saved configuration and is restored when the exercise is reopened; in practice, the fretboard is cropped to the region, with at least five frets shown.
>
> Scenarios: when the user picks G major, CAGED shape E, the fretboard shows the region around the root at fret 3 and the status line states the frets covered. When they pick fret range 5 to 8 with a scale that has few notes there, only those notes appear; if none, the status line says "no notes marked". When they switch from minor pentatonic to blues with "notes per string" selected, the option becomes unavailable and the region falls back to a valid option, with a notice. When they pick a chord, "notes per string" is not offered.

## Scope boundary

Does not include the exact fingering of each CAGED shape — only the approximate region, until Q-9 is decided.

## Open questions

- CAGED as a fret region (design) or as the exact fingering of each shape (Q-9)?
