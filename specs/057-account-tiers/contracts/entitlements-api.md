# Contract: `Fretmonk.Entitlements` (server, internal API)

The one place that answers "what may this account do?" (FR-003). Every tier-dependent check and
screen reads it; no other module holds a tier-dependent number.

## Types

```elixir
@type tier :: :free | :pro
@type limit :: non_neg_integer() | :unlimited
@type limit_key ::
        :exercises | :plans | :active_plans | :clips_per_exercise | :audio_links_per_exercise
        | :tablatures_per_exercise | :kept_takes_per_exercise | :history_weeks
@type capability ::
        :clip_speed | :audio_speed | :add_backing_audio | :speed_trainer | :note_reader
        | :edit_fretboard_regions | :edit_caged | :edit_drawings
        | :view_fretboard_regions | :view_caged | :view_drawings
@type safety_key ::
        :blocks_per_day | :measures_per_tablature | :take_ms
        | :publications_per_window | :publication_window_s
@type t :: %{tier: tier(), limits: %{limit_key() => limit()}, capabilities: MapSet.t(capability())}
@type subject :: t() | Scope.t() | User.t()
```

## Functions

| Function | Returns | Rule |
|---|---|---|
| `tiers()` | `%{free: t(), pro: t()}` | the whole table, for review and tests (SC-007) |
| `for_tier(tier_or_unknown)` | `t()` | `:free`/`"free"` → Free, `:pro`/`"pro"` → Pro, anything else → Pro + `Logger.warning` (R-05) |
| `for_user(%User{tier: tier})` | `t()` | `for_tier(user.tier)` |
| `for_scope(%Scope{user: user})` | `t()` | `for_user(user)`; the user loaded for this request/mount |
| `for_user_id(user_id)` | `t()` | reads `users.tier` now (`SELECT tier`); used inside write transactions (R-06); missing row → Pro |
| `team_content()` | `t()` | the Pro entry (FR-017) |
| `limit(subject, key)` | `limit()` | value of `key` for the subject's tier |
| `within?(count, limit)` | `boolean()` | `true` if `limit == :unlimited` or `count < limit` |
| `capability?(subject, capability)` | `boolean()` | membership in the tier's capabilities; no caller outside tests in this feature (FR-006) |
| `safety(key)` | `pos_integer()` | the same for every account (FR-007) |

Subjects of type `t()` are accepted everywhere a subject is, so tests can pass a modified entry
(`put_in(Entitlements.for_tier(:pro).limits.active_plans, 2)`) to the pure checks (R-12).

## Guarantees

- Reads never raise for a valid subject; an unknown tier is Pro.
- No function reads params, session, headers, cookies or client data (FR-012).
- No function writes the tier (FR-013).
- `:unlimited` is never returned by `safety/1`, and no caller formats `:unlimited` into a message.

## Callers after this feature (exhaustive, from research R-01)

| Caller | Reads |
|---|---|
| `Plans.create_plan/3`, `duplicate_plan`, gallery/ready copy via `check_plan_limit` | `limit(for_user_id(id), :plans)` |
| `Plans.activate_plan/3`, `Plans.max_active_plans(scope)` (replaces `/0`) | `:active_plans` |
| `PlansLive`, `PlanLive`, `GalleryPlanLive` active-limit message | `Plans.max_active_plans(scope)` → `count:` |
| `TestSupportController.seed_active_limit/2` and plan seeding | `limit(scope, :active_plans)` / `:plans` |
| `Exercise.changeset/3` (via `Exercises`) | `:clips_per_exercise`, `:audio_links_per_exercise` |
| `Exercise.template_changeset/2`, `Templates.MaterialInput` | `team_content()` |
| `ExerciseEditorLive` add guards, `audio.error.limit` alert, `Enum.take` on load | `for_scope(scope)` |
| `Tablature.decode_list_at/2` (own exercise and template paths) | `:tablatures_per_exercise` |
| `ExerciseComponents` tablature editor `data-max-tablatures` | `:tablatures_per_exercise` |
| `DataExport.account/1` | `user.tier` (stored name) |
| `Plans`, `Gallery.PlanInput` | `safety(:blocks_per_day)` |
| `Tablature` (`max_measures/0` delegates) | `safety(:measures_per_tablature)` |
| `Publications` rate check | `safety(:publications_per_window)`, `safety(:publication_window_s)` |

## Refusal results (unchanged shapes)

- `{:limit, max}` from create/duplicate/copy: `max` is now `limit(..., :plans)`.
- `{:limit, :active_plans}` from activate: unchanged; the message binds `count:` to the tier value.
- Changeset errors `clip.error.limit` / `audio.error.limit` keep `count:`; `{:limit, max, nil}` from
  `Tablature` keeps its shape with `max` from the argument.
