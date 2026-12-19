# Bug Review: Tablature string line hidden behind notes; lone last measure stretched to full width

- **Slug**: 050-fix-tablature-continuous-string-line
- **Decision**: approve

## Reasons

The root cause is supported by the cited code:

- `assets/css/app.css` `.tab-cell--note { background: var(--fm-color-bg-page); }` paints the full cell opaque, over the string, which `.tab-row` draws as a 1px `linear-gradient` background (`calc(100% - var(--fm-space-8))` wide, anchored right). `.tab--session .tab-cell--note:hover` repeats the page background. Adjacent note cells therefore hide the line end to end, as reported.
- `assets/js/tablature/staff.ts:100` sets `--tab-positions` to `count * per`, where `count` is the measures on that line (`Math.min(MEASURES_PER_LINE, remaining)` in both `renderEditor` and `renderReadOnly`). The grid is `repeat(var(--tab-positions), minmax(0, 1fr))`, so a one-measure line splits the full width into half as many tracks, and the row gradient always spans the full row.
- `assets/js/tablature/model.ts` `move`/`select` clamp to `capacity(state)`, so empty grid tracks without cells are not reachable by keyboard, as the assessment states.

The remediation stays within the report. It changes the note-cell and glyph mask CSS, makes the mask follow the hover/selected states (the issue asks for this check), sizes every line's grid for `MEASURES_PER_LINE` measures, and limits the string gradient to the drawn measures with a custom property. These are the issue's own proposals. Even measure counts keep their current output, and the closing barline rule (`[data-bar-end]:last-child`) still matches the lone measure's last cell. The optional `.tab-mark` masking is part of the technique-mark check the issue asks for, so it is in scope.

No existing test is weakened or removed. The existing Vitest "holds two measures per line, the last line one when odd" asserts only cell counts (32 and 16), and those stay the same under the fix. No test checks `--tab-positions`. The planned tests only add assertions: grid width per line, `--tab-measures`, geometry alignment in Playwright, and computed mask styles.

Notes for the fix step (not blocking): the session hover rule must still leave the glyph mask page-colored; check the mask on two-digit frets and in session density; keep the gradient default (`--tab-measures` unset → full width) so full lines stay the same.
