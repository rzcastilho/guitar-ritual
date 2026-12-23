# Research: Allow More Than One Active Plan

Phase 0 of [plan.md](./plan.md). Every decision below was checked against the code on
`feature/053-allow-more-than-one-active` (base `6c70252`). The Technical Context leaves no open question
unresolved; each item here resolves a design question that the spec leaves to the plan.

## Starting point (as built by 010-multiple-plans and the practice features)

| Concern | Today | File |
|---|---|---|
| Active flag | `plans.active boolean NOT NULL DEFAULT false` | `priv/repo/migrations/20261209181257_support_multiple_plans.exs:8-10` |
| One-active rule | partial **unique** index `plans_user_id_active_index ON plans (user_id) WHERE active` | same migration, line 15 |
| Activation | `Plans.activate_plan/3` deactivates every other plan, then activates the target | `lib/fretmonk/plans.ex:823-841` |
| Serialization | `Plans.Ledger.run/5` locks the user row (`SELECT … FOR UPDATE`) and records the request id in `plan_changes`; a non-`{:ok, …}` return rolls back and is **not** recorded | `lib/fretmonk/plans/ledger.ex:28-68` |
| Active reads | `get_active_plan/1` (`Repo.one`, raises with two rows), `default_plan/1`, `practice_status/1`, `day_blocks/2`, `day_counts/1` | `lib/fretmonk/plans.ex:55-94,191-235,333-354` |
| Session build | `Practice.open/3`, `open_day/3` use `day_blocks` of the one active plan | `lib/fretmonk/practice.ex:63-119` |
| Day state | one row per `(user_id, date, weekday)`; `blocks` jsonb keyed by **block UUID**; upsert replaces `blocks` wholesale (last write wins on `saved_at`) | `lib/fretmonk/practice.ex:342-378` |
| Limits | `@max_state_blocks 60`, `@max_session_blocks 30` (Elixir); SQL checks `block_count BETWEEN 1 AND 30`, `minutes BETWEEN 5 AND 3600`; no TypeScript cap | `lib/fretmonk/practice/fact.ex:19,21`; `priv/repo/migrations/20261208035954_create_practice.exs:59-65` |
| Facts' plan | `own_plan_id/2` stores the plan id when the user owns the plan, else `NULL`; never checked against "active" | `lib/fretmonk/practice.ex:404-408` |
| Progress target | SQL `DISTINCT ON exercise_id` over the active plan's blocks, `ORDER BY day DESC, position DESC` | `lib/fretmonk/progress.ex:312-326` |
| Device mirror | IndexedDB `day_states` keyed `owner|date|weekday`; restore takes the **newer** of mirror and server state wholesale | `assets/js/practice/store.ts:94-96`; `assets/js/practice/engine.ts:574-602` |
| Export | `{"active", plan.active}` per plan | `lib/fretmonk/data_export.ex:217` |

## R-01 Where the "at most 3 active" rule is enforced

- **Decision**: Drop the partial unique index `plans_user_id_active_index` and recreate it as a
  plain partial index with the same name (`ON plans (user_id) WHERE active`) for lookups. Enforce
  the limit in `Plans.activate_plan/3`, inside the `Ledger.run/5` transaction that already holds
  `SELECT 1 FROM users WHERE id = $1 FOR UPDATE`: if the target is inactive, count the user's active
  plans; at 3, return `{:limit, :active_plans}`, which rolls the transaction back (and with it the
  `plan_changes` row, so the request is not recorded, FR-024a).
- **Rationale**: every plan-level write of a user (create, duplicate, copy, activate, deactivate,
  delete) already serializes on that user-row lock, so two tabs activating different plans at the
  same moment run one after the other and the second sees the first's row (SC-004). It needs no new
  table and no trigger. The 100-plan limit (`check_plan_limit`) already works the same way.
- **Alternatives considered**:
  - A `CONSTRAINT TRIGGER` counting active rows per user: defence in depth, but a second
    mechanism doing what the lock already guarantees, and a trigger is new infrastructure in this
    codebase (Principle VI, simplest solution).
  - An `active_slot smallint CHECK (active_slot BETWEEN 1 AND 3)` with a unique index on
    `(user_id, active_slot)`: a pure-DDL guarantee, but it adds a column whose value means nothing
    to the user, and needs slot reuse logic on every deactivate/delete.
  - `SERIALIZABLE` isolation: retries on conflict leak into every caller.
- **Test-support path**: `FretmonkWeb.TestSupportController.insert_seed_plan`
  (`lib/fretmonk_web/controllers/test_support_controller.ex:640-660`) bypasses the ledger and today
  deactivates other plans when seeding an active one. It changes to leave other plans active and to
  refuse a seed that would make a fourth active plan (only reachable in test env).

## R-02 Deactivation as a ledger action

