# Bug Fix: Tablature string line hidden behind notes; lone last measure stretched (attempt 2)

- **Slug**: 050-fix-tablature-continuous-string-line-2
- **Fixed**: 2026-12-19
- **Assessment**: ./assessment.md
- **Status**: applied

## Summary

Same source fix as attempt 1 (which held), re-applied: note cells are transparent and only the fret glyph is masked, and every line's grid is sized for a full line so a lone last measure keeps single-measure width. The continuous-string e2e is corrected so it never asserts on a selected or hovered cell.

## Changes

| File | Change | Notes |
|------|--------|-------|
| `assets/css/app.css` | modified | `.tab-cell--note` no longer paints the cell; sets `--tab-glyph-bg`. `.tab-fret` and non-empty `.tab-mark` carry the mask and `padding-inline`. `:hover` and `[aria-pressed="true"]` set `--tab-glyph-bg` to `--fm-color-bg-selected`; `.tab--session .tab-cell:hover` resets it to the page colour. Removed `.tab--session .tab-cell--note:hover`. `.tab-row` string gradient starts after the gutter and is sized by `--tab-measures` (default 2). Comment ties the `/ 2` to `MEASURES_PER_LINE` |
| `assets/js/tablature/staff.ts` | modified | `buildLine` sets `--tab-positions` to `MEASURES_PER_LINE * per` and adds `--tab-measures` = `count`. Cells and beat slots are still created only for existing measures |
| `assets/test/tablature_staff.test.ts` | added tests | `renderEditor` and `renderReadOnly` with 3 measures |
| `e2e/tests/tablature-editor.spec.ts` | added tests | lone measure geometry; continuous string (corrected); selected-glyph mask |

## Diff Highlights

```ts
line.style.setProperty("--tab-positions", String(MEASURES_PER_LINE * per))
line.style.setProperty("--tab-measures", String(count))
```

```css
.tab-cell--note { --tab-glyph-bg: var(--fm-color-bg-page); }
.tab-cell--note .tab-fret,
.tab-cell--note .tab-mark:not(:empty) { background: var(--tab-glyph-bg); padding-inline: var(--fm-space-1); }
```

## Tests Added or Updated

- `assets/test/tablature_staff.test.ts` "sizes every line for two measures, so a lone last measure keeps its width (#114)": `--tab-positions` 32/32, `--tab-measures` 2/1, 16 beat slots on the lone line, last cell carries `data-bar-end`.
- `assets/test/tablature_staff.test.ts` "sizes a lone last measure like one of two (#114)": the same for `renderReadOnly`, session density.
- `e2e/tests/tablature-editor.spec.ts` "a lone last measure keeps the width of the measures above and its string stops at its end (#114)": cell (1,33) has the x and width of (1,1); the lone line ends before the full line.
- `e2e/tests/tablature-editor.spec.ts` "the string stays visible between notes: only the fret glyph is masked (#114)": types `1 2 3 4` on string 3, then selects an empty cell on string 1 and moves the pointer to (0,0). Asserts no checked cell is `aria-pressed`, each is `tab-cell--note` with a transparent background, and its `.tab-fret` is opaque. This is the corrected design.
- `e2e/tests/tablature-editor.spec.ts` "a selected note's glyph mask follows the selection highlight (#114)": the selected cell's `.tab-fret` background equals the cell's (polled, since the cell background eases in).

## Local Verification

- `npm --prefix assets run typecheck` → pass.
- `npm --prefix assets test -- tablature_staff` → 20 passed.
- `npm --prefix e2e run test:only -- tablature-editor tablature-a11y` → 17 passed, 1 failed: "a keystroke reaches the screen in under 100 ms" (200 ms with 4 workers). Rerun alone with `-g keystroke --workers=1` → passed. Same load-sensitive timing flake as in attempt 1, unrelated to the change.
- `npm --prefix e2e run test:only -- "tablature-(practice|techniques|variations|warnings)"` → 47 passed.
- Closing barline: the lone line's last cell stays the row's last child, covered by the Vitest assertion on `data-bar-end`.
- Not run: `mix precommit` and the full e2e suite (final gate, left to the test step and CI).

## Deviations from Assessment

None.

## Follow-ups

- The `/ 2` in the `.tab-row` gradient duplicates `MEASURES_PER_LINE`; the comment ties them, but a CSS variable set from `staff.ts` would remove the duplication.
- Selected or hovered cells still hide the string under that one cell, as the issue requires.
- `forced-colors` mode may show the line through the digits (acceptable per the assessment).
