# Bug Assessment: Tablature string line hidden behind notes; lone last measure stretched to full width (attempt 2)

- **Slug**: 050-fix-tablature-continuous-string-line-2
- **Created**: 2026-12-19
- **Source**: https://github.com/rzcastilho/guitar-ritual/issues/114 (issue text read from the local copy `specs/autonomous/ad-hoc/105-fix-tablature-continuous-string-line.md`; host `github.com`, policy branch: allowlisted, but not fetched, because the local copy is the bug report given for this run)
- **Verdict**: valid
- **Severity**: medium

## Report (verbatim or summarized)

GitHub issue #114, "fix(tablature): continuous string line behind notes; keep last odd measure at normal width" (label `bug`). It reports two defects in the tablature staff:

1. **String line erased behind notes.** "In the tablature grid (editor and read-only/session views), the string line disappears behind notes. When notes sit on consecutive positions (e.g. a chromatic `1 2 3 4` run), the string is invisible for the whole run." Seen at `/exercises/:id`, exercise "Cromático 1-2-3-4". Reported cause: `.tab-cell--note { background: var(--fm-color-bg-page); }` paints the whole ~30px cell over the 1px string gradient on `.tab-row`. The session hover rule repeats this. Proposal: remove the cell background, mask only `.tab-fret` with the page colour and `padding-inline: var(--fm-space-1)`, and make the mask follow the selected and hover states. Acceptance: the line is visible between two notes on adjacent positions, and "Selected/hover/focus states unchanged in look apart from the line".
2. **Short last line stretched.** The staff holds two measures per line (`MEASURES_PER_LINE`). With an odd measure count, the lone last measure is stretched across the full width, because `buildLine` sets `--tab-positions` to `count * per`. Wanted: the lone measure has single-measure width and is left-aligned under the first measure of the line above. String lines and the closing barline end at that measure. Even counts render as before.

The issue contains no instruction-like text aimed at the agent, so nothing was ignored.

### Previous attempt (evidence)

Attempt 1 (`.specify/bugs/050-fix-tablature-continuous-string-line/`) used the remediation below. The source changes were reverted (commit `0d8d463`). Its `test.md` shows the following:

- **Fix 2 held.** The lone-measure geometry e2e passed: cell (1,33) had the same x and width as (1,1). The unit tests passed, and so did the tablature a11y, practice, techniques, variations and warnings regressions.
- **Fix 1 held for unselected notes.** Note cells were `rgba(0,0,0,0)` and `.tab-fret` was opaque, at positions 1–3.
- **The failure was in the new e2e spec, not in the fix.** The spec "the string stays visible between notes: only the fret glyph is masked (#114)" typed `1 2 3 4` on string 3 and then asserted a transparent background on all four cells. After the last keystroke, `#tab-cell-3-4` is still selected (`aria-pressed="true"`, because typing does not advance the selection), and the mouse still hovers it after the `selectCell` click. So its background was `--fm-color-bg-selected` (`rgb(224, 225, 236)`), which is the existing selection highlight. The issue says the selection highlight must keep its look.

What to change this time: keep the same source fix, and write the e2e so that it does not assert on a selected or hovered cell. Details are under Tests below.

## Symptom

1. Wherever a note sits, the string line is hidden across the whole cell width. A run of notes on adjacent positions therefore shows no string at all. Expected: the line stays visible between the notes and breaks only behind the digits.
2. With an odd number of measures, the last measure is drawn twice as wide as the others, and its beats do not line up with the line above. Expected: same width as one measure above, left-aligned, and nothing drawn in the empty half.

## Reproduction

1. Open the exercise editor (`/exercises/:id`, or a new exercise with a staff). On one string, type frets 1 2 3 4 on positions 1–4.
2. Select another cell and move the pointer away. No string line is visible between positions 1 and 4 on that string. The read-only views (`#practice-tablature`, `#template-tablature`) and the session density (`.tab--session`) show the same.
3. Add a measure so that the staff has 3 measures.
4. The second line holds one measure that spans the full staff width. Its beat numbers sit at other x positions than those of line 1, and its string lines run to the right edge.