- **Decision**: New `Plans.deactivate_plan(scope, request_id, plan_id)` running through
  `Ledger.run/5` with action `"deactivate"`, plus a `replay/3` clause. Deactivating an inactive plan
  is a no-op success; a missing or foreign plan is `:gone` (FR-004, FR-005). The
  `plan_changes_action_valid` check constraint gains `'deactivate'` in the migration.
- **Activating an already active plan** stays a no-op success, checked **before** the count, so it
  succeeds even with 3 active (FR-024a).
- **Alternatives considered**: one `set_active(scope, request_id, plan_id, boolean)` action:
  a repeated request id with the opposite value would replay the wrong outcome; two actions keep the
  ledger's "same id, same action" rule meaningful.

## R-03 Plan order

- **Decision**: One function, `Plans.plan_order_key/1` = `{NameKey.normalize(name), inserted_at, id}`,
  used by `list_plans/1`, `list_plan_rows/1` (which keep `not active` as the first sort element,
  per the clarification), `list_active_plans/1`, the session groups and the Progress tie-break.
- **Rationale**: the list is sorted in Elixir today (`plans.ex:111,139`) with
  `Fretmonk.Exercises.NameKey.normalize/1` (trim, NFD, strip combining marks, downcase), not by SQL
  collation; ordering the active set the same way guarantees Practice groups and the active part of
  `/plans` agree. At most 3 active plans and at most 100 plans per user make in-memory sorting free.
- **Alternatives considered**: `ORDER BY unaccent(lower(name))` in SQL: needs the `unaccent`
  extension and could disagree with `NameKey` on edge cases (e.g. characters NFD handles that
  `unaccent` does not).

## R-04 Building the combined session

- **Decision**: Replace `Plans.day_blocks/2` with `Plans.active_day_blocks(scope, weekday)`
  returning `[%{plan_id, plan_name, blocks}]` for the active plans that have blocks that weekday, in
  plan order, each group's blocks in `position` order (one query joining blocks to active plans,
  grouped and sorted in Elixir). `Plans.day_counts/1` sums over active plans with one
  `GROUP BY day` query. `Practice.open/3` and `open_day/3` flatten the groups; each block map gains
  `plan_id`; the reply gains `plans: [%{id, name}]` (the contributing groups, in order) and keeps
  `plan_id`, now set to the single contributing plan or `nil` when several contribute.
- **Rest day** = no active plan has blocks that weekday (FR-013); `practice_status/1` keeps its
  three answers (`:active` when at least one active plan exists).
- **Rationale**: the block identity is the `plan_blocks.id` UUID, which is already unique across
  plans, so the same exercise in two plans is two blocks with independent entries without any key
  change (FR-012). Keeping `plan_id` in the reply keeps today's single-plan payload identical
  (SC-007).
- **Alternatives considered**: a composite `plan_id:block_id` key on the device: unnecessary, since
  UUIDs do not collide, and it would invalidate every mirrored day state.

## R-05 Per-block merge of the day state (FR-017)

