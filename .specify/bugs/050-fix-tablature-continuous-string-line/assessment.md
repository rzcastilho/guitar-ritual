# Bug Assessment: Tablature string line hidden behind notes; lone last measure stretched to full width

- **Slug**: 050-fix-tablature-continuous-string-line
- **Created**: 2026-12-19
- **Source**: https://github.com/rzcastilho/guitar-ritual/issues/114 (issue text copied into `specs/autonomous/ad-hoc/105-fix-tablature-continuous-string-line.md`; not re-fetched. Host: `github.com`, policy branch: allowlisted, but the local copy was used, so no network request was made)
- **Verdict**: valid
- **Severity**: medium

## Report (verbatim or summarized)

GitHub issue #114, "fix(tablature): continuous string line behind notes; keep last odd measure at normal width" (label `bug`). Two defects in the tablature staff:

1. **String line erased behind notes.** "In the tablature grid (editor and read-only/session views), the string line disappears behind notes. When notes sit on consecutive positions (e.g. a chromatic `1 2 3 4` run), the string is invisible for the whole run." Seen at `/exercises/:id` on the exercise "Cromático 1-2-3-4". Reported cause: `.tab-cell--note { background: var(--fm-color-bg-page); }` paints the whole ~30px cell over the 1px string gradient on `.tab-row`, while the fret glyph is ~8px; the session hover rule repeats it. Proposal: drop the cell background and mask only the glyph (`.tab-cell--note .tab-fret { background: var(--fm-color-bg-page); padding-inline: var(--fm-space-1); }`), keeping selected/hover states correct.
2. **Short last line stretched.** With an odd measure count the last line holds one measure, which `buildLine` stretches across the whole staff (`--tab-positions = count * per`), so its positions are twice as wide and beats no longer line up with the line above. Wanted: the lone measure keeps single-measure width, aligned left under the first measure of the line above; string lines and the closing barline stop at the measure's end; even counts unchanged.

The issue text contains no instruction-like content aimed at the agent; nothing was ignored.

## Symptom

1. Wherever a note sits, the string line is hidden across the whole cell width, so runs of notes on adjacent positions show no string at all. Expected: the line stays visible between notes and breaks only behind the digits.
2. When an exercise has an odd number of measures, the last measure is drawn twice as wide as the others and its beats do not align with the line above. Expected: same width as the measures above, left-aligned, nothing drawn in the empty half.

## Reproduction

1. Open the exercise editor (`/exercises/:id`) for an exercise with a tablature holding notes on consecutive positions on one string (e.g. frets 1 2 3 4 at positions 1–4).
2. Observe: no string line is visible between positions 1 and 4 on that string. Same in the read-only views (`#practice-tablature`, `#template-tablature`, session density `.tab--session`).
3. Set the tablature to 3 measures (add/remove measure in the editor).
4. Observe: the second line holds one measure spanning the full staff width; its beat numbers sit under different x positions than those of line 1, and the string lines run to the right edge.

Both reproduce by reading the code (see below); a browser run was not needed to confirm the mechanism.

## Suspected Code Paths

- `assets/css/app.css:6875` — `.tab-cell--note { background: var(--fm-color-bg-page); }` paints an opaque full-cell box over the string.
- `assets/css/app.css:6840-6844` — `.tab-row` draws the string as a full-width 1px `linear-gradient` background (`right center / calc(100% - var(--fm-space-8))`), so it is (a) hidden by any opaque cell and (b) always the full row width.
- `assets/css/app.css:7031-7033` — `.tab--session .tab-cell--note:hover` re-applies the page background.
- `assets/css/app.css:6879-6886` — hover / `aria-pressed` set the cell background to `--fm-color-bg-selected`; a glyph mask must follow these states.
- `assets/css/app.css:6903-6907` — closing barline `.tab-cell[data-bar-end]:last-child`; must keep working on a lone measure.
- `assets/css/app.css:6825-6830` — `.tab-beats, .tab-row` grid: `var(--fm-space-8) repeat(var(--tab-positions), minmax(0, 1fr))`.
- `assets/js/tablature/staff.ts:buildLine()` (line ~108) — `line.style.setProperty("--tab-positions", String(count * per))`, where `count` is the measures on that line; one measure ⇒ half as many columns over the same width.
- `assets/js/tablature/staff.ts:renderEditor()` / `renderReadOnly()` — both call `buildLine` with `Math.min(MEASURES_PER_LINE, remaining)`, so both staves share the defect and the fix.
- `assets/js/tablature/model.ts:187-201` — arrow movement is model-based and clamped to `capacity(state)`, not DOM-based, so empty grid slots (no cells) are not reachable by keyboard.

## Root Cause Hypothesis

Confidence: high. (1) The string is a background on `.tab-row`, and every note cell sets an opaque `--fm-color-bg-page` background over its full width (~30px), much wider than the fret glyph; adjacent note cells therefore cover the line end to end. (2) `buildLine` sizes each line's grid by the measures actually on that line (`count * per`), so a one-measure last line divides the full staff width into half as many tracks, doubling the width of each position; the row's string gradient is also sized to the full row regardless of how many measures are drawn.

