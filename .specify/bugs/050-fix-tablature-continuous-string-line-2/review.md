# Bug Review: Tablature string line hidden behind notes; lone last measure stretched

- **Slug**: 050-fix-tablature-continuous-string-line-2
- **Decision**: approve

## Reasons

- **Root cause is supported by the cited code.**
  - Fix 1: `assets/css/app.css` `.tab-row` draws the string as a 1px `linear-gradient` row background. `.tab-cell--note { background: var(--fm-color-bg-page); }` paints an opaque box the full width of the cell, so adjacent note cells hide the line end to end. `.tab--session .tab-cell--note:hover` repeats the same background. `.tab-cell:hover` and `.tab-cell[aria-pressed="true"]` set `--fm-color-bg-selected`, as the assessment says.
  - Fix 2: `assets/js/tablature/staff.ts` `buildLine` sets `--tab-positions` to `count * per`, where `count` is the number of measures on that line. `renderEditor` and `renderReadOnly` both pass `Math.min(MEASURES_PER_LINE, remaining)`, so a lone last measure gets half as many grid tracks spread over the full width. The `.tab-row` gradient is sized to the full row, whatever the number of measures drawn.
  - The explanation of attempt 1's failure also matches the code. `selectCell` in `e2e/support/tablature.ts` clicks the cell, so the pointer stays over it. `patchSelection` keeps `aria-pressed` on the model's selection, so the last typed cell stays highlighted.
- **The remediation stays within the report.** It covers the two changes the issue asks for and nothing else:
  - mask only the glyph, and make the mask follow the selected and hover colours;
  - size every line's grid for a full line, with the string gradient limited to the measures drawn.
  - Alternatives that go further (drawing the string inside selected cells, a wrapper container) are named as out of scope or as more churn, and are not chosen.
  - The issue says the selected and hover states keep their look, so it is correct that they stay opaque.
- **No existing test is weakened or removed.** The existing odd-count Vitest only checks the cell counts per row (32 and 16), and the fix keeps both. No existing test asserts on `--tab-positions`. The plan adds new Vitest and Playwright assertions. The new continuous-string spec is corrected so that it does not assert on a selected or hovered cell, and it adds a guard that none of the checked cells is `aria-pressed`. That fixes the test-design flaw that made attempt 1 fail.
- **Note for the fix step:** keep the comment that ties the gradient's `/ 2` to `MEASURES_PER_LINE`, as the assessment proposes. Also check that the closing barline `[data-bar-end]:last-child` still draws on the lone measure: its last cell remains the row's last child, because no cells are created for the empty slots.
