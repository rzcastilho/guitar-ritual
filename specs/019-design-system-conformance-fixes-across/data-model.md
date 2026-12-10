# Data Model: Design System Conformance Fixes (019)

This feature adds **no database table, column, index or migration**, and nothing new is stored
in IndexedDB.

It adds:
- one design token
- one read model (the rows of the `/plans` list)
- a few view-state shapes
- catalog keys, listed in [contracts/catalog-keys.md](./contracts/catalog-keys.md)

Stored category identifiers are unchanged.

---

## 1. Design tokens (`tokens.json` → `tokens.css`)

| Token (JSON path) | CSS variable | Value | Themes | Why |
|---|---|---|---|---|
| `size.button-provider` | `--gr-size-button-provider` | `52px` | Same in dark and light. It is a dimension, so `tokens.light.json` is untouched. | The `Login.dc.html` Google button is `min-height: 52px`, and no size token is within one step: `control-large` is 48 and `button-hero` is 56 ([research.md](./research.md) R-03 rule 5, R-12). |

The token is written to four files, which must stay in sync. `design_tokens_test.exs` enforces
that the two `tokens.css` files are byte-identical:
- `docs/system-design/tokens.json`
- `docs/system-design/tokens.css`
- `assets/css/tokens.css`
- the `:root` block of `/offline`, only if `offline.css` uses it (it does not)

**Validation rules**
- `assets/css/tokens.css` must be byte-identical to `docs/system-design/tokens.css`.
- No other token is added. Every other raw value maps to an existing token or to a named layout
  measure (R-03).

**Brand exception (not a token)**: the Google neutral theme colours `#f2f2f2` (fill) and
`#1f1f1f` (text). They are allowed only in `.google-button` rules. The allow-list lives in
`stylesheet_tokens_test.exs`, and the exception is documented in `03-domain-components.md` §19.

## 2. Plan list row (read model for `/plans`)

`GuitarRitual.Plans.list_plan_rows(scope) :: [plan_row]` is read-only and makes no schema
change. It is scoped to `scope.user`, so owner checks follow Principle II.

| Field | Type | Source | Notes |
|---|---|---|---|
| `id` | integer | `plans.id` | DOM ids `plans-row-<id>`, etc. |
| `name` | string | `plans.name` | Rendered as plain text (Principle IV), with `data-user-data`. |
| `active` | boolean | `plans.active` | At most one per user (010 invariant). |
| `origin` | `:own` \| `:gallery` | `plans.origin` | |
| `source_author` | string \| nil | `plans.source_author` | When `origin == :gallery`, it drives the "Copiado de {author}" tag. The author `"team"` renders as the team label (existing `plan.origin.*` copy). |
| `week_minutes` | non-negative integer | `SUM(plan_blocks.duration_minutes)` | 0 means no blocks. |
| `study_days` | integer 0..7 | `COUNT(DISTINCT plan_blocks.day)` among days with minutes > 0 | |
| `inserted_at` | utc_datetime_usec | `plans.inserted_at` | Tie-breaker. |
| `updated_at` | utc_datetime_usec | `plans.updated_at` | |

**Ordering** (unchanged 010 rule, reusing `list_plans/1`'s sort key): active first, then
`NameKey.normalize(name)` (case- and accent-insensitive), then `inserted_at`, then `id`.

**Query shape**: one `from p in Plan, where: p.user_id == ^uid, left_join: b in Block, on:
b.plan_id == p.id, group_by: p.id`. Each row yields `sum(b.duration_minutes)` and
`count(fragment("DISTINCT ?", b.day))`, filtered with `b.duration_minutes > 0`. Sorting happens
in Elixir, as in `list_plans/1`. With 100 plans at most per user, this is one round trip.

**Summary text** (display only):
- `week_minutes == 0` → `plans.no_blocks` ("Ainda sem blocos").
- Otherwise → `plans.summary` with `days` (plural) and `duration`. The duration is formatted
  with `GuitarRitualWeb.Duration`, the same "Xh YYmin" / "N min" format the plan header uses.

## 3. `/plans` view state (`PlansLive` assigns)

| Assign | Type | Meaning |
|---|---|---|
| `rows` | stream of plan rows (`stream(:plans, rows, reset: true)`) | The list. It is re-streamed after every action. |
| `plans_count` | integer | Drives the empty state, because streams cannot be counted. |
| `has_active?` | boolean | `false` with `plans_count > 0` shows `#plans-no-active-notice`. |
| `renaming_id` | integer \| nil | The row whose in-place rename form is open. |
| `rename_form` | `Phoenix.HTML.Form` from `Plan.name_changeset` | 010 validation and messages. |
| `request_id` | string (UUID) | Refreshed after each completed action (010 idempotency). |
| `status` | string \| nil | Text of the `#plans-action-status` live region (`plan.status.*`). |

**State transitions of the row delete control** (client, `two_press_delete.ts`):

```text
idle ──press──▶ armed ──press──▶ pending (push "delete_plan") ──reply──▶ row removed
  ▲               │
  └──Escape / focusout / 2nd tab─┘   (no change)
```

- **On `armed`:** the label becomes "Confirmar exclusão", the danger style applies, and
  `aria-label` and `#plans-delete-hint-<id>` name the plan. For the active plan they also carry
  `plan.delete.active_note`.
- **After deleting the active plan:** `has_active? = false`, the notice is shown, and no plan is
  auto-activated (010).
- **After deleting the last plan:** `plans_count = 0`, and the §23 empty state is shown.

## 4. Practice header view model (client)

`renderHeader(state)` in `assets/js/practice/render.ts`:

| Field | Source | Output |
|---|---|---|
| `weekday` | `Intl.DateTimeFormat(locale, {weekday: "long"})` of the session day, capitalised | `#practice-day` |
| `blockCount` | the session blocks | `#practice-block-count` via the `practice.header.blocks` plural |
| `totalMinutes` | sum of the block durations | `#practice-total` via `practice.header.total` |
| `editPlanHref` | constant `/plan` | `a#practice-edit-plan` |
| `progress` | `{done, total}` minutes (unchanged) | `#practice-progress`, `#practice-progress-text` |

## 5. Clip chip view model (client)

`material.ts` renders a clip chip with the name and interval only:
`{key, name, interval, current: boolean}`.
- `current` maps to `aria-current="true"` and the shared selected style.
- The `duration` and the "Selecionado" label are no longer rendered.

## 6. Exercise category display (unchanged identity)

| Identifier (stored) | pt-BR label (new) | en label (unchanged) | Token |
|---|---|---|---|
| `improvisation` | Improviso | Improvisation | `--gr-color-category-improvisation` |
| `ear_training` | Ouvido | Ear training | `--gr-color-category-ear` |

The other four categories are unchanged. Gallery topic identifiers are unchanged too:
`improvisation` and `ear-training` take the same pt-BR labels.

## 7. Landing static content (server-rendered, no data)

| Element | Count | Notes |
|---|---|---|
| Facts | 4 | free, tools, days, install |
| Feature cards | 3 | plan, tools, video; the other 4 are recorded scope cuts |
| Steps | 3 | numbered "01 02 03" by a CSS counter |
| Plans section | 1 | text plus CTA; no plan cards (recorded cut) |
| FAQ items | 5 | free, install, google, upload, beginners |
