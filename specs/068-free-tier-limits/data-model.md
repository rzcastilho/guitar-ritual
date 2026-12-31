# Data model: Free limits that never delete anything (068)

**No migration.** Every concept of the spec is derived from columns that exist since 057 and
earlier features (research R-02, R-05, R-06). Nothing is written at a change of tier.

## Stored (read by this feature)

| Table / column | Type | Meaning here | Written by this feature? |
|---|---|---|---|
| `users.tier` | `varchar(8)`, `'free' \| 'pro'`, default `'pro'` | the tier every check uses (`Entitlements.for_user_id/1` in writes, `for_scope/1` on screens) | never (FR-023) |
| `exercises.user_id` | uuid, null for team templates | owner; null rows never count | no |
| `exercises.source_key` | text, null | not null ⇔ the exercise arrived with a copied gallery or community plan (set only by `Plans.insert_copy/3`, never cast) | no |
| `exercises.updated_at`, `inserted_at`, `id` | utc_datetime_usec, uuid | order of the editable set | `updated_at` only through content edits, as today |
| `exercises.tablatures` | embedded list | tablature count per exercise | only on content save |
| `video_clips.exercise_id`, `audio_items.exercise_id` | fk | clip / audio counts per exercise | only on content save |
| `plans.user_id`, `updated_at`, `inserted_at`, `id` | | order of the editable set; every plan counts | as today |
| `plans.active` | boolean | **stored** activation; read through the tier | only by the user's own activate/deactivate (R-05) |
| `plans.order_position`, `users.custom_plan_order` | integer, boolean | the practice order that picks the effective active plan | as today |
| Device: IndexedDB `fretmonk-recordings` / `recordings`, index `by_owner_exercise` | | kept takes per account and exercise on this device | no change of schema |
| Device: kept week (065, `kept_week.ts`) | JSON | gains `maxKeptTakes` (number or absent) | written with the week, as today |

## Derived entities

### Entitlements (existing, `Fretmonk.Entitlements`)
Keys used: `:exercises`, `:plans`, `:active_plans`, `:clips_per_exercise`,
`:tablatures_per_exercise`, `:audio_links_per_exercise` (growth rule only), `:kept_takes_per_exercise`,
`:history_weeks`. New pure function: `growth_allowed?(stored_count, new_count, limit)`.

### Own exercise
`user_id = owner AND source_key IS NULL`. Counted towards `:exercises`. Copied exercise:
`source_key IS NOT NULL`; never counted, never read-only, still subject to the growth rule.

### Own exercise count
`count(*)` of own exercises, taken under the user-row lock in `create_exercise/3`.
Refusal when `Entitlements.at_limit?(count, limit)`; to delete = `count - limit + 1`.

### Editable set (plans / own exercises)
- Input: owner, `limit = Entitlements.limit(subject, :plans | :exercises)`.
- If `limit == :unlimited` or `count <= limit`: every item is editable.
- Else: first `limit` items ordered by `updated_at DESC, inserted_at DESC, id DESC`.
- Read-only item: any plan / own exercise outside it.
- Follows the data: a delete re-derives it (FR-012); never stored.

### Effective active plans
- `stored = plans where active` sorted by practice order (`plan_sort_key/2`).
- `effective = if integer(limit) and length(stored) > limit, do: Enum.take(stored, limit), else: stored`.
- State transitions on Free (stored count S, effective E = min(S, limit)):

| Action | Precondition | Writes (one ledger transaction) | Result |
|---|---|---|---|
| activate P | P effective | none | ok (no-op) |
| activate P | `length(E) >= limit` | none | `{:limit, :active_plans}` |
| activate P | `length(E) < limit` | if S > E: set hidden stored-active to inactive; set P active, placed last | ok |
| deactivate P | P effective | if S > E: set hidden stored-active to inactive; set P inactive | ok |
| deactivate P | P stored-active but hidden | set hidden stored-active (incl. P) to inactive | ok (P was already shown inactive) |
| tier change | any | none | effective set recomputed on next read |

On Pro, E = S always (stored count is bounded by Pro's limit at write time), so behavior is as today.

### Per-exercise growth rule
For each list L in {clips, tablatures, audio items}: a save is refused when
`new_count(L) > limit(L) and new_count(L) > stored_count(L)`. The add control is disabled when
`not Entitlements.within?(current_count, limit)`.

### History floor
`floor_monday = base.monday - 7 * (history_weeks - 1)` (Free: minus 21 days); `nil` when unlimited.
A requested Monday `< floor_monday` yields the `:history` limit notice and no week query.

### Limit notice (UI value object)
`%{kind, limit, count}` → texts from Gettext domain `limits`; kinds:
`:exercises, :plans, :active_plans, :clips, :tablatures, :kept_takes (device), :read_only_plan,
:read_only_exercise, :history`.

## Validation rules mapped to requirements

| Rule | Where | FR |
|---|---|---|
| own exercise count < limit to create | `Exercises.create_exercise/3` | FR-001, FR-021 |
| plan count < limit to create/duplicate/copy | `Plans` (existing) | FR-001, FR-008 |
| effective active count < limit to activate | `Plans.activate_plan/3` | FR-002, FR-013 |
| growth rule for clips/tablatures/audio | `Exercise.changeset/3` | FR-002, FR-014 |
| read-only refuses content writes | `Plans` content ops, `Exercises.update_exercise/4`, template refresh | FR-010 |
| takes `< max` to start recording | device recorder | FR-002, FR-015 |
| week `>= floor` to show | `Progress` / `ProgressLive` | FR-003 |
