# Contract: UI (DOM ids, hooks, events, strings)

**Feature**: 041-add-chord-diagrams-and-move

Tests (LiveView, Vitest, Playwright) select by these ids. Rules come from 03 §27–29 and the spec
clarifications C-1 to C-19.

## 1. Exercise editor (`/exercises/new`, `/exercises/:id`)

**Section order** inside `#exercise-form`:
1. `#exercise-info`
2. clips
3. audio
4. `#exercise-tablature`
5. **`#exercise-chords`** (new)
6. `#exercise-fretboard`

The sticky actions and the summary follow, as today.

**Server-rendered shell** (`chord_section/1`):

| Id | Element | Content |
|---|---|---|
| `#exercise-chords` | `section` with `aria-labelledby="chords-heading"` | |
| `#chords-heading` | h2 | `editor.chords.title` |
| `#chords-intro` | p | `editor.chords.intro` |
| `#chord-editor` | div, `phx-hook="ChordEditor"`, `phx-update="ignore"`, `data-initial` (JSON list) | client-owned |
| `#exercise_chords` | `input type=hidden name="exercise[chords]"` | inside `#chord-editor`, written by the hook |

**Client-rendered inside `#chord-editor`**:

| Id | Element | Notes |
|---|---|---|
| `#chord-draw` | well (max width 420) | the left part; stacks above the list when narrow |
| `#chord-draft-heading` | h3 | `editor.chords.new` or `editor.chords.editing` `{name}` |
| `#chord-presets` | group labelled `editor.chords.presets` | |
| `#chord-preset-{C,G,D,Am,Em,F,Bm}` | outline chip buttons | names are not translated |
| `#chord-name` | `input type=text maxlength=30` with label `editor.chords.name`, placeholder `editor.chords.namePlaceholder` | |
| `#chord-fret` | stepper well labelled `editor.chords.baseFret` | |
| `#chord-fret-down` / `#chord-fret-up` | 44-point round buttons | disabled at 1 / 15 |
| `#chord-fret-value` | value | |
| `#chord-help` | p | `editor.chords.help` |
| `#chord-box` | interactive box (editor size, fluid ≤ 300, 44 rows) | caption `editor.chords.caption.first` / `.from`, plus `editor.chords.caption.orientation` |
| `#chord-marker-{6..1}` | button, `aria-pressed` (true when muted) | name `editor.chords.string.{open,muted,fretted}` |
| `#chord-cell-{string}-{row}` | button, `aria-pressed` | name `editor.chords.cell` / `editor.chords.cell.marked`, using the real fret; the ringed cell has a 2-point accent ring |
| `#chord-fingers` | group labelled `editor.chords.finger` `{string}`; `aria-describedby="chord-finger-hint"` when disabled | |
| `#chord-finger-none`, `#chord-finger-{1..4}` | chips, `aria-pressed` | disabled when no fretted note is ringed |
| `#chord-finger-hint` | p | `editor.chords.finger.hint`, visible only when disabled |
| `#chord-barre` | toggle chip, `aria-pressed` | `editor.chords.barre` |
| `#chord-barre-fret` | segmented group labelled `editor.chords.barre.fret` | items `#chord-barre-fret-{1..5}` labelled by real fret; pressed buttons |
| `#chord-barre-from` | segmented group labelled `editor.chords.barre.from` | items `#chord-barre-from-{6..2}` labelled by ordinal; pressed buttons |
| `#chord-error` | p, `role="alert"` | one message: `editor.chords.error.name` or `editor.chords.error.empty` |
| `#chord-add` | secondary button | `editor.chords.add` or `editor.chords.save`; disabled with 12 chords and not editing |
| `#chord-limit` | p | `editor.chords.limit`, shown only when Add is disabled by the limit |
| `#chord-reset` | outline button | `editor.chords.clear` or `editor.chords.cancelEdit` |
| `#chord-list` | `section` labelled by h3 `#chord-list-heading` (`editor.chords.list`) | |
| `#chord-list-empty` | p | `editor.chords.list.empty` (`text.tertiary`) |
| `#chord-card-{i}` | well, 200 wide, small box | the selected state when `i` is being edited: `--fm-color-bg-selected` background and `--fm-color-accent-default` border (Principle VIII) |
| `#chord-card-{i}-before` / `-after` | 44-point round buttons | `editor.chords.moveBefore` / `moveAfter` `{name}`; disabled at the ends (40 % opacity) |
| `#chord-card-{i}-edit` / `-remove` | buttons | "Edit" uses the existing editor edit key; remove uses `editor.chords.remove` `{name}` |

**Events**:

| Event | Direction | Payload |
|---|---|---|
| `fm:chords-change` | hook → `ExerciseEditor` (bubbling DOM event) | `detail: {draftTouched: boolean}` |
| `chords:stored` | server → hook (`push_event`) | `%{value: json_list_string}` |

**Summary card** (`#exercise-summary`):
- New row `#summary-chords` with label `editor.summary.chords` and state cell
  `#summary-chords-state`.
