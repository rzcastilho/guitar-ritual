# Contract: practice `load` / `load_day` reply addition

Every element of `blocks` in the `PracticeLive` `load` and `load_day` replies gains one key:

```json
"tablature": null
```

or

```json
"tablature": {
  "tuning": "drop_d",
  "signature": "3/4",
  "measures": 2,
  "notes": [[1, 5, 7, "h"], [6, 1, "x", null]]
}
```

- `null` when the exercise has no stored notes. The client then shows no tablature (FR-013,
  SC-005).
- Notes use the same compact form as editor-form.md § 1.
- A missing key, which can happen when an older server sends the reply during a deploy, is
  treated as `null` by `toPracticeBlock`.

## Client mapping

- `session.ts`: `ServerBlock.tablature?: ServerTablature | null` becomes
  `PracticeBlock.tablature: Tablature | null`.
- `material.ts`: the section is visible when `clips.length > 0 || tablature !== null`.
  - `#practice-tablature` is rendered with `renderReadOnly(tablature, "session")` from
    `tablature/staff.ts`.
  - The clip picker and player are hidden when `clips.length === 0`.
  - The section is rebuilt only when the focused block changes. A re-render with the same block
    leaves it as it is, as it already does for clips.

## Read-only DOM (session density)

```html
<figure id="practice-tablature" class="tab tab--session">
  <figcaption class="tab-meta">3/4 · Drop D</figcaption>
  <div class="tab-well">
    <div class="tab-staff" role="img"
         aria-label="Tablature in 3/4, Drop D tuning, 2 measures, 2 notes">
      <!-- lines, beat labels, string names, cells: all aria-hidden="true" -->
    </div>
  </div>
</figure>
```

- The read-only staff has no buttons, no tabindex and no event listeners. Nothing plays (FR-018).
- The `aria-label` text comes from the client catalog key `tablature.description`, with plurals
  for measures and notes.
