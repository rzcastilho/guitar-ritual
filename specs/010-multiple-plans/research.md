# Research: Multiple Plans and the Active Plan

**Feature**: `010-multiple-plans` | **Plan**: [plan.md](./plan.md) | **Spec**: [spec.md](./spec.md)

Every decision below was taken against the code delivered by 005 (weekly plan), 006 (daily
session) and 009 (template exercises) as it stands on this branch. No `NEEDS CLARIFICATION`
remains. Format: Decision / Rationale / Alternatives considered.

## R-01 — Where the active plan lives

**Decision**: A boolean column `plans.active` (default `false`) with a **partial unique index**
`plans_user_id_active_index ON plans (user_id) WHERE active`. "The user's active plan" is the
row `WHERE user_id = $user AND active`.

**Rationale**: Both invariants of SC-006 become structural: *at most one* active plan is the
partial unique index, and *never someone else's* is automatic because the flag sits on a row that
already carries its own `user_id`. Deleting the active plan leaves the user with no active plan
without any extra statement (FR-010). The `users` table and the `Accounts` context are untouched,
so no cross-context foreign key is added.

**Alternatives considered**:
- `users.active_plan_id` with a composite FK `(active_plan_id, id) → plans(id, user_id)` and
  `ON DELETE SET NULL (active_plan_id)` (PostgreSQL ≥ 15). Also structurally safe, but it adds a
  circular FK between `users` and `plans`, changes the `Accounts.User` schema owned by 002 and
  needs an extra unique index on `plans(id, user_id)`. Rejected as more coupling for the same
  guarantee.
- Plain `users.active_plan_id` FK to `plans(id)`: cannot stop it pointing to another user's plan
  at the database level (only in code). Rejected (FR-003, SC-006).

## R-02 — Serialising plan-management actions per user

**Decision**: Every create, duplicate, rename, delete and activate runs in one transaction that
first takes `SELECT id FROM users WHERE id = $1 FOR UPDATE` (the per-user mutex), then records the
request id, then acts. Activation inside the lock is `UPDATE plans SET active = false WHERE
user_id = $u AND active AND id <> $p` followed by `UPDATE plans SET active = true WHERE id = $p AND
user_id = $u`.

**Rationale**: The plan limit (FR-006a) needs "count then insert" to be atomic across concurrent
requests; activation from two tabs must end with exactly one active plan, last writer wins
(spec Q "Concurrency"); a row lock on the user is the simplest mutex that also blocks a
concurrent delete of the user. Contention is per user only, and plan management is rare. Without
the lock, two concurrent activations would make one transaction fail on the partial unique index
instead of "last activation wins".

**Alternatives considered**: `pg_advisory_xact_lock(hash)` — works, but hash collisions and an
opaque key make it harder to read; `SERIALIZABLE` isolation — requires retry loops in every caller;
`SELECT … FOR UPDATE` on all the user's plans — does not block the insert of a new plan, so the
limit could be exceeded.

## R-03 — Request ids for plan-management actions (FR-016)

