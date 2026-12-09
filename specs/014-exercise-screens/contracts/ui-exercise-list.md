# UI contract — Exercise list (`/exercises`, `GuitarRitualWeb.ExercisesLive`)

DOM ids are the test contract (ExUnit `has_element?/2`, Playwright locators). Copy is shown in
pt_BR (default locale) / en. Ids marked *kept* already exist and keep their meaning.

## 1. Page order

1. `Layouts.frame` (shell from 010) → `.page_header#exercises-header` (*kept*):
   `h1#exercises-heading` (*kept*, now `tabindex="-1"` as the last-resort focus target) and
   `a#new-exercise.primary-button` "Novo exercício" / "New exercise" (*kept*) — the **only**
   primary button of the page in every state.
2. When `total_count > 0`: `form#exercise-filter-form[role=search]` (*kept*) with
   - `label[for=exercise-search]` "Buscar exercícios" / "Search exercises" + `input#exercise-search[type=search][name=q]` (*kept*, 200 ms debounce);
   - `span#exercise-category-label` "Categoria" + `div#exercise-category-chips[role=group][aria-labelledby=exercise-category-label]`
     holding `button#category-chip-all` and `button#category-chip-{category}` for each category
     (§ 3). The old `select#exercise-category-filter` is removed.
3. `p#exercises-count[role=status]` (*kept*) "N de M exercícios" (`exercises.count.*`).
4. `div#exercises-region[phx-hook=ExerciseList]` (*kept*) with `data-failed-message` (delete
   failure copy) containing the load-failure block (012, *kept*) and `ul#exercises[phx-update=stream]`.
5. `p#exercises-announcer.sr-only[role=status][aria-live=polite]` (**new**): delete confirmations
   and "Exercício excluído."
6. State sections (§ 5).

## 2. Row (`li#exercises-{id}.exercise-row`, `data-origin="own|template"`)

Wrapping flex row (bases 240/180/160/auto, gap 16), `bg.surface`, `radius.xl`, padding 16 × 20,
`min-inline-size: 0` on every column, `overflow-wrap: anywhere` on names.

| Column | Content | Ids / attributes |
|---|---|---|
| 1 identity | 12-pt category dot (`aria-hidden`) + `h2.exercise-row-name` (display 17/600, `data-user-data`); below, `p.exercise-row-meta` (13, `text.tertiary`) "{categoria} · {origem}" via `exercises.row.meta` — origin `exercises.origin.own` "seu exercício" / "your exercise" or `exercises.origin.template` "modelo" / "template". | `id="exercise-name-{id}"` on the heading |
| 2 defaults | `p.exercise-row-defaults.gr-numeral` "15 min · 96→120 bpm" (`exercises.row.defaults`, values as stored, so "120→96 bpm" is possible); caption `exercises.defaults` "Duração e andamento padrão". | |
| 3 material | `p.exercise-row-material` "1 vídeo" / "N vídeos" (`exercise.material.videos.*`) or "Só instruções" (`exercise.material.instructions_only`); caption `exercises.material` "Material anexado". | |
| 4 actions | Own: `a#edit-{id}.outline-button` "Editar" (`aria-label` `exercises.edit_named` "Editar {name}") → `/exercises/{id}?{q,category}`; `button#delete-{id}` (§ 4) + `span#delete-impact-{id}` + `p#delete-error-{id}[role=alert]`. Template: only `a#customize-{id}.outline-button` "Personalizar" (`aria-label` `exercise.template.customize_named`) → `/exercises/new?template={id}&{q,category}`. **No delete control is rendered on a template row.** | |

The name is never a link. Light and dark themes: the dot is always followed by the category name.

## 3. Category chips

| Element | Rule |
|---|---|
| `button#category-chip-all` | "Todas" / "All" (`exercises.filter.all`); `aria-pressed="true"` when no category. |
| `button#category-chip-{category}` | 12-pt dot + `Category.label/1`; `aria-pressed` true only for the address category. |
| Event | `phx-click="filter_category"` `phx-value-category` (empty for All). Pressing the selected chip or All → no category. |
| Style | Toggle chip 02 § 2.1, min height 44, padding 8 × 14–16, 14/500; selected = `bg.selected` + `accent.default` border + weight 600. Wrapping, gap 6–8. |

## 4. Delete button (own rows; same contract in the editor as `#delete-exercise`)

```html
<button type="button" id="delete-{id}" class="outline-button delete-button"
        data-two-press-delete data-exercise-id="{id}" data-state="idle"
        aria-label="Excluir {name}" data-idle-label="Excluir {name}"
        data-confirm-label="Confirmar exclusão de {name}"
        phx-mounted={JS.ignore_attributes(["data-state", "aria-label", "aria-describedby", "aria-disabled"])}>
  <span class="delete-idle">Excluir</span><span class="delete-armed">Confirmar exclusão</span>
</button>
<span id="delete-impact-{id}" class="delete-impact"></span>
<p id="delete-error-{id}" class="field-error" role="alert"></p>
```

- `data-state="armed|deleting"` → danger variant (`border.danger`, `text.danger`), label
  "Confirmar exclusão" / "Confirm deletion".
- Impact text "usado em N blocos" / "used in N blocks" (`plan.used_in_blocks.*`) only when N ≥ 1.
- Behavior, reverts and failure: [data-model.md § 3](../data-model.md#3-client-state-no-persistence)
  and [live-events.md § 1](./live-events.md).
- After success: row removed, count updated, "Exercício excluído." in `#exercises-announcer`, focus
  → next row's first action (`#edit-…`/`#customize-…`), else previous row's, else `#exercises-heading`.

## 5. State sections

| Id | When | Content | Buttons |
|---|---|---|---|
| `#exercises-empty` (*kept*) | `total_count == 0` | `exercises.empty.title` / `.body` (existing) | `a#empty-new-exercise.outline-button` "Novo exercício" (was primary) |
| `#exercises-invitation` (*kept*) | `own_count == 0`, `total_count > 0` | invitation text (009) | `a#invitation-new-exercise.outline-button` (was primary) |
| `#exercises-no-results` (*kept*) | `total_count > 0`, `shown_count == 0` | `p` "Nenhum exercício com esse filtro. Limpe a busca ou crie um novo exercício." (`exercises.empty`) | `button#clear-filters.outline-button` "Limpar" (`common.clear`) → `phx-click="clear_filters"`; `#no-results-new-exercise` **removed** |

## 6. Responsive and accessibility checklist (PR review, Principle V)

- 320, 390, 1440, 1920 wide: `document.scrollingElement.scrollWidth <= innerWidth`; at 390 the four
  columns of a row stack (column tops strictly increasing).
- Every interactive element ≥ 44 × 44 (chips, Edit, Customize, Delete, Clear, New exercise).
- Visible focus ring (shared `:focus-visible` rule) on every control, in both themes; axe clean in
  dark and light for: rows, armed delete, no-result, invitation, empty library.
- Pressed state on chips; armed delete announced; delete failure announced assertively.
- Transitions are color-only and disabled under `prefers-reduced-motion`.
- No hard-coded text; all user data (`name`) rendered escaped with `data-user-data`.