- The state cell shows `editor.summary.chords.count` (plural) or `editor.summary.chords.none`.
- `exercise_editor.ts` `updateSummary` keeps it live.
- The row order is clips, audio, tablature, chords, fretboard.
- The summary note uses the reworded `editor.summary.note`.

**Fretboard section**: `#fretboard-hint` text is the reworded intro (`fretboard.hint`).

## 2. Read-only template and gallery material (`material_view/1`)

`#template-material-chords`: a heading plus a host with `phx-hook="MaterialView"`,
`data-chords`, and `phx-update="ignore"`. The `MaterialView` hook draws the chord row at the
session size. It is placed after `#template-material-tablature` and before
`#template-material-fretboard`.

## 3. Practice session (`/practice`)

**Main column order**: timer, tools card, material card, tempo log (03 §27).

**Tools card**:

| Id | Notes |
|---|---|
| `#practice-tools` | card; h2 `practice.tools.heading`; note `practice.tools.note` |
| `#practice-tool-wells` | wrapping row, gap 16 |
| `#practice-tool-metronome` (later `-tuner`, `-recorder`) | well, base 300, max 520, h3 tool name `practice.tool.{tool}` |
| `#practice-tools-none` | one sentence when the block has no built tool on (kept) |

The tools card has no tab ids at all (`#practice-tool-tabs`, `#practice-tool-tab-*` and
`#practice-tool-panel-*` are removed). It never shows a fretboard well.

**Material card** (`#practice-material`), in DOM order:

| Block | Heading | Host |
|---|---|---|
| tablature | `#practice-material-tablature-heading` | `#practice-tablature-host` |
| chords | `#practice-material-chords-heading` (`practice.material.chords`) | `#practice-chords` (well), boxes `.chord-box--session` each `role="img"` |
| fretboard | `#practice-material-fretboard-heading` (`practice.material.fretboard`) | `#practice-fretboard-host` containing the existing `#practice-fretboard`, `#practice-fretboard-name`, `#practice-fretboard-legend` |
| clips | existing | existing |
| audio | existing | existing |

A block is absent when its kind is absent. `#practice-fretboard-empty` and
`#practice-fretboard-edit` no longer exist.

## 4. Plan block editor (`/plan/:id`)

- `#block-tools` renders exactly one chip, `#block-metronome`.
- `#block-fretboard` does not exist.
- The `set_tool` op for any other value is refused server-side.

## 5. Exercise list (`/exercises`) and published plan

- The `.exercise-row-col-material` text comes from `material_text/1` and includes "3 chords"
  (localized).
- The gallery published plan rows (`gallery_components.ex:426,835`) use the same function.

## 6. Layout and accessibility checks (Playwright)

| Check | Where |
|---|---|
| no horizontal overflow at 320 | `/exercises/new` with 12 chords and a 30-character name; `/practice` with chords + fretboard + tools |
| 44-point targets | every `#chord-marker-*`, `#chord-cell-*`, chip, stepper and move button; at 320 too |
| keyboard-only authoring | Tab through presets → name → stepper → markers → cells → fingers → barre → Add; Enter/Space presses |
| one `role=img` per read-only box with full label | session, list cards, template view |
| tools wells | `#practice-tool-metronome` width 300–520 at 1440 |
| conformance audit (`e2e/support/conformance.ts`) | `/exercises/new` (chords listed, editing, limit), `/practice` (chords + fretboard material), `/plan/:id` (one chip), both themes, 1440 and 320 |

## 7. Strings: design key → app key

| Design key (`docs/system-design/strings.*.json`) | App key | Catalog |
|---|---|---|
| `editor.chords.*` (34 keys) | same | client locales |
| `editor.chords.limit` (new, C-8: "Up to 12 chords per exercise."; Portuguese copy in the catalogs) | same | client locales + design strings files |
| `chord.alt`, `chord.alt.string.{muted,open,fretted,finger}`, `chord.alt.barre` | same | client locales |
| `editor.chords.title`, `editor.chords.intro` | same | gettext (the section shell is server-rendered) |
| `editor.summary.chords`, `.count`, `.none` | same | gettext (row label) + client (live state) |
| `editor.summary.note` (reworded) | same | gettext |
| `editor.fretboard.intro` (reworded) | `fretboard.hint` | gettext |
| `exercises.material.chords` | `exercise.material.part.chords.one/other` | gettext + client (`materialParts`) |
| `session.material.chords` | `practice.material.chords` | client |
| `session.material.fretboard` | `practice.material.fretboard` | client |
| — (server errors) | `chords.error.invalid`, `chords.error.limit` | gettext `errors` domain |
| removed | `practice.tool.fretboard_scales`, `plan.block.fretboard`; `fretboard.empty`, `fretboard.edit_link` if no caller remains | both |

Client catalog keys are lower snake case (`catalog.test.ts`), so the camelCase design keys become `editor.chords.name_placeholder`, `base_fret`, `cancel_edit`, `move_before` and `move_after`; the design strings files keep the camelCase originals.

`{string}` placeholders are filled with `format.ordinal` ("6ª", "6th"). `{fret}` is always the
real fret (`starting_fret + row − 1`).
