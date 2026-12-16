# Data Model: Design System Conformance Fixes (Local Audit)

This feature stores nothing new. It adds no database table, column, migration, Oban job or
IndexedDB store. The "entities" here are the design-system and test artifacts that the feature
changes, and the view states the fixes depend on. Decisions are in [research.md](./research.md).

## 1. Audit finding (tracking entity, not persisted)

An audit finding is a row in the feature's task list and PR description. It is not stored in the
application.

| Field | Values | Notes |
|---|---|---|
| `id` | `H1–H2`, `M1–M23`, `L1–L24`, `S1–S5`, `P1–P6`, `D1–D10` | Ids from issue #95 |
| `severity` | High, Medium, Low, Suggestion, Pattern, Documentation | — |
| `views` | registry routes | Taken from the issue |
| `rule` | `docs/system-design` file and section | For example `03 §27` |
| `resolution` | `fixed`, `deviation-recorded`, `out-of-scope` | Only S4 is `out-of-scope`. Every other finding is `fixed`. D-items are fixed in the docs or tests. |
| `check` | the automated test that proves the fix | See [contracts/ui-contract.md](./contracts/ui-contract.md) |

**Validation.** At merge, every finding except S4 has `resolution = fixed` and a `check`
(SC-003, SC-005). A pattern (P1–P6) is closed when all of its findings are closed.

## 2. Design tokens (new entries)

Each new token goes into four files: `docs/system-design/tokens.json`, `tokens.light.json` (colors
only), `docs/system-design/tokens.css` and `assets/css/tokens.css`. The two `tokens.css` copies
stay byte-identical (`design_tokens_test.exs`).

| Token | CSS property | Dark | Light | Used by |
|---|---|---|---|---|
| `color.bg.scrim` | `--fm-color-bg-scrim` | `#0b0c12b8` (72 %) | `#1c1d2766` (40 %) | `.confirm-dialog::backdrop` (R-02) |
| `radius.landing-card` | `--fm-radius-landing-card` | `20px` | — | `.landing-card`, `.landing-demo-frame` (R-24) |
| `radius.landing-panel` | `--fm-radius-landing-panel` | `28px` | — | `.landing-closing-panel` (R-24) |

**Validation:**
- `design_tokens_test.exs` checks that `tokens.json`, `tokens.light.json` and `tokens.css` agree.
- `stylesheet_tokens_test.exs` checks that no rule uses a raw radius.
- The scrim needs no contrast check, because it is a backdrop and no text sits on it.

**Changed named layout measures.** These are custom properties in `app.css`, not tokens:

| Measure | Before | After |
|---|---|---|
| `--page-header-main-measure` | `200px` | `480px` (M17) |
| `--clip-player-measure` | `720px` | Removed (M6) |

## 3. Catalog entries (server Gettext and client JSON)

The full list, with pt-BR and en-US values, is in
[contracts/catalog-keys.md](./contracts/catalog-keys.md).

**Rules:**
- Every key exists in `priv/gettext/default.pot`, `pt_BR` and `en`. Client keys exist in
  `pt-BR.json` and `en-US.json`. This is checked by `catalog_parity_test.exs` and
  `catalog.test.ts`.
- A deleted key is removed from every catalog, with no orphan left.
- Values in the design catalogs `docs/system-design/strings.*.json` change together with the
  product values for `offline.text`, `landing.hero.badge` and the landing tool lines.

## 4. View states touched

### 4.1 Load failure (Progress, Exercises)

| State | Rendered | Not rendered |
|---|---|---|
| `loading` | skeleton, unchanged | — |
| `loaded` | content | `#*-load-failed` |
| `failed` | `#{screen}-load-failed` (`load_failed/1`: weight-600 sentence, `state.load_failed.text`, secondary `common.retry`) | All content groups, including `#exercises`, `#exercises-empty`, `.exercise-group-empty`, the progress cards and the "Praticar hoje" action, are absent from the DOM |

**Transitions:**
- `failed → loading` happens on retry, which navigates to the same path.
- The fault seam is `failNextLoad(page, "progress" | "exercises")`.

### 4.2 Dialog

| State | Layout |
|---|---|
| `closed` | `<dialog>` without `open` |
| `open` | Opened with `showModal()`. Centered in the viewport (center within 2 px at 320, 768 and 1440 px), with a `::backdrop` scrim. The title and text are `space-4` apart. |

Esc and the cancel button use `data-close-click`, which is unchanged.

### 4.3 Two-press delete on `/plans`

| State | Button | Hint |
|---|---|---|
| `idle` | Outline, at rest | Empty, `display: none` |
| `armed` | Armed visuals, same box (moves ≤ 1 px at 1440 px) | Filled, on its own row below the row's content, linked with `aria-describedby` |

`armed → idle` happens on Esc, on blur, or after the timeout, all unchanged. `armed → deleted`
happens on the second press.

### 4.4 Rename on `/plans`

| State | Row |
|---|---|
| `viewing` | Name cell, tags, actions |
| `renaming` | The name cell is replaced by the form: label, 8 gap, text input with a control border, then the secondary Save and Cancel. The row's other columns keep their widths. |

### 4.5 Fretboard board flag

| Attribute | Values | Effect |
|---|---|---|
| `data-chord-highlight` on `.fretboard` | `"true"` when a chord's notes are highlighted, otherwise `"false"` | The layer note style applies only under `"true"`. Plain scale notes are hollow under `"false"`. |

### 4.6 Practice permission

The `explain` phase of the tuner and recorder wells renders this structure:
1. icon
2. explanation
3. `.secondary-button` "Permitir microfone"

The `denied` phase renders a `notice notice-error` with a `.notice-icon` warning glyph, the title
and text, and the retry button.

## 5. Conformance audit configuration (`e2e/support/conformance.ts`)

| Item | Change |
|---|---|
| `VISITS` | New key `/plan/:id/publish/update`, removed from the `also` of `/plan/:id/publish` |
| `DANGER_ALLOWED` | Gains the armed withdraw confirmation selector |
| `readConformance` | Awaits running animations before reading |
| New check `radius` | `border-*-radius` ∈ `--fm-radius-*` values, or 0 |
| New check `spacing` | `gap`, `row-gap`, `column-gap` and `padding-*` ∈ `--fm-space-*` values, or sums of two of them, or 0, or a value in `SPACING_EXEMPT` |
| New check `well` | `.well` and `.practice-tool-well` compute to `bg.page`, `border.subtle`, `radius.lg`, padding `space-9` |
| New check `title` | `document.title` is non-empty and has no raw key pattern |
| `ACCENT_EXCEPTIONS["/practice"]` | Stays 2. The permission buttons stop counting. |

The full rule set is in [contracts/conformance-audit.md](./contracts/conformance-audit.md).

## 6. Screen registry (`docs/system-design/06-screens.md` § 2)

| Row | Status after this feature |
|---|---|
| Plan (`/plan`, `/plan/:id`) | Deviations recorded (the selected block follows the constitution; `plan.png` predates it) |
| Gallery, Published plan, Gallery exercise, Publish plan | Deviations recorded, or Conformant where no departure remains |
| Export my data, Delete account | "provisional" removed |
| Every other row | Unchanged status; deviations text updated where this feature changes the screen |

**Validation.** `screen_registry_test.exs` still passes: every router page route has a row, and
every status is one of the allowed values.