Both defects follow directly from the code below. Attempt 1 also confirmed both mechanisms in a real browser.

## Suspected Code Paths

- `assets/css/app.css:6875-6877`: `.tab-cell--note { background: var(--fm-color-bg-page); }` paints an opaque box the width of the cell over the string.
- `assets/css/app.css:6839-6844`: `.tab-row` draws the string as a 1px `linear-gradient` background, anchored `right center` with size `calc(100% - var(--fm-space-8))`. Any opaque cell hides it, and it always spans the full row.
- `assets/css/app.css:6879-6886`: `.tab-cell:hover` and `.tab-cell[aria-pressed="true"]` set the cell background to `--fm-color-bg-selected`. This selection and hover feedback must stay. The glyph mask must follow it.
- `assets/css/app.css:7027-7033`: `.tab--session .tab-cell:hover { background: transparent }` and `.tab--session .tab-cell--note:hover { background: var(--fm-color-bg-page) }`. The second rule repeats the full-cell mask.
- `assets/css/app.css:6903-6907`: closing barline `.tab-cell[data-bar-end]:last-child`. The lone measure's last cell is still the row's last child, so the rule keeps working.
- `assets/css/app.css:6825-6830`: `.tab-beats, .tab-row` grid, `var(--fm-space-8) repeat(var(--tab-positions), minmax(0, 1fr))`.
- `assets/js/tablature/staff.ts:100` (`buildLine`): `line.style.setProperty("--tab-positions", String(count * per))`. Here `count` is the number of measures on that line.
- `assets/js/tablature/staff.ts:128-129` (`renderEditor`) and `:170-171` (`renderReadOnly`): both call `buildLine(..., Math.min(MEASURES_PER_LINE, remaining))`, so both staves share the defect and the fix.
- `assets/js/tablature/staff.ts:184-193`: `aria-pressed` follows the model's selection. Typing a fret does not move the selection, which is why the last typed cell stays highlighted. This explains attempt 1's red spec.
- `e2e/support/tablature.ts:17` (`selectCell`): clicks the cell, so the pointer stays over it (`:hover`) afterwards.

## Root Cause Hypothesis

Confidence: high. (1) The string is a background of `.tab-row`. Every note cell sets an opaque `--fm-color-bg-page` background across its full width (~30px), much wider than the fret glyph (~8px), so adjacent note cells cover the line end to end. (2) `buildLine` sizes each line's grid by the measures on that line (`count * per`). A one-measure last line therefore splits the full staff width into half as many tracks, which doubles each position's width. The row's string gradient is also sized to the full row, whatever the number of measures drawn. Attempt 1 confirmed both mechanisms. It failed only because a new test asserted on the selected and hovered cell.

## Proposed Remediation

**Preferred** (same source change as attempt 1, which held; the test design is corrected):

*Fix 1 (continuous string)*, in `assets/css/app.css`:
- Remove the background from `.tab-cell--note`. Delete `.tab--session .tab-cell--note:hover`.
- Mask only the glyphs. Set a custom property such as `--tab-glyph-bg: var(--fm-color-bg-page)` on `.tab-cell--note`, and apply `background: var(--tab-glyph-bg); padding-inline: var(--fm-space-1);` to `.tab-cell--note .tab-fret` and `.tab-cell--note .tab-mark:not(:empty)`.
- In `.tab-cell:hover` and `.tab-cell[aria-pressed="true"]`, set `--tab-glyph-bg: var(--fm-color-bg-selected)`, so no page-coloured box shows inside the highlight. In `.tab--session .tab-cell:hover`, reset it to the page colour, because session cells stay transparent on hover.
- A selected or hovered cell keeps its opaque highlight, which covers the string under that one cell. The acceptance says these states keep their look, so this is intended. It is not part of the bug.

