# Bug Verification: Tablature string line hidden behind notes; lone last measure stretched to full width

- **Slug**: 050-fix-tablature-continuous-string-line
- **Tested**: 2026-12-19
- **Assessment**: ./assessment.md
- **Fix**: ./fix.md
- **Result**: partial

## Summary

The fix holds. Both defects are gone in the real browser: the lone last measure keeps single-measure width, and note cells are transparent with only the glyph masked. One new e2e spec, `tablature-editor.spec.ts:152`, fails, and the cause is the spec, not the fix. It asserts a transparent cell background on a cell that is still selected, and a selected cell is highlighted by design. The result is `partial` only because that new spec is red. Everything else passes.

## Checks Performed

| Check | Command / Action | Result | Notes |
|-------|------------------|--------|-------|
| Reproduction (post-fix) | `npm --prefix e2e run test:only -- tablature-editor` (specs `:129` lone measure, `:152` string visible) | pass | The lone-measure geometry spec passes (cell (1,33) has the same x and width as (1,1); the lone row ends before a full row). For the string line, positions 1-3 of `:152` pass (cell `rgba(0,0,0,0)`, `.tab-fret` opaque). Position 4 trips only on the selected cell (see Output Excerpts). The failure is in the spec, so the symptom is not reproducing. |
| New / updated tests | `npm --prefix e2e run test:only -- tablature-editor`; `npm --prefix assets test` | fail | The two new vitest specs pass (85 files, 1954 tests). The new e2e `:129` passes. The new e2e `:152` fails because of a spec defect, not a fix defect. Needs a spec fix in the next `fix` step. |
| Regression suite | `test:only -- tablature-a11y`; `test:only -- "tablature-(practice\|techniques\|variations\|warnings)"`; `test:only -- tablature-editor` | pass | a11y 7/7 (axe at 320 and 1440 px). practice/techniques/variations/warnings 47/47. The other 9 specs in `tablature-editor` pass, including the timing spec `:168` (rerun once, it passed). The full suite was not run, as the operator guidance requires. |
| Lint / type-check | `npm --prefix assets run typecheck` | pass | `tsc --noEmit` is clean. `mix precommit` was not run (the previous session's mix suites passed). |

## Output Excerpts

```
tablature-editor: 9 passed, 1 failed
✘ tablature-editor.spec.ts:152 the string stays visible between notes: only the fret glyph is masked (#114)
  Locator:  locator('#tab-cell-3-4')
  Expected: "rgba(0, 0, 0, 0)"
  Received: "rgb(224, 225, 236)"
  <button id="tab-cell-3-4" aria-pressed="true" class="tab-cell tab-cell--note" ...>
✓ :168 a keystroke reaches the screen in under 100 ms (1.9s)
tablature-a11y: 7 passed (41.2s)
tablature variants/practice/techniques/warnings: 47 passed (1.6m)
vitest: Test Files 85 passed, Tests 1954 passed
```

## Failure analysis (`tablature-editor.spec.ts:152`)

- The spec types `1 2 3 4` on string 3 with `selectCell` + `keyboard.type`. After the last keystroke, `#tab-cell-3-4` is still the selected cell (`aria-pressed="true"`).
- `assets/css/app.css` sets `.tab-cell[aria-pressed="true"] { background: var(--fm-color-bg-selected); }` (`rgb(224, 225, 236)` here), plus an inset accent outline. That rule already existed. The fix only added `--tab-glyph-bg`, so the glyph mask follows the same colour.
- The fix and the assessment both intend this. The assessment says the mask "must follow these states" for hover and selection, and the string being covered under the one selected cell is the existing selection highlight. The reported bug is about unselected notes on adjacent positions.
- The loop checks positions 1, 2 and 3 first, and they pass. Only position 4, the still-selected cell, fails.
- **Verdict**: the spec is wrong, the fix is right. The spec should either clear the selection before asserting (for example by selecting an empty cell elsewhere) or assert only the unselected note cells. I did not edit the test, as instructed.
- **Timing spec `:168`**: it failed once with 142 ms in the previous session and passed in this run (rerun once). Treat it as load-dependent noise (4 workers), not related to the fix.

## Residual Risks

- A selected note cell hides the string under its whole width. This is existing behaviour, accepted as selection feedback, and the hover/selected highlight is by design.
- Not checked visually (carried over from `fix.md`): dark theme, `forced-colors`, 320 px session width. No e2e covers the hover/selected state of the glyph mask.
- The gradient CSS hardcodes `/ 2`, which equals `MEASURES_PER_LINE`. Change both together if that constant moves.
- The full Playwright suite and `mix precommit` were not run in this session.

## Recommendation

Fix is sound; do not reopen the assessment. Fix the new spec `e2e/tests/tablature-editor.spec.ts:152` so it does not assert a transparent background on the selected cell. For example, click an empty cell after typing, or loop over positions 1-3 only. Then rerun `npm --prefix e2e run test:only -- tablature-editor` and close the bug. Until the spec is fixed, the result stays `partial` because a new e2e spec is red.
