# Contract: practice `load` reply and session tool tab

## 1. Block payload addition

```text
ServerBlock.fretboard?: null | {
  mode: "scale" | "chord" | "both",
  root: 0..11, scale: ScaleId, chord: ChordId, chord_root: 0..11,
  extras: number[], highlights: number[], strings: boolean[6],
  label: "interval" | "note", mirrored: boolean,
  tuning: "standard" | "drop_d" | "half_step_down"
}
```

- `null` (or absent, for older cached replies) when the exercise is Blank.
- `session.ts` maps it to `PracticeBlock.fretboard` (same shape, camel-case not needed — keys are
  already single words except `chord_root`, kept as is).

## 2. Tool tabs

- `BUILT_TOOLS = ["metronome", "fretboard_scales"]`.
- `toolTabs(block)` includes `"fretboard_scales"` whenever `block.tools` includes it (diagram or
  not); order stays `metronome, tuner, recorder, fretboard_scales`.
- Tab `#practice-tool-tab-fretboard_scales`, panel `#practice-tool-panel-fretboard_scales`, name
  from `practice.tool.fretboard_scales` ("Fretboard & scales").

## 3. Panel content

| Block state | Panel |
|---|---|
| fretboard non-null and count > 0 | `#practice-fretboard` (`role="img"`, `aria-label` = `fretboard.diagram` with name, frets, count), cropped frets (data-model § 4), session density, mirror and note text as stored, legend `#practice-fretboard-legend`, caption `#practice-fretboard-frets` "Frets {from}–{to}" |
| fretboard null, or count = 0 | `#practice-fretboard-empty`: `fretboard.empty` text and a link `#practice-fretboard-edit` to `/exercises/:exercise_id` |
| tool off | no tab, no panel |

- Rendering happens on block focus from memory; no request is made. A render error is caught by
  the same guard as the material section so the timer never stops (Principle I).
- `disconnected`/`reconnected` do not touch the panel.