- **Decision**: `Practice.upsert_state/3` changes its `ON CONFLICT` update from
  `blocks = EXCLUDED.blocks` to `blocks = practice_day_states.blocks || EXCLUDED.blocks` (jsonb
  concatenation: keys in the save replace stored ones, other keys stay), keeping the
  `WHERE saved_at <= new saved_at` guard. `counted_block_ids` is untouched by state saves, as today.
  Only a `block_restarted` fact (which carries the block's fresh entry) resets a block.
- **Limit**: `Fact.@max_state_blocks` 60 → 90 limits **one snapshot sent by the device**; the
  stored map may hold more (bounded by the user's own blocks for that weekday). No SQL check on the
  stored size is added (none exists today), which is what lets deactivated plans' entries survive.
- **Device side**: `restore()` no longer picks the newer of mirror and server wholesale; it lays
  the newer snapshot's block entries **over** the older one's (`{...older.blocks, ...newer.blocks}`;
  focus and `saved_at` from the newer), then `mergeState` keeps only the session's current blocks.
  This makes "deactivate C, practice, reactivate C" restore C from the server even when the device
  mirror is newer and lacks C (SC-005).
- **Alternatives considered**: one day-state row per `(user, date, weekday, plan)`: needs a new
  unique index, splits `counted_block_ids` and `focus_block_id` across rows, and multiplies the
  device protocol; the jsonb merge reaches the same guarantee with a one-line SQL change.

## R-06 Limits raised to 90 blocks / 10,800 minutes

- **Decision**: `fact.ex` `@max_state_blocks 90`, `@max_session_blocks 90`; migration replaces
  `practice_sessions_block_count_range` with `block_count BETWEEN 1 AND 90` and
  `practice_sessions_minutes_range` with `minutes BETWEEN 5 AND 10800`. Per-block duration stays
  `5..120//5`, so 90 × 120 = 10,800 is reachable and is the bound. The 30-blocks-per-day-per-plan
  limits (`plans.ex:36`, `gallery/plan_input.ex:15`, SQL `position BETWEEN 0 AND 29`,
  `assets/js/plan/model.ts:13`) stay unchanged. No TypeScript cap exists or is added for these.
- **Down migration** refuses (raises) when any `practice_sessions` row exceeds the old bounds or any
  user has more than one active plan, matching the existing guarded `down` of
  `20261209181257_support_multiple_plans.exs`.

## R-07 History entry plan link (FR-018, FR-021)

- **Decision**: The device sets each fact's `plan_id`:
  - block facts (`block_completed`, `block_restarted`): the block's plan;
  - `day_state`: the single contributing plan, or `null` for a combined session;
  - `session_completed`: the plan shared by every block in the fact, or `null` when they span
    several plans.
  The server keeps `own_plan_id/2` unchanged: an owned plan (active or not) is stored, anything else
  is `NULL`, and a fact is never refused because the active set changed.
- **Rationale**: the device knows every block's plan (it is in the load reply) and is the only
  place that knows which blocks a completion counts; today's trust model already lets the device
  name the plan, validated by ownership. One `session_completed` fact per session keeps Progress's
  session count at +1 (SC-006).
- **Alternatives considered**: deriving the link server-side from `plan_blocks` by block id:
  breaks when a block was deleted or moved after the session was loaded (edge case "plan deleted
  while its blocks are open").

## R-08 Progress target across active plans (FR-020)

- **Decision**: `Progress.plan_targets/2` selects `exercise_id, day, position, target_bpm, plan id,
  plan name, plan inserted_at` for blocks of all active plans of the user (≤ 3 × 210 rows), then
  per exercise keeps the max of `{day, position}`, ties broken by plan order (R-03).
- **Rationale**: the tie rule depends on `NameKey` order, which SQL cannot reproduce exactly
  (R-03); the row count is tiny.

## R-09 Plans screen control and accessibility (FR-006, FR-025)

- **Decision**: Each row keeps the text tag "Active" (`plans.status.active`) on active plans and an
  accent border on every active row (03 §23, now plural). The action is one button per row: on an
  inactive plan "Activate" (secondary, accessible name "Activate “%{name}”"), on an active plan
  "Deactivate" (outline, accessible name "Deactivate “%{name}”"). Each success is announced through
  the existing status region ("Plan activated." / "Plan deactivated."), the refusal through the
  error notice. Targets stay ≥ 44 points.
- **Rationale**: the label states the action, the tag states the state as text (not color), and
  the announcement reports the change — no `aria-pressed` on a button whose label changes, which
  would announce a contradictory state.
- **Alternatives considered**: a toggle chip (02 §2.1) with `aria-pressed` and a constant label
  "Active": a new control on a row that otherwise uses buttons, and a second selected-state look on
  the same row as the accent border.

## R-10 Text changes (catalog)

Recorded in [contracts/ui-text.md](./contracts/ui-text.md). Plurals use `ngettext` on the server;
the Practice group heading is the plan name (user text, rendered as plain text, Principle IV).

## R-11 Practice screen grouping (FR-010, SC-007)

- **Decision**: The session block list (03 §5) renders one `<section>` per contributing plan with a
  heading (plan name, level 3) before its items, **only when 2 or more plans contribute**; with one
  plan the list renders exactly as today. Order numbers stay continuous across the session (so
  "block N of M" counts the whole day). `Session` keeps `planId` (single plan or `null`) and gains
  `plans: {id, name}[]`; each `PracticeBlock` gains `planId`.
- Per-plan session-storage keys: `variation_memory.ts` uses the block's `planId`;
  the summary mark key (`engine.ts:173`) uses the session key `planId ?? plans.map(id).join("+")`.

## R-12 Midday changes (FR-016)

No push or PubSub: the Practice LiveView loads once per mount, and the hook keeps its session.
Changes apply on the next `load`. Nothing to build beyond not adding a broadcast; covered by a test
that activates a plan in a second page while Practice is open.

## R-13 Device mirror and queued facts from before the feature

Block ids are UUIDs, unique across plans, and the mirror key (`owner|date|weekday`) is unchanged,
so a single-plan mirror record stays valid as a combined-session record (its entries simply match
the blocks of that plan). Queued facts keep their shape (`plan_id` was already per fact). No
IndexedDB version bump and no migration of device data (consistent with the spec's assumption that
old device state is not migrated).

## R-14 Browser test placement

New specs follow the `e2e/playwright.config.ts` prefixes: `plans-multi-active.spec.ts` → project
and group `plans` (≈143 tests today), `practice-multi-plan.spec.ts` → project and group `practice`
(well under 400). Changed expectations live in existing specs (`plans-two-tabs`, `plan-today`,
`plans-delete`, `practice-plan-change`, `gallery-copy-flow`, `gallery-community-copy`,
`data-export`). No group crosses ~400 tests or ~8 minutes, so `e2e/groups.json` is unchanged.
