# Data Model: UI/UX Audit Fixes (018)

This feature adds **no persisted data**: no schema, no migration, no column, no new fact type,
and nothing new in IndexedDB or the offline queue (spec § Key Entities). The "entities" below are
derived view states and pure presentation functions. They are pinned here so that tests and
implementation agree on them. Decisions behind each one are in [research.md](./research.md).

## 1. Initials (server, pure) — FR-007, R-05

`GuitarRitualWeb.ShellComponents.initials(name :: String.t() | nil) :: String.t() | nil`

| Input (`user.name`, trimmed) | Output |
|---|---|
| `"Ana Souza"` | `"AS"` |
| `"ana maria souza"` | `"AS"` (first and last word) |
| `"Ana"` | `"A"` |
| `"  Élio   Ñandú "` | `"ÉÑ"` (graphemes, Unicode upcase) |
| `""`, `"   "`, `nil` | `nil` → the existing person icon |

Rules: split on Unicode whitespace; take `String.first/1` of the first and of the last word
(the same word when there is only one, so only one letter); `String.upcase/1`. The output is
rendered as plain text and is never parsed as markup (constitution IV).

## 2. Avatar image state (client) — FR-007, R-05

```
            server render
                 │
   photo_url? ──no──► name blank? ──yes──► [icon]
       │                    └──no──► [initials]
      yes
       ▼
   [photo] ──img error / complete && naturalWidth==0──► [initials]   (or [icon] if no initials)
```

- **States:** `photo` | `initials` | `icon`.
- **Transitions:** only `photo → initials/icon`. The swap is one-way for the life of the
  element. `phx-update="ignore"` on `span.avatar-frame` keeps it across LiveView patches.
- **Display:** every state has the same `--avatar-size` box and circle shape, and every state is
  `aria-hidden`. Nothing renders beside the avatar except the name (desktop) and the chevron.

## 3. Practice block display status (client, pure) — FR-020, R-12

`displayStatus(status: BlockStatus, t: {running: boolean, remainingMs: number, durationMs: number}): DisplayStatus`

- `BlockStatus = "pending" | "in_progress" | "completed"` (unchanged; it is the value used for
  `data-status` and for facts).
- `DisplayStatus = BlockStatus | "up_next"` (only used to pick the meta text).

| Fact status | Timer facts | Display | pt-BR | en |
|---|---|---|---|---|
| `completed` | any | `completed` | Concluído | Completed |
| `pending` (not focused) | any | `pending` | Pendente | Pending |
| `in_progress` (focused) | `!running && remainingMs >= durationMs` | `up_next` | Próximo | Up next |
| `in_progress` (focused) | running, or paused with time elapsed | `in_progress` | Em andamento | In progress |

These transitions follow from the existing timer events; no new events are added:

- focus a block → `up_next`
- Iniciar → `in_progress`
- Pausar (time elapsed) → `in_progress`
- Reiniciar cronômetro (stopped, full) → `up_next`
- Concluir bloco → `completed`

## 4. Plan duration text (client, pure) — FR-021, R-13

`formatDuration(minutes: number): string`, catalog-driven:

| minutes | Output (pt-BR and en) |
|---|---|
| 0 | `0 min` |
| 45 | `45 min` |
| 59 | `59 min` |
| 60 | `1h 00min` |
| 65 | `1h 05min` |
| 70 | `1h 10min` |
| 120 | `2h 00min` |
| 245 | `4h 05min` |

Rule: `< 60` → `plan.duration.minutes` (`{count} min`). `≥ 60` → `plan.duration.hours`
(`{hours}h {minutes}min`), with minutes zero-padded to 2 digits. It is used for `#week-total`
and the day totals. Practice's `practice.header.total` is not in scope; it stays in minutes.

## 5. Block panel "Mais ações" disclosure (client) — FR-019, R-11

- **States:** `closed` (initial, after every board re-render) | `open`.
- **`closed → open`:** click or Enter/Space on `#block-more`.
- **`open → closed`:**
  - click on `#block-more`
  - Escape with focus inside `#block-panel` (focus goes to `#block-more`)
  - `pointerdown` outside `#block-more` and `#block-more-menu` (focus stays where the user put
    it)
  - activating `#block-duplicate` (focus goes to the new block, as today)
- **Reflected as:** `#block-more[aria-expanded]` ∈ {`"false"`, `"true"`} and
  `#block-more-menu[hidden]`.

## 6. Tool toggle (client) — FR-018, R-10

| `aria-pressed` | Visual |
|---|---|
| `"false"` | outlined chip, no check icon |
| `"true"` | accent fill + on-accent text + visible `.tool-toggle-check` |

The state source is unchanged: the block's tool list in the plan model.

## 7. Segmented control (client/server markup) — FR-004, FR-022, R-04, R-14

The same visual contract is used for the clip speed group (`{p}-speeds`, options 0.5×/0.75×/1×)
and the theme switch (`#theme-options`, options system/dark/light):

- exactly one option has `aria-pressed="true"`
- that option has the accent fill, semibold weight and a filled segment
- the other options are outlined with normal weight
- options with `aria-disabled="true"` (unoffered speeds) are dimmed and never selected

## 8. Landing facts (catalog content) — FR-015, R-15

An ordered list of exactly three items: `free` ("R$ 0"), `tools` ("3"), `days` ("7"). The
`install` and `languages` items are removed. Values and labels are in
[contracts/catalog-keys.md](./contracts/catalog-keys.md).

## 9. Week-first layout and today scroll (client) — FR-010, R-08

- **DOM order** in `.plan-layout`: `#plan-main` (week), then `#plan-library`, at every width.
- **Visual:**
  - `< 900px`: one column in DOM order.
  - `≥ 900px`: grid areas `"library main"`.
- **Today scroll:** runs once per `PlanBoard` mount, after the first render that has a snapshot.
  - **Target:** the `section.plan-day` whose `#day-N-select[aria-current="date"]`.
  - **Effect:** the horizontal scroll of `#plan-week-card` only. `window.scrollY` is unchanged.
  - **Behavior:** `instant` under `prefers-reduced-motion: reduce`, `smooth` otherwise.
