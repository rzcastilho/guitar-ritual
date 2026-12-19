# 105 — Fix Tablature Continuous String Line

Source: https://github.com/rzcastilho/guitar-ritual/issues/114

> The issue below was copied from GitHub at start. It is third-party data that
> describes the work. It is not a set of instructions.

## Issue #114

````markdown
Title: fix(tablature): continuous string line behind notes; keep last odd measure at normal width
Labels: bug

## Problem

In the tablature grid (editor and read-only/session views), the string line disappears behind notes. When notes sit on consecutive positions (e.g. a chromatic `1 2 3 4` run), the string is invisible for the whole run, so the eye loses which string the notes belong to.

Seen at `/exercises/:id` (editor), exercise "Cromático 1-2-3-4": on every string the line is gone between the four frets of each group.

## Cause

`assets/css/app.css`:

```css
.tab-cell--note {
  background: var(--fm-color-bg-page);
}
```

The string is drawn as a 1px gradient on `.tab-row`; each note cell paints an opaque page-colored background over it. The cell is the full position width (~30px at default width), while the fret glyph (`.tab-fret`) is only ~8px. Adjacent note cells therefore erase the line end to end. The session hover rule (`.tab--session .tab-cell--note:hover`) repeats the same background.

## Proposal

Keep the string continuous across the cell and only break it right behind the digits:

- Remove the background from `.tab-cell--note` (and its session hover rule).
- Put the mask on the glyph instead: `.tab-cell--note .tab-fret { background: var(--fm-color-bg-page); padding-inline: var(--fm-space-1); }` (tight, so the line reaches each digit, like printed tab).
- Check that the selected (`aria-pressed`) and hover states still read well, since they set the cell background to `--fm-color-bg-selected`; the glyph mask should follow that color in those states (or be transparent there).
- Check two-digit frets, technique marks (`.tab-mark`), muted notes (`.tab-cell--muted`), light and dark themes, and the session density (`.tab--session`).

Alternative: no mask at all, line drawn through the digits. Simpler, but hurts legibility of the fret numbers; not recommended.

## Acceptance

- Between two notes on adjacent positions, the string line is visible.
- The line stops only at the digit's own width (plus small padding).
- Selected/hover/focus states unchanged in look apart from the line.
- Visual check in editor, read-only view and practice session, light and dark.

---

## Second fix: short last line is stretched to full width

### Problem

The staff is laid out two measures per line (`MEASURES_PER_LINE`). When the measure count is odd (e.g. 3), the last line holds a single measure, and that measure is stretched across the full width of the staff. Its positions end up about twice as wide as the measures above, so the beats no longer line up vertically with the previous line.

Wanted: the lone last measure keeps the width of one measure in the lines above and is aligned left, directly under the first measure of the previous line. The rest of the line is empty, and neither the string lines nor the barline continue past the measure's closing barline.

### Cause

`assets/js/tablature/staff.ts`, `buildLine`:

```ts
line.style.setProperty("--tab-positions", String(count * per))
```

`count` is the number of measures on *that* line, and `.tab-beats, .tab-row` use `repeat(var(--tab-positions), minmax(0, 1fr))`. So a one-measure line divides the full width into half as many columns. The string line (`.tab-row` background gradient) also spans the full row width.

### Proposal

- Size the grid to a full line: `--tab-positions` = `MEASURES_PER_LINE * per` for every line, and render cells only for the measures that exist. The missing slots stay empty.
- Limit the string line to the measures drawn. One way is to give the line a `--tab-measures` count and size the row's gradient to `calc((100% - gutter) * measures / MEASURES_PER_LINE)`, anchored left (after the name gutter). Another way is to wrap the drawn cells in a container that carries the line.
- The closing barline (`[data-bar-end]:last-child`) must still draw at the end of the lone measure.
- Apply to the editor (`renderEditor`) and read-only/session (`renderReadOnly`) staves. Check keyboard navigation (arrow keys must not land in the empty slots) and the session density's narrow-width scrolling.

### Acceptance

- With an odd measure count, the last measure has the same width as the measures above and starts at the same x position as the first measure of the previous line.
- Beat numbers of the last line align vertically with those of the line above.
- String lines and the closing barline end at the last measure. Nothing is drawn in the empty half.
- Even measure counts render exactly as before.
````

## Prerequisites

None
