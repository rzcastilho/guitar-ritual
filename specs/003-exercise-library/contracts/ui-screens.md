# Contract: UI screens, DOM ids and catalog keys

Stable DOM ids are the test contract for LiveViewTest (`has_element?/2`) and Playwright. Every
visible string is a Gettext msgid in `priv/gettext` (pt-BR translations in
`pt_BR/LC_MESSAGES/default.po` / `errors.po`); the English meaning below is documentation only.
Both screens render inside `<Layouts.frame current_scope={@current_scope} current_destination={:exercises}>`.

## 1. List — `/exercises` (`ExercisesLive`)

| Element | DOM id / selector | Notes |
|---|---|---|
| Heading | `#exercises-heading` | `exercises.heading` ("Exercises") |
| New exercise | `#new-exercise` | `<a href="/exercises/new?…">` styled as primary button, 44 px; `exercises.new` |
| Filter form | `#exercise-filter-form` | `phx-change="filter"`, `role="search"` |
| Search input | `#exercise-search` | `type="search"`, label `exercises.search.label`, `phx-debounce="200"` |
| Category filter | `#exercise-category-filter` | `<select>`; first option `exercises.filter.all`, then the six category names (text only; a `<select>` option cannot carry a color marker, and the text alone identifies the category) |
| Count | `#exercise-count` | `role="status"`, `aria-live="polite"`; `ngettext("exercises.count.one", "exercises.count.other", total, shown: n)` → "N of M exercises"; hidden when total = 0 |
| List | `#exercises` (`<ul phx-update="stream">`) | One `<li id="exercises-<uuid>">` per item |
| Item link | `#exercises-<uuid> a.exercise-link` | Plain `href` to `/exercises/<id>?q=…&category=…`; accessible name = exercise name |
| Item fields | `.exercise-name`, `.category-badge`, `.exercise-duration`, `.exercise-tempo`, `.exercise-material` | Duration `exercise.duration_minutes` ("%{count} min"); tempo `exercise.tempo_range` ("%{start} → %{target} bpm"); material `exercise.material.instructions_only` |
| Empty library | `#exercises-empty` | Shown only when total = 0: `exercises.empty.title`, `exercises.empty.body`, action `#empty-new-exercise` |
| No results | `#exercises-no-results` | Shown when total > 0 and shown = 0: `exercises.no_results`, actions `#clear-filters` (patch to `/exercises`) and `#no-results-new-exercise` |
| Delete notice | frame flash region | `exercise.deleted` / `exercise.already_deleted` |

Category badge component `<.category_badge category={…}>`: `<span class="category-badge">` with an
`aria-hidden` marker `<span class="category-marker" style="background: var(--color-category-…)">`
and the visible text name. Used in list items, the editor radio group and the summary.

Layout: single column at 320 px; item fields wrap; at ≥ 768 px item fields sit on one row.
Ordering is server-defined (data-model § 4).

## 2. Editor — `/exercises/new`, `/exercises/:id` (`ExerciseEditorLive`)

