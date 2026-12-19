# Bug Verification: Tablature string line hidden behind notes; lone last measure stretched (attempt 2)

- **Slug**: 050-fix-tablature-continuous-string-line-2
- **Tested**: 2026-12-19
- **Assessment**: ./assessment.md
- **Fix**: ./fix.md
- **Result**: verified

## Summary

Both symptoms are gone in a real browser (Playwright, Chromium). The note cells are transparent and only the fret glyph is masked. A lone last measure keeps single-measure width and is left-aligned. The targeted e2e specs, the tablature regression specs, the Vitest suite and the typecheck all pass. No regressions were found.

## Checks Performed

| Check | Command / Action | Result | Notes |
|-------|------------------|--------|-------|
| Reproduction (post-fix) | `npm --prefix e2e run test:only -- tablature-editor tablature-a11y` (Playwright, real browser) | pass | The lone-measure geometry spec and the continuous-string spec both pass. In the geometry spec, cell (1,33) has the x and width of (1,1). In the string spec, cells 3-1 to 3-4 are `tab-cell--note` with a `rgba(0, 0, 0, 0)` background and an opaque `.tab-fret`. |
| New / updated tests | `npm --prefix e2e run test:only -- tablature-editor tablature-a11y`; `npm --prefix assets test` | pass | The 3 new e2e specs pass (lines 129, 152 and 174). The new Vitest tests in `tablature_staff.test.ts` pass inside the full run. |
| Regression suite | `npm --prefix e2e run test:only -- "tablature-(practice\|techniques\|variations\|warnings)"`; `npm --prefix assets test` | pass | E2E: 47 passed. Vitest: 85 files, 1954 tests passed. The full e2e suite was not run, per the operator guidance. `mix test` was not re-run in this session. |
| Lint / type-check | `npm --prefix assets run typecheck` | pass | `tsc --noEmit` is clean. `mix precommit` was not run. |

## Output Excerpts

```
Running 18 tests using 4 workers
  ✓ tablature-editor.spec.ts:129  a lone last measure keeps the width of the measures above ... (#114)
  ✓ tablature-editor.spec.ts:152  the string stays visible between notes: only the fret glyph is masked (#114)
  ✓ tablature-editor.spec.ts:174  a selected note's glyph mask follows the selection highlight (#114)
  ✓ tablature-editor.spec.ts:189  a keystroke reaches the screen in under 100 ms
  18 passed (1.0m)

47 passed (1.6m)   # tablature-(practice|techniques|variations|warnings)

Test Files  85 passed (85)
     Tests  1954 passed (1954)
```

### The earlier failure at `tablature-editor.spec.ts:152`

The operator guidance reported a failure at this line: `#tab-cell-3-4` got `rgb(224, 225, 236)` instead of `rgba(0, 0, 0, 0)`, with `aria-pressed="true"`. That was a **spec** problem, not a fix problem. The background was `--fm-color-bg-selected`, the existing selection highlight. The issue says that highlight must keep its look.

The current spec at line 152 differs. After typing, it runs `selectCell(page, 1, 10)` and `page.mouse.move(0, 0)`, so no checked cell is selected or hovered. It also asserts `not.toHaveAttribute("aria-pressed", "true")` as a guard. It passes in this run. The fix is correct. The spec as now written is correct too.

### Timing spec

`tablature-editor.spec.ts:189` (keystroke under 100 ms) passed on the first run in this session. It had failed under 4-worker load in earlier runs. That is a load-sensitive flake unrelated to the change.

## Residual Risks

- The full e2e suite (`npm --prefix e2e test`, about 20 minutes on one worker, run last as the final gate) and `mix precommit` were not run here. `mix` suites were reported green in the previous session, and I did not repeat them.
- Selected and hovered note cells still hide the string under that one cell. The issue requires this.
- The `/ 2` in the `.tab-row` gradient duplicates `MEASURES_PER_LINE`. A comment ties the two together.
- In `forced-colors` mode, the string line may show through the digits. This is accepted.
- Light and dark themes and the session density were not checked by eye. The a11y axe specs at 320 px and 1440 px pass.

## Recommendation

Close the bug. The fix is verified end to end in a real browser, and the regressions are green. Leave the full e2e suite and `mix precommit` to CI as the final gate.
