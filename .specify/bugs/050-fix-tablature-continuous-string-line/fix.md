# Bug Fix: Tablature string line hidden behind notes; lone last measure stretched to full width

- **Slug**: 050-fix-tablature-continuous-string-line
- **Fixed**: 2026-12-19
- **Assessment**: ./assessment.md
- **Status**: applied

## Summary

The note cell no longer paints an opaque page-colored box over the string; only the fret glyph (and a non-empty technique mark) is masked, and the mask follows hover and selection. Every line now gets a grid sized for a full line (two measures), and the string gradient spans only the measures drawn (`--tab-measures`), so a lone last measure keeps single-measure width and aligns under the first measure above.

## Changes

| File | Change | Notes |
|------|--------|-------|
| `assets/css/app.css` | modified | `.tab-row` gradient now starts after the name gutter and is `(100% - gutter) * var(--tab-measures, 2) / 2` wide (default keeps full lines unchanged). `.tab-cell--note` no longer sets a background; it sets `--tab-glyph-bg`, applied to `.tab-fret` and `.tab-mark:not(:empty)` with `padding-inline: --fm-space-1`. `.tab-cell:hover` and `[aria-pressed="true"]` set `--tab-glyph-bg` to `--fm-color-bg-selected`. Removed `.tab--session .tab-cell--note:hover`; `.tab--session .tab-cell:hover` keeps the cell transparent and resets `--tab-glyph-bg` to the page color. |
| `assets/js/tablature/staff.ts` | modified | `buildLine` sets `--tab-positions` to `MEASURES_PER_LINE * per` for every line and adds `--tab-measures = count`. Cells and beat slots are still created only for existing measures. Shared by `renderEditor` and `renderReadOnly`. |
| `assets/test/tablature_staff.test.ts` | added tests | Editor and read-only line sizing. |
| `e2e/tests/tablature-editor.spec.ts` | added tests | Geometry of the lone measure; transparent cell and masked glyph. |

## Diff Highlights

```ts
line.style.setProperty("--tab-positions", String(MEASURES_PER_LINE * per))
line.style.setProperty("--tab-measures", String(count))
```

```css
.tab-row { background: linear-gradient(...) var(--fm-space-8) center /
  calc((100% - var(--fm-space-8)) * var(--tab-measures, 2) / 2) var(--fm-border-width-default) no-repeat; }
.tab-cell--note .tab-fret, .tab-cell--note .tab-mark:not(:empty) {
  background: var(--tab-glyph-bg); padding-inline: var(--fm-space-1); }
```

## Tests Added or Updated

- `assets/test/tablature_staff.test.ts` › "sizes every line for two measures, so a lone last measure keeps its width (#114)": with 3 measures both lines have `--tab-positions` 32, `--tab-measures` 2 then 1, 16 beat slots on the last line, closing barline on its last cell.
- `assets/test/tablature_staff.test.ts` › "sizes a lone last measure like one of two (#114)": same for `renderReadOnly`, 16 cells on the last line.
- `e2e/tests/tablature-editor.spec.ts` › "a lone last measure keeps the width of the measures above..." : cell (1,33) has the same x and width as (1,1); the lone line's row ends before the full line's.
- `e2e/tests/tablature-editor.spec.ts` › "the string stays visible between notes: only the fret glyph is masked": notes on positions 1-4 of one string; cell background transparent, `.tab-fret` background opaque.
- Existing "holds two measures per line, the last line one when odd" and the even-count layout e2e are unchanged and pass (unit) / untouched (e2e).

## Local Verification

- `npm --prefix assets run typecheck` → clean.
- `npm --prefix assets test` → 85 files, 1954 tests passed.
- `npm --prefix e2e run check:groups` → all 190 specs assigned once.
- Manual browser check (Chromium via Playwright against the real `tokens.css` + `app.css` and the bundled `staff.ts`, throwaway harness since removed): 3 measures, editor and session density. Cell (1,33) x/width equal cell (1,1) (29 / 36.19 px). Note cell background `rgba(0,0,0,0)`, `.tab-fret` background `rgb(244,244,248)` (page). Last line's gradient size `calc(50% - 8px)` vs `calc(100% - 16px)`. Screenshot: string line visible between `1 2 3 4`, two-digit `12` with mark `h` masked cleanly, closing barline at the lone measure's end, nothing drawn in the empty half, both densities.
- **Not run**: the new Playwright specs. The worktree has no PostgreSQL or built Phoenix release, and the e2e stack needs the HTTPS prod build. `mix precommit` also not run (no `deps/`). Run `/speckit-bug-test` or `scripts/check.sh browser` where the stack is available; targeted: `npm --prefix e2e run test:only -- tablature-editor`.

## Deviations from Assessment

None.

## Follow-ups

- The gradient CSS hardcodes `/ 2` (= `MEASURES_PER_LINE` in `staff.ts`); change both together if measures per line ever changes.
- Not checked visually: dark theme, `forced-colors`, 320px session width, hover/selected state in the editor. The mask color comes from the same variables as the well, so dark theme should match.