| Element | DOM id / selector | Notes |
|---|---|---|
| Heading | `#exercise-editor-heading` | `exercise.editor.new_heading` / `exercise.editor.edit_heading` |
| Form | `#exercise-form` | `phx-change="validate"`, `phx-submit="save"`, `novalidate`, `phx-hook="ExerciseEditor"`, `data-baseline` JSON |
| Name | `#exercise_name` | `<.input type="text" maxlength` not set (server message instead); label `exercise.field.name` |
| Category | `#exercise-category` (`<fieldset>` + `<legend>` `exercise.field.category`) | Six radios `#exercise_category_<value>`; exactly one checked; each label = `<.category_badge>` |
| Duration | `#exercise_default_duration_minutes` | `type="number" step="5" min="5" max="120"`; label `exercise.field.duration`; unit suffix `exercise.unit.minutes` |
| Starting tempo | `#exercise_default_start_bpm` | `type="number" step="1" min="40" max="240"`; label `exercise.field.start_bpm` |
| Target tempo | `#exercise_default_target_bpm` | same; label `exercise.field.target_bpm` |
| Instructions | `#exercise_instructions` | `<textarea>`; label `exercise.field.instructions`; hint `exercise.field.instructions_hint` ("Instructions and points of attention") |
| Save | `#save-exercise` | `type="submit"`, `exercise.save`; `phx-disable-with` text `exercise.saving` |
| Back to list | `#back-to-list` | Link to `/exercises?<list query>`; `exercise.back_to_list` (also present after save, per FR-012) |
| Delete | `#delete-exercise` | Only on `:edit`; `exercise.delete` |
| Status region | `#exercise-status` | `role="status"`: `exercise.saved`, plus `exercise.duplicate_name_warning` when applicable |
| Alert region | `#exercise-alert` | `role="alert"`: `exercise.save.failed`, `exercise.stale.body`, `exercise.deleted_elsewhere.body` |
| Deleted-elsewhere actions | `#save-as-new`, `#deleted-elsewhere-back` | `exercise.save_as_new`, `exercise.back_to_list` |
| Summary panel | `#exercise-summary` (`phx-update="ignore"`, `aria-labelledby="exercise-summary-heading"`) | Heading `exercise.summary.heading`; `#summary-category` (badge), `#summary-name` (or `exercise.summary.untitled`), `#summary-duration`, `#summary-tempo`, `#summary-material` (`exercise.material.instructions_only`). Formatting templates and category labels/tokens as `data-*` attributes |

Layout: at ≥ 1024 px a two-column grid (form | summary, summary `position: sticky`); below, the
summary follows the form. Focus order follows DOM order. On a refused save, focus moves to the first
field with `aria-invalid="true"`.

### Dialogs (native `<dialog>`, R-11)

| Dialog | id | Title / body | Buttons (ids) |
|---|---|---|---|
| Unsaved changes | `#unsaved-changes-dialog` | `exercise.unsaved.title` / `exercise.unsaved.body` | `#unsaved-stay` (`exercise.unsaved.stay`, initial focus), `#unsaved-discard` (`exercise.unsaved.discard`) |
| Delete | `#delete-exercise-dialog` | `exercise.delete_confirm.title` / `exercise.delete_confirm.body` with `%{name}` | `#confirm-delete` (`exercise.delete`), `#cancel-delete` (`exercise.cancel`, initial focus) |
| Changed elsewhere | `#stale-exercise-dialog` | `exercise.stale.title` / `exercise.stale.body` | `#stale-reload` (`exercise.stale.reload`), `#stale-overwrite` (`exercise.stale.overwrite`) |

`Esc` equals Stay / Cancel. Closing returns focus to the element that opened the dialog. Buttons
are ≥ 44 × 44 px with the shared focus ring.

## 3. Validation messages (`errors` domain)

| Field / rule | msgid |
|---|---|
| name missing / whitespace | `exercise.error.name_required` |
| name > 100 | `exercise.error.name_too_long` (`%{count}`) |
| category missing/invalid | `exercise.error.category_invalid` |
| duration outside set | `exercise.error.duration_invalid` ("5 to 120 minutes, in steps of 5") |
| tempo out of range | `exercise.error.tempo_range` ("40 to 240 bpm") |
| tempo not integer | `exercise.error.tempo_whole_number` |
| instructions > 10,000 | `exercise.error.instructions_too_long` (`%{count}`) |

## 4. Page titles

`page_title.exercises` (existing), `page_title.exercise_new`, `page_title.exercise_edit`.
The exercise name is never placed in `<title>` (R-17).

## 5. Accessibility checks (Principle V, FR-021)

axe (wcag2a, wcag2aa, wcag21aa) runs on: list with items, empty library, no results, new editor,
editor with field errors, editor after save with duplicate warning, each of the three dialogs open,
failed-save state — at 320 px and 1280 px. Keyboard-only Playwright walk: create, search, filter,
open, edit, save, delete via keyboard.
