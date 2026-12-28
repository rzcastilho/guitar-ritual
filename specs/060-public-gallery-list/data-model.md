# Data model: Browse the gallery without an account (060)

Phase 1 of [plan.md](./plan.md). **No migration, no new table, no new column.** The feature reads
existing data under a new reader rule; the only new state is an in-memory limiter bucket.

## 1. Existing entities read (unchanged schemas)

| Entity | Table / module | Fields used | Rule for a visitor (`reader = nil`) |
|---|---|---|---|
| Team plan | `gallery_plans` / `Fretmonk.Gallery.ReadyPlan` | `id`, `team_key`, `title`, `title_key`, `description`, `level`, `topics`, `study_days`, `weekly_minutes`, `published_at`, `listed`, `search_document` | readable iff `listed` |
| Team plan text | `gallery_plan_texts` / `ReadyPlanText` | `gallery_plan_id`, `language`, `title`, `description` | used whole when a row exists for the content language, else Portuguese main row (never mixed) |
| Community publication | `publications` / `Fretmonk.Publications.Publication` | `id`, `title`, `title_key`, `description`, `level`, `topics`, `study_days`, `weekly_minutes`, `published_at`, `status`, `reach`, `user_id`, `search_document` | readable iff `status == :published` **and** `reach == :public` |
| Author | `users` / `Fretmonk.Accounts.User` | `name` only (through `Accounts.display_name/1`) | only the display name (fallback when blank); never email or id |

A signed-in reader (`%Scope{}`) keeps today's rule: listed team plans + every `:published`
publication, both reaches; `own?` = `p.user_id == scope.user.id`.

## 2. Derived shapes

### Card (`Gallery.card()`, unchanged type)

`%{id, key, kind: :team | :community, author_name, own?, title, description, level, topics,
study_days, weekly_minutes, published_at}`

- Visitor: `own?` is always `false`; `author_name` is `nil` for team cards.
- Card `href`: team → `/gallery/plans/:key?<filters>`; community → `/gallery/publications/:id?<filters>`
  (landing cards: team only, no filters).

### Filters (`Gallery.filters()`, unchanged)

`%{q: String.t() (trimmed, ≤ 200 chars), level: Level.t() | nil, topic: Topic.t() | nil,
source: "team" | "community" | nil}` — unknown values → `nil` (ignored).

### Reader-visible set `R(reader)`

The single definition shared by cards, count, search and empty state:

```
R(nil)     = listed team plans ∪ publications{status = published, reach = public}
R(%Scope{})= listed team plans ∪ publications{status = published}
list(reader, f, offset) = first 20 of filter(R(reader), f) ordered by
                          published_at DESC, title_key, kind, id, from offset
count(reader, f)        = |filter(R(reader), f)|
any_plans?(reader)      = R(reader) ≠ ∅
```

Page states (GalleryLive):

| Condition | State |
|---|---|
| query raised | `load_error` (message + retry link to the same filtered address; no cards) |
| `any_plans?(reader) == false` | empty state, no filters, no count, no clear action |
| `count == 0` | filters + count "0" + no-results panel with "clear filters" |
| otherwise | filters + count + cards + "show more" while `offset < total` |

### Landing selection

`landing_plans(language, 3)` = first 3 of listed team plans, same order, localized. `[]` on error.

## 3. Limiter state (in memory, not persisted)

`FretmonkWeb.PublicPlanLimiter` ETS `:public_plan_hits` (`:ordered_set`):

| Key | Value | Lifetime |
|---|---|---|
| `{{bucket, address}, monotonic_us, unique}` with `bucket ∈ {:plan_page, :gallery_list}` | none | deleted by the 10 s sweep once older than `window_s` (60 s) |

Rule per `{bucket, address}`: an opening is accepted while fewer than `limit` (60) hits are in the
window; a refused opening is not recorded; `retry_after_s = max(1, ceil(oldest + window − now))`.
Never logged, never written to disk (FR-022).

## 4. State transitions that affect the list (existing, from specs 037–040, 059)

| Event | Effect on `R(nil)` | Effect on `R(%Scope{})` |
|---|---|---|
| author publishes (`signed_in`) | none | + |
| author makes public / publishes public | + | (already in) / + |
| author updates | content changes, `published_at` kept | same |
| author withdraws / team withdraws / account erased | − | − |
| team restores | + if `reach == :public` | + |
| team unlists / lists team plan | − / + | − / + |

All effects are visible on the next request: no cache (research R-05).