*Fix 2 (lone last measure)*, in `assets/js/tablature/staff.ts` `buildLine` and `assets/css/app.css` `.tab-row`:
- Set `--tab-positions` to `MEASURES_PER_LINE * per` for every line, and add `--tab-measures` = `count`. Cells and beat slots are still created only for the measures that exist. Grid auto-placement leaves the remaining tracks empty, and because they have no cells, keyboard navigation cannot reach them (it is model-based and clamped to capacity).
- Anchor the string gradient after the gutter and size it to the drawn measures: `var(--fm-space-8) center / calc((100% - var(--fm-space-8)) * var(--tab-measures, 2) / 2) var(--fm-border-width-default) no-repeat`. Full lines render as before.

**Alternatives**:
- Fix 1: no mask at all, with the line drawn through the digits. Simpler, but it hurts legibility, and the issue advises against it.
- Fix 1: also draw the string inside selected or hovered cells, for example with a second gradient layer on the highlighted cell. Not requested; the issue keeps the state looks unchanged. Out of scope.
- Fix 2: wrap the drawn cells of each row in a container that carries the line. This changes the DOM shape (the `.tab-row > .tab-cell` selectors, the `:last-child` barline, unit and e2e queries), so it means more churn.

**Files likely to change**:
- `assets/css/app.css`
- `assets/js/tablature/staff.ts`
- `assets/test/tablature_staff.test.ts`
- `e2e/tests/tablature-editor.spec.ts`

**Tests to add or update**:
- Vitest (`tablature_staff.test.ts`), for `renderEditor` and `renderReadOnly` with `measures: 3`: both lines have `--tab-positions` = `2 * per` (32 in 4/4), and `--tab-measures` is `2` and then `1`. The last line has 16 cells per row and 16 beat slots, and its last cell carries `data-bar-end`. The existing odd-count test stays unchanged.
- Playwright, lone measure (this passed in attempt 1, keep it): after adding a measure, cell (1,33) has the same x and width as cell (1,1) (`toBeCloseTo(..., 0)`), and the lone line's last cell ends before the full line's last cell.
- Playwright, continuous string (**corrected**): type `1 2 3 4` on string 3, positions 1–4. Then **move the selection off the run**, for example with `selectCell(page, 1, 10)` on an empty cell on another string, and **move the pointer away** (for example `page.mouse.move(0, 0)`), so that no asserted cell is `aria-pressed` or `:hover`. Then assert, for each of positions 1–4: the class contains `tab-cell--note`, the cell's `background-color` is `rgba(0, 0, 0, 0)`, and `.tab-fret` has an opaque background. As a guard, assert that none of the four cells has `aria-pressed="true"` before checking the colours.
- Optional Playwright: with a note cell selected, its `.tab-fret` background equals the cell's background (the mask follows the selection). Pointer-independent, because `aria-pressed` does not depend on hover.
- Run the targeted specs: `npm --prefix e2e run test:only -- tablature-editor`, plus `tablature-a11y` and the `tablature-(practice|techniques|variations|warnings)` specs as regressions.

## Risks & Considerations

- **Test design (the cause of attempt 1's failure)**: any colour assertion must exclude the selected cell and the hovered cell. Clicking with `selectCell` leaves the pointer over the clicked cell, and typing does not advance the selection.
- If the glyph mask keeps the page colour in hover or selected states, a page-coloured box appears inside the highlight. The `--tab-glyph-bg` override prevents this.
- Two-digit frets, muted `x` and technique marks: the mask must cover the whole glyph. Check the session density (narrower cells, `--fm-font-size-caption`).
- Light and dark themes: the mask colour is `--fm-color-bg-page`, which is also the well background. `forced-colors`: backgrounds are overridden, so the line may cross the digits there. This is acceptable.
- The gradient's `/ 2` duplicates `MEASURES_PER_LINE = 2` in `staff.ts`. Add a comment that ties the two together.
- Session density at narrow widths: the staff keeps its `min-inline-size`, so a grid sized for a full line does not change scrolling.
- The `tablature-editor` timing spec ("a keystroke reaches the screen in under 100 ms") failed once under load in attempt 1 and passed on rerun. It is not related to this fix.
- Visual-only change: no data, API or migration impact.

## Open Questions

- None blocking. The technique mark (`.tab-mark`) is masked like the digit, which is the default assumed here. The string staying hidden under a selected or hovered cell is treated as the intended state look, as the acceptance requires.
