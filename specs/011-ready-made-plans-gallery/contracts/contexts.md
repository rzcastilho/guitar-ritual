# Contract: Context functions

**Feature**: `011-ready-made-plans-gallery` | Decisions: research R-01, R-04 – R-10, R-13, R-16

Server-side public API added or changed by this feature. Every user-facing function takes the
caller's `%GuitarRitual.Accounts.Scope{}` (signed-in user) even though gallery content is not
owned, so a `nil` scope can never reach it. All `Repo` calls use `log: false`.

## `GuitarRitual.Gallery` (new context)

```elixir
@type filters :: %{q: String.t(), level: Level.t() | nil, topic: Topic.t() | nil}

@spec parse_filters(map()) :: filters()
# From address params ("q", "level", "topic"); unknown level/topic → nil ("All");
# q trimmed; whitespace-only → "".

@spec list_plans(Scope.t(), filters(), offset :: non_neg_integer()) :: [card()]
# Listed plans matching all filters, ordered published_at DESC, title_key ASC, id ASC;
# at most 20 starting at offset (research R-10).

@spec count_plans(Scope.t(), filters()) :: non_neg_integer()
# Same conditions as list_plans, no limit.

@spec any_plans?(Scope.t()) :: boolean()
# true when at least one listed plan exists (distinguishes "no plans yet" from "no match").

@spec get_plan(Scope.t(), key :: term()) :: {:ok, plan_view()} | {:error, :not_found}
# Listed plan by team key with blocks joined to their templates (current name/category).
# Unknown key, invalid key format and unlisted plan are all :not_found.

@spec get_plan_exercise(Scope.t(), plan_key :: term(), template_key :: term()) ::
        {:ok, exercise_view()} | {:error, :not_found}
# :not_found unless the plan is listed AND one of its blocks references that template.

@spec search_terms(String.t()) :: [String.t()]
# Normalized words used for to_tsquery (exposed for tests of the matching rule).
```

There is **no** user write function in `Gallery` (FR-011).

Team side (called only by `TeamContent`, inside its transaction):

```elixir
@spec apply_items(TeamIdentity.t(), [PlanInput.t()]) :: [%{key: String.t(), status: :loaded | :updated | :unchanged}]
@spec list_changes(term()) :: {:ok, [PlanChange.t()]} | {:error, :key_invalid}
```

`apply_items/2` locks existing rows by key (`FOR UPDATE`, ordered by key), resolves block template
keys to ids with `FOR SHARE` on listed templates (a missing one → `Repo.rollback({:template_unknown,
plan_key, block_index})`), computes display copy, `search_text`, totals and digest, and writes
records (data-model § 4–5).

## `GuitarRitual.Gallery.PlanInput` (new, embedded schema)

```elixir
@spec validate_batch(term(), visible_template_keys :: MapSet.t(String.t())) ::
        {:ok, [t()]} | {:error, [error()]}
# error() = %{key, index, field, code, message} — same shape as Templates.Input.
```

Rules: [data-model.md § 6](../data-model.md).

## `GuitarRitual.Gallery.Level`, `GuitarRitual.Gallery.Topic` (new)

`values/0` (strings in display order), `cast/1` (`{:ok, v} | :error`), `label/1` (Gettext).

## `GuitarRitual.TeamContent` (new)

```elixir
@spec apply(TeamIdentity.t(), map()) ::
        {:ok, %{templates: [result()], plans: [result()]}} | {:error, [section_error()]}
# Validates templates then plans, then one transaction (templates first). One retry on a
# first-load unique-key conflict. Errors carry :section ("request" | "templates" | "plans").

@spec apply_templates(TeamIdentity.t(), map()) :: {:ok, [result()]} | {:error, [Input.error()]}
# The 009 PUT /team/templates behavior (no plans), preserved exactly.
```

## `GuitarRitual.Templates` (changed)

- `apply_batch/2` becomes a thin wrapper over `TeamContent.apply_templates/2` (behavior unchanged).
- New `apply_items/2` (public, runs inside the caller's transaction): the existing per-item
  load/update/unchanged logic.
- New `visible_keys/1`: given a list of keys, returns those of listed templates (used for
  validation).
- `authenticate/1`, identity functions and `list_changes/1` unchanged.

## `GuitarRitual.Plans` (unchanged API)

`totals/1` is reused by the plan view to compute per-day and weekly minutes and study days from
`%{blocks: [%{day, duration_minutes}]}`. No other change; no `Plans` function is called by the team
operation.

## `GuitarRitualWeb` helpers

- `GuitarRitualWeb.Duration.format_minutes/1` (new): "Y min" / "X h" / "X h Y min" through Gettext
  `plan.minutes`, `plan.hours`, `plan.hours_minutes` (same texts as the client catalog).
- `GuitarRitualWeb.Navigation`: adds `%{id: :gallery, path: "/gallery", label_key: "menu.gallery",
  title_key: "page_title.gallery", live_views: [GalleryLive, GalleryPlanLive]}` after Exercises.
- `GuitarRitualWeb.TeamContentController` (new): `update/2` (`PUT /team/content`),
  `plan_changes/2` (`GET /team/plans/changes`); `TeamContentJSON` renders [team-api.md](./team-api.md).
  `TeamTemplateController` unchanged externally.