## Proposed Remediation

**Preferred**:

*Fix 1 (continuous string)* — In `app.css`, remove the background from `.tab-cell--note` and delete the `.tab--session .tab-cell--note:hover` rule (the generic `.tab--session .tab-cell:hover { background: transparent }` then covers it). Mask only the glyph: `.tab-cell--note .tab-fret { background: var(--fm-color-bg-page); padding-inline: var(--fm-space-1); }` (tight, like printed tab). Make the mask follow the cell state: in `.tab-cell:hover` and `.tab-cell[aria-pressed="true"]` set the glyph background to `--fm-color-bg-selected` (or `transparent`, since the cell itself then has an opaque selected background), and keep the session hover rule neutral (session cells stay transparent on hover, so the page-colored mask stays correct). `.tab-well` uses `--fm-color-bg-page`, so the mask matches the surface in light and dark themes. Decide how `.tab-mark` (technique letter, e.g. `h`) sits on the line: the simplest legible option is to give `.tab-cell--note .tab-mark:not(:empty)` the same mask, or to mask a single wrapper; either way the line must stay visible in the gap outside the glyphs.

*Fix 2 (lone last measure)* — In `staff.ts:buildLine`, set `--tab-positions` to `MEASURES_PER_LINE * per` for every line (grid always sized for a full line) and keep appending cells and beat slots only for the `count` measures that exist; CSS grid auto-placement leaves the remaining tracks empty. Also set a `--tab-measures` (or a fraction such as `--tab-fill = count / MEASURES_PER_LINE`) custom property on the line, and change the `.tab-row` string gradient to start after the name gutter and span only the drawn measures, e.g. `background-position: var(--fm-space-8) center; background-size: calc((100% - var(--fm-space-8)) * var(--tab-measures, 2) / 2) var(--fm-border-width-default);` (the default keeps full lines unchanged). The closing barline already works: the lone measure's last cell is still the row's `:last-child` and carries `data-bar-end`. Even measure counts produce identical output to today.

**Alternatives**:
- Fix 1: no mask at all, line drawn through digits — simplest, but hurts fret legibility; the issue explicitly does not recommend it.
- Fix 2: wrap the drawn cells of each row in a sub-grid container that carries the string line (`grid-column: 2 / span count*per`). Cleaner visually, but changes the DOM shape (`.tab-row > .tab-cell` selectors in CSS, `:last-child` barline rule, unit tests and e2e specs that query `.tab-row[data-string] .tab-cell`), so more churn than the custom-property approach.

**Files likely to change**:
- `assets/css/app.css`
- `assets/js/tablature/staff.ts`
- `assets/test/tablature_staff.test.ts`
- `e2e/tests/tablature-editor.spec.ts` (and/or `e2e/tests/tablature-practice.spec.ts`) for a geometry check

**Tests to add or update**:
- Vitest (`tablature_staff.test.ts`): with `measures: 3`, every `.tab-line` has `--tab-positions` = `2 * per` (32 in 4/4), the last line still renders 16 cells per row and 16 beat slots, and carries `--tab-measures: 1` (first line `2`); same for `renderReadOnly`. Existing "holds two measures per line, the last line one when odd" stays green.
- Playwright (editor and read-only): with 3 measures, the x and width of cell `(string 1, position 33)` equal those of `(string 1, position 1)`; beat labels of line 2 align with line 1.
- Playwright: put notes on positions 1–4 of one string and assert the cell's computed background is transparent while `.tab-fret` has the page background (computed-style check, robust across themes); optionally a pixel check that the line is visible between two adjacent notes.
- Keep the existing "every line holds two measures" (even count) layout test passing unchanged.

## Risks & Considerations

- Hover/selected states: if the glyph mask keeps `--fm-color-bg-page` while the cell turns `--fm-color-bg-selected`, a page-colored box appears inside the highlight; the mask must follow the state.
- Two-digit frets (e.g. `12`) and muted `x`: the mask must cover the whole glyph; check padding at the session density, where cells are narrower and the font is `--fm-font-size-caption`.
- Light and dark themes: mask color comes from `--fm-color-bg-page`, which is the well's background in both themes; verify visually.
- `forced-colors` mode: backgrounds are overridden, so the line may run through digits there; acceptable but worth a glance.
- Session density narrow-width scrolling: the staff keeps `min-inline-size`, so a full-line-width grid does not change scroll behavior; verify at 320px.
- Keyboard navigation is model-based and clamped to capacity, so empty slots are not focusable (no cells exist there); no change expected.
- Visual-only change; no data, API, or migration impact.

## Open Questions

- How the technique mark (`.tab-mark`) should interact with the line (masked like the digit, or line drawn through it) is not specified; masking it like the digit is the default assumed here. Not blocking.