**Decision**: Reuse the 005 idempotency ledger `plan_changes` (`id` = request id, `user_id`,
`inserted_at`, pruned after 7 days by `Plans.Workers.PruneChanges`) and add two nullable columns:
`action` (text: `create`, `duplicate`, `rename`, `delete`, `activate`) and `result` (jsonb, the
first reply's identifiers only, e.g. `{"plan_id": "…"}`). Inside the transaction of R-02 the
ledger row is inserted `ON CONFLICT DO NOTHING`; a conflict owned by the same user returns the
stored `result` (`{:ok, …, duplicate: true}`) and does nothing else; a conflict owned by another
user is indistinguishable from not-found. Block changes keep using the same ledger with `action`
and `result` NULL.

**Where the id comes from**: each management control in the Plan screen carries its own UUID,
minted when the control is rendered (`phx-value-request_id` on buttons, a hidden `request_id`
input in forms) and sent back by the browser with the event. Every completed action re-renders
the controls with fresh ids. A double click or a resubmission of the *same* control therefore
repeats the *same* id (applied once), and two deliberate actions always use two controls/renders,
hence two ids (two plans).

**Rationale**: One ledger, one pruning job, one duplicate rule for the whole Plan screen. Storing
the result makes a repeat of `create`/`duplicate` return the plan that was created first instead
of a bare acknowledgement. The ledger holds no names or notes, so it stays safe to keep
(Principle IV).

**Alternatives considered**:
- A TypeScript hook generating `crypto.randomUUID()` per click: a double click produces *two*
  ids, i.e. two plans, unless the hook also debounces — exactly the case FR-016 forbids. Rejected.
- Using the request id as the new plan's primary key: a retry after the plan was deleted would
  re-create it, and rename/delete/activate would still need a ledger. Rejected.
- A separate `plan_requests` table: duplicates the ledger and its pruning job. Rejected.

## R-04 — Selected plan in the address (FR-012d)

**Decision**: Two LiveView routes in the existing `:plan` live session: `live "/plan", PlanLive,
:index` (default selection) and `live "/plan/:id", PlanLive, :show`. Selecting a plan in the list
is a `<.link patch={~p"/plan/#{id}"}>`. `handle_params/3` resolves the selection with
`Plans.get_plan(scope, id)`; a malformed, missing or foreign id puts the not-found flash
(`plan.not_found`) and `push_patch(to: ~p"/plan", replace: true)`. The default selection is the
active plan, otherwise the most recently changed plan (`updated_at DESC, inserted_at DESC, id`).
After create/duplicate the screen patches to the new plan; after deleting the selected plan it
patches to `/plan`.

**Rationale**: Reload, back/forward and a second tab keep the selection with zero server state;
the plain `/plan` address (used by navigation, `/practice`'s link and e2e helpers) keeps working.

**Alternatives considered**: query string `/plan?plan=<id>` (equivalent, less readable);
storing the selection on the user (spec says nothing is stored on the user); session storage in
the browser (lost on new tab).

## R-05 — Board per plan and unsaved changes when switching (FR-005, FR-014)

**Decision**: The `PlanBoard` hook element gets the id `plan-board-<plan_id>` and a
`data-plan-id` attribute. Switching the selected plan replaces the element, so LiveView destroys
the old hook (and its in-memory queue) and mounts a fresh one for the new plan. Every `load` and
every `change` the board sends carries `plan_id` (see
[contracts/plan-sync-protocol-delta.md](./contracts/plan-sync-protocol-delta.md)). The 005 leave
guard already intercepts every link click while the queue is dirty; it is extended to replay a
*patch* link with `this.js().patch(href)` (today it only replays `navigate`). "Stay" keeps the
board and its queue; "Leave anyway" drops the queue exactly as leaving the screen does in 005.

**Rationale**: A change can only ever be sent by the board of the plan it was made in, because the
board's `plan_id` is fixed for its lifetime — the "never applied to another plan" rule holds by
construction. Reusing the 005 guard keeps one warning dialog for every way out of the week.

**Alternatives considered**: one long-lived board that swaps its model on a `plan_id` attribute
change — must keep per-plan queues alive and route replies by plan, much more state for no user
benefit; switching plans without a warning and flushing the queue in the background — conflicts
with the 005 rule that leaving with unsaved changes warns first (FR-014).

## R-06 — Server side of block changes with several plans

**Decision**: `Plans.apply_change/2` reads `"plan_id"` from the change, casts it, and locks the
plan with `WHERE id = $plan AND user_id = $user FOR UPDATE` (replacing the 005 `lock_plan/1` by
user). A missing, malformed or foreign plan returns `:plan_gone`, rolled back before the ledger
row is written, and `PlanLive` replies `{"status": "plan_gone", "message": "<plan.status.plan_deleted>"}`.
The client treats `plan_gone` as terminal for the *whole* queue: every pending change is dropped,
the message is shown, the board stops sending, and the LiveView is asked to refresh the list
(`refresh_plans` event). `fetch_block/2` already filters by `plan_id`, so a block of plan A can
never be changed through plan B.

**Rationale**: FR-014 ("a pending change whose plan was deleted MUST be dropped with a message
saying the plan was deleted") needs a status distinct from block-level `gone`, which drops only
changes about one block.

**Alternatives considered**: resolve the plan from the block id alone — fails for `add` (no
block yet) and hides the plan-deleted case behind a generic `gone`.

## R-07 — Practice uses the active plan (FR-002, FR-011, FR-012a, FR-012b)

**Decision**:
- `Plans.day_blocks/2` and `Plans.day_counts/1` read the **active** plan (`get_active_plan/1`);
  `Practice.open/3` and `open_day/3` therefore build today's session only from the active plan.
  With no active plan they return `:no_plan` as today.
- `PracticeLive.mount/3` asks `Plans.practice_status/1` → `:active | :no_active | :no_plans` and
  renders `#practice-no-plan` (no plans: existing 006 message + link to `/plan`) or the new
  `#practice-no-active-plan` (message + link `#practice-choose-plan` to `/plan#plan-list`).
- `Practice.own_plan_id/2` accepts the fact's `plan_id` when it is **any** of the user's plans
  (`Plans.owns_plan?/2`), active or not; otherwise the fact is stored with `plan_id = NULL`. Facts
  are never rejected for that reason (already the 006 behaviour for foreign ids).
- Day state stays keyed by `(user_id, date, weekday)`. The client already matches saved progress
  by block id (006 FR-9.21, `practice-plan-change.spec.ts`), so after a switch the new plan's
  blocks start pending unless the same block ids were saved; a saved `focus_block_id` that is not
  among the new blocks falls back to the first pending block. A Vitest case pins this for a
  state that belongs entirely to another plan.

**Rationale**: Minimal change to 006: one function swap in `Plans`, one generalised ownership
check in `Practice`, one extra server-rendered state in `PracticeLive`. An already open Practice
screen is not rebuilt (the hook only loads on mount/reconnect).

**Alternatives considered**: keying day state by plan (`user_id, plan_id, date, weekday`) —
would restore the old plan's partial progress when switching back (explicitly not required) at
the price of a migration of 006 data and changes in the outbox; rejected as unneeded complexity.

## R-08 — Deleting a plan (FR-009, FR-010, FR-012)

**Decision**: `Plans.delete_plan/3` deletes the plan row inside the R-02 transaction. Blocks go by
the existing `plan_blocks.plan_id ON DELETE CASCADE`; `practice_sessions.plan_id` and
`practice_day_states.plan_id` are already `ON DELETE SET NULL`; tempo entries have no plan link.
The reply carries `was_active`. No automatic activation of another plan. The confirmation dialog
names the plan and, when it is active, adds `plan.delete.active_note`.

**Rationale**: The 006 schema already anticipated plan deletion; no history row is touched beyond
its nullable link. No name snapshot is stored (spec Clarifications).

**Alternatives considered**: soft delete — spec says "for good (no undo, no trash)".

## R-09 — Duplicating a plan (FR-008)

**Decision**: In one transaction (R-02, limit checked): insert the new plan (`origin: :own`,
`active: false`, name = `gettext("plan.copy_name", name: original)` truncated, see R-11), then
`INSERT INTO plan_blocks (id, plan_id, exercise_id, day, position, duration_minutes, start_bpm,
target_bpm, tools, notes, inserted_at, updated_at) SELECT gen_random_uuid(), $new, exercise_id,
day, position, … FROM plan_blocks WHERE plan_id = $src` (one statement, `gen_random_uuid()` is
built into PostgreSQL 13+). `tools` is a `text[]` value, so the arrays are copied, never shared.
Sessions, day states and tempo entries are not touched.

**Rationale**: Block rows are fully self-contained values (exercise data is joined at read time),
so a row copy gives full two-way independence (SC-003). One statement keeps a 7 × 30-block plan
well under the 2 s budget.

**Alternatives considered**: copying through Ecto structs one by one (N inserts, slower, more
code); reference-sharing ("copy on write") — breaks independence guarantees for no gain.

## R-10 — Creating a plan and the empty state (FR-006)

**Decision**: `Plans.create_plan(scope, request_id, name)` where `name` is the user's text or
`:default` (catalog `plan.default_name`, "My plan" / "Meu plano"). Inside the lock: refuse with
`{:limit, 100}` when the user already holds 100 plans; set `active: true` only when the user has
no active plan. The empty-state button `#create-plan` keeps its one-step behaviour and sends a
request id; the "New plan" action (`#plan-new`) opens the name form `#plan-new-form`.

**Rationale**: Replaces 005's `ON CONFLICT (user_id) DO NOTHING` idempotency (R-09 of 005), which
the new multiple-plan model makes impossible, by the request id of R-03.

## R-11 — Name rules and list order (FR-006, FR-007, FR-018, spec "limits")

**Decision**:
- Names are trimmed (`String.trim/1`), required, at most **100 characters counted as Unicode code
  points** — the unit of the existing `CHECK char_length(name) BETWEEN 1 AND 100`. Validation lives
  in `Plan.name_changeset/2` (casts only `name`), with error keys `plan.error.name_required` and
  `plan.error.name_too_long` (interpolates the limit).
- The copy name is the catalog text `plan.copy_name` ("Copy of %{name}" / "Cópia de %{name}"),
  shortened to 100 code points by dropping whole graphemes from the end (never splitting a
  character) and trimming trailing spaces.
- The list is ordered in Elixir after one query: active first, then `NameKey.normalize(name)`
  (009/003 accent- and case-free key), then `inserted_at`, then `id`. At ≤ 100 rows per user this is
  cheaper than adding and maintaining a stored key column.
- Names are rendered with HEEx interpolation (escaped) and marked `data-user-data`, never logged.

**Alternatives considered**: a stored `name_key` column like exercises — justified for 500+
exercises with search, unnecessary for ≤ 100 plans without search; PostgreSQL `unaccent`
extension — new extension for a sort of 100 rows.

## R-12 — Plan list UI and accessibility (FR-004, FR-012c, FR-017)

**Decision**: A server-rendered `<section id="plan-list" aria-labelledby="plan-list-heading">`
rendered from a LiveView stream (`@streams.plans`, reset after every action because the order and
the active flag change). Each item: a patch link with the plan name (`aria-current="page"` on the
selected one), a text badge "Active" (`plan.active_badge`) on the active plan, and a "Make active"
button (`plan.make_active`, accessible name includes the plan name) on every other plan. Above the
list: "New plan" and, when plans exist but none is active, the notice `#plan-no-active-notice`
(`role="status"`). The header of the selected plan (`#plan-header`) shows its name, either the
"Active plan" text or the "Not active" text plus a "Make active" button (`#plan-make-active`), and
the actions Rename (`#plan-rename`), Duplicate (`#plan-duplicate`), Delete (`#plan-delete`).
"Practice today" (`#practice-today`) always links to `/practice`; when the selected plan is not the
active one its label becomes `plan.practice_today_active` ("Practice today: %{name}") naming the
active plan, and with no active plan it reads `plan.practice_today_choose`. Layout: list as a side
column ≥ 1024 px, stacked above the week below that, with a `max-height` scroll so 100 plans never
push the week off-screen; every control ≥ 44 px. The rename and new-plan forms are inline
`<.form>`s using `<.input>`; delete uses the existing `confirm_dialog` component and `dialog.ts`
(same pattern as the 003 exercise deletion).

**Rationale**: SC-001 (≤ 2 actions to switch: one "Make active" click in the list), FR-011 (one
action when none is active), FR-012c (text, not colour). All server-rendered: no new hook beyond the
leave-guard patch replay.

**Alternatives considered**: a `<select>` switcher — cannot show active state per option
accessibly or host per-plan actions; a separate "Plans" screen — adds navigation steps against
SC-001/SC-002.

## R-13 — Failure handling (FR-016, Principle I)

**Decision**: Each management event in `PlanLive` rescues `DBConnection.ConnectionError` and
`Postgrex.Error` (same as 005 `change_reply`), shows `plan.error.action_failed` ("Could not save.
Check your connection and try again."), and leaves the list as stored (transactions mean nothing is
half-applied). While the socket is down LiveView does not send events; the existing offline
indicator explains it. `:gone` → `plan.not_found` flash + list refresh. `{:limit, n}` →
`plan.error.limit` (interpolates 100, suggests deleting a plan). Plan management is online only
(spec Assumptions); the practice outbox is untouched.

## R-14 — Migration of existing data (FR-013)

**Decision**: One migration `support_multiple_plans`: drop unique index `plans_user_id_index`,
recreate it as a plain index (listing by user), add `active boolean NOT NULL DEFAULT false`,
`UPDATE plans SET active = true` (each user had at most one plan, so the partial unique index is
satisfied), then create `plans_user_id_active_index`. Add `action` and `result` to `plan_changes`.
`down` reverses it (refusing if any user has more than one plan). Names and blocks are untouched.

## R-15 — Exercise deletion across plans (spec Clarification, DR-3)

**Decision**: No code change. `Plans.count_blocks_using_exercise/2` already joins `plans` by
`user_id` (all of the user's plans) and `plan_blocks.exercise_id` cascades on delete. A test with
the exercise in two plans pins the count and the removal.

## R-16 — Performance at 50–100 plans (SC-004, US2 #5)

**Decision**: The list is one indexed query (`plans_user_id_index`) returning ≤ 100 small rows; the
week is the unchanged 005 snapshot of one plan; duplicate is one `INSERT … SELECT`. An ExUnit test
seeds 100 plans and asserts list/activate/duplicate complete within budget; a Playwright spec with
50 seeded plans asserts each action shows feedback in < 2 s.

## R-17 — Dependencies and tooling

**Decision**: No new Hex or npm package, no new service, no Oban job (the existing
`PruneChanges` keeps pruning the ledger). PostgreSQL 18 via `compose.yaml` (`db`); `gen_random_uuid()`
and partial unique indexes are core features. Playwright 1.65.2 already declared.
