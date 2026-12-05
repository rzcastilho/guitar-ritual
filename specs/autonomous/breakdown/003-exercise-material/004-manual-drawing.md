# 003-exercise-material / 004 — Manual fretboard drawing

**Source:** [§ FR-7 Manual drawing](../../guitar-ritual/03-functional-requirements.md#manual-drawing), [§ FR-7 Content](../../guitar-ritual/03-functional-requirements.md#content), [§ DM-6 Fretboard diagram](../../guitar-ritual/04-data-model.md#dm-6-fretboard-diagram), [§ 2 Exercises](../../guitar-ritual/08-edge-cases-and-error-handling.md#2-exercises)

**Prerequisites:** 003-exercise-material/002-fretboard-scales-and-chords.

## Prompt

> The advanced guitarist has shapes no ready-made scale describes — a lick, her own fingering, a specific chord voicing. In the fretboard editor, she chooses "manual drawing" mode. She picks the mark type — note, root, third, fifth, seventh or highlight — and clicks frets to apply it; clicking again with the same mark removes the note. She names the drawing (for example "Lick 1 — Am"), can start from the previous automatic configuration (the scale or chord that was set up becomes editable manual marks) and can clear the fretboard. Strings on/off, note text and left-handed mirroring still apply. Marks carry text and a legend, never color alone, and every fret is keyboard-operable, announcing string, fret and mark. Reopening the exercise restores manual mode with all marks and the name. In practice, the "Fretboard & scales" tool shows the manual drawing identified by its name.
>
> Scenarios: when the user starts from "A minor pentatonic" and adds a highlight mark on fret 7 of the third string, the drawing keeps every scale note plus the new mark. When she changes the exercise tuning to half-step down, manual marks stay on the same frets and the system warns that the resulting notes changed. When she clicks "Clear", the fretboard is empty and the status line says "no notes marked".

## Scope boundary

Does not include audio playback of the drawing or exporting it as an image — they are not in the specification.
