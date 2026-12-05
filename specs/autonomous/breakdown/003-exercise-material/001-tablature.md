# 003-exercise-material / 001 — Tablature

**Source:** [§ FR-6 Exercise editor: tablature](../../guitar-ritual/03-functional-requirements.md#fr-6-exercise-editor-tablature), [§ FR-9 Practice session — Exercise material](../../guitar-ritual/03-functional-requirements.md#exercise-material), [§ DM-5 Tablature](../../guitar-ritual/04-data-model.md#dm-5-tablature), [§ DM-2 Exercise](../../guitar-ritual/04-data-model.md#dm-2-exercise), [§ 2 Exercises](../../guitar-ritual/08-edge-cases-and-error-handling.md#2-exercises), [§ NFR-5 Accessibility](../../guitar-ritual/06-non-functional-requirements.md#nfr-5-accessibility)

**Prerequisites:** 001-mvp/003-exercise-library, 001-mvp/006-daily-session.

## Prompt

> The guitarist writes the exercise's tablature inside the product itself and reads it during practice without looking elsewhere. In the editor, the tablature is a graphical six-string staff divided into measures, with the beat count above it. They choose the time signature — 4/4 (16 positions per measure), 3/4 or 6/8 (12 positions) — and the exercise tuning: standard (E A D G B E), Drop D or half-step down; the string names follow the tuning, which also applies to the same exercise's fretboard. They click a string and a point in the measure; the position is highlighted and described in text (string, measure, position, fret). They type the fret from 0 to 24 on the physical keyboard or an on-screen number pad (two digits in sequence), move the selection with the arrow keys, and delete with Backspace or Delete. They mark techniques on the note — hammer-on, pull-off, slide, bend, vibrato (marking again removes it) — or a muted note ("x"). They add a measure at the end, remove the last one (minimum one), and "Clear" erases the notes while keeping the measures. The staff wraps every two measures and scrolls horizontally on narrow screens. There is no rhythmic notation and no audio playback.
>
> In the session, the tablature appears read-only with time signature, tuning, count and techniques. Plan copies (002-ready-made-plans/003) carry the tablature along.
>
> Scenarios: when the user switches from 4/4 to 3/4 and notes would fall past the last measure, the system warns first and, on save, discards those notes. When they change the tuning to Drop D, the numbers do not change, the string names do, and the system warns that the resulting notes changed. When navigating by keyboard only, each position announces string, measure and content.

## Scope boundary

Does not include the fretboard (003-exercise-material/002 to 004).

## Open questions

- Maximum number of measures per tablature (Q-4).
