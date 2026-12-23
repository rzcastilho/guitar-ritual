# Research: Switch Between Active Plans and Choose Their Order

Phase 0 of [plan.md](./plan.md). The Technical Context had no open "NEEDS CLARIFICATION"; the
items below are the design choices the spec leaves to the plan, each checked against the current
code (`lib/fretmonk/plans.ex`, `lib/fretmonk/plans/ledger.ex`, `lib/fretmonk/progress.ex`,
`lib/fretmonk/data_export.ex`, `lib/fretmonk_web/live/plan_live.ex`,
`lib/fretmonk_web/live/plans_live.ex`, `assets/js/leave_guard.ts`).

## R-01 Where the saved order lives

- **Decision**: a nullable integer column `plans.order_position` plus a boolean column
  `users.custom_plan_order` (default `false`, never cast from input). While the flag is `false`,
  plan order is name order (`Plans.plan_order_key/1`) and every `order_position` is `NULL`. Once
  the flag is `true`, every active plan has a position and plan order is `order_position`
  ascending (ties, which the writes never produce, fall back to `plan_order_key/1`). Inactive
  plans always have `NULL`.
- **Rationale**: one column next to `active` keeps the read path a sort on a field already
  loaded with the plan; the user flag remembers "the user has set an order" even when the active
  set becomes empty, so plans activated afterwards still go last (Clarification "What counts as
  the user sets an order": "from then on the stored order is used, including for plans activated
  later"). Positions may have gaps after a deactivation or deletion; only their relative order
  matters, so no renumbering is needed on those paths (FR-014, FR-015).
- **Alternatives considered**:
  - *Only `order_position`, custom iff any active plan has one*: loses the user's choice when
    they deactivate every plan, after which new activations would fall back to name order.
    Rejected for that corner case.
  - *A `plan_orders` row per user with a `uuid[]` of plan ids*: needs clean-up on every delete
    and deactivate plus a read-time reconciliation of ids that no longer exist; no foreign key
    protects the array. Rejected (more moving parts, Principle VI).
  - *Unique index on `(user_id, order_position)`*: a swap would need deferred constraints or a
    temporary value. The per-user row lock already serialises every write (R-03), so the index
    adds no safety. Rejected.

## R-02 The effective order function

- **Decision**: one private sort used by every reader: `Plans.plan_sort_key(plan, custom?)`
  returns `{order_position, plan_order_key(plan)}` when custom and `plan_order_key(plan)`
  otherwise. Public helpers: `list_active_plans/1` (now in effective order),
  `plan_ranks/1` (`%{plan_id => 1..3}` for the active plans) and `custom_plan_order?/1`.
  `list_plans/1`, `list_plan_rows/1`, `active_day_blocks/2`, `default_plan/1` and Progress's
  `plan_targets/2` all read the rank map or the active list instead of calling
  `plan_order_key/1` directly; inactive plans keep `plan_order_key/1` (FR-011: "then inactive
  plans by name, as today").
- **Rationale**: SC-002 demands that five places agree; a single function makes disagreement
  impossible by construction and gives one unit-test target.
- **Alternatives considered**: sorting in SQL with `ORDER BY order_position NULLS LAST` in each
  query. Rejected: the name key is accent-free (`NameKey.normalize/1`, computed in Elixir), so
  name order cannot be expressed in SQL without duplicating that logic.

## R-03 Concurrency and idempotency of a move

- **Decision**: a new `Plans.move_plan(scope, request_id, plan_id, direction)` runs inside
  `Plans.Ledger.run/5` with action `"move"`. The ledger already locks the user row
  (`SELECT 1 FROM users WHERE id = $1 FOR UPDATE`) for every plan write (create, rename,
  activate, deactivate, delete, copy), so a move sees the order the server holds and no other
  plan write can interleave (FR-013, FR-016, SC-004). The migration extends the
  `plan_changes_action_valid` check constraint with `'move'`. A repeated request id replays
  the stored outcome and returns the current order without moving again.
- **Outcomes**: `{:ok, %{order: [plan_id], position: n, count: m, duplicate: bool}}`;
  `{:stale, :inactive}` when the plan is no longer active (the screen re-streams and says the
  list changed); `{:stale, :edge}` when the plan is already first (up) or last (down), which the
  UI never offers, so it can only come from a stale screen; `:gone` for a missing or foreign
  plan (existing not-found message); `{:invalid, ...}` for a malformed request id.
- **First move (FR-006a)**: when `custom_plan_order` is `false`, the move reads the name order,
  applies the swap, writes positions `1..n` to every active plan and sets the flag in the same
  transaction.
- **Alternatives considered**: optimistic "expected order" tokens from the client. Rejected:
  the lock already gives a correct answer, and the spec says the move acts on the server's
  order, not on the client's copy.

## R-04 Keeping the order valid on other writes

- **Decision** (all inside the existing ledger transactions):
  - `activate_plan/3`: when the flag is `true`, set
    `order_position = coalesce(max(order_position of active plans), 0) + 1` together with
    `active: true` (FR-014, acceptance US4-2). The gallery and community "Activate" go through
    `activate_plan/3` already (US4-5).
  - `create_plan/3` (the first plan is created active when none is active): same rule.
  - `deactivate_plan/3`: set `order_position = NULL` with `active: false`.
  - `delete_plan/3`: the row goes; nothing to do.
  - `rename_plan/4`: untouched (FR-015).
- **Rationale**: every path that changes `active` already runs under the user lock, so the
  invariant "each active plan once, no other plan" (FR-016) holds after each transaction.
  A context-level property test runs random sequences of these calls and checks the invariant.
- **Alternatives considered**: a database trigger. Rejected: hides domain rules from the
  context and its tests.

## R-05 Plan switcher shape

- **Decision**: a `<nav id="plan-switcher">` in the Plan screen page header, labelled
  "Active plans", holding one `<.link navigate={~p"/plan/#{id}"}>` per active plan, in plan
  order, drawn as toggle chips (02 §2.1); the shown plan's link carries `aria-current="page"`
  and the visible text mark "Current" next to the name, and uses the selected state
  (`color.bg.selected` with `color.accent.default` border). It renders only when there is at
  least one active plan other than the shown one (FR-001). Names wrap; chips wrap at 320 points.
- **Rationale**: a row of real links needs no JavaScript, is keyboard and touch operable with
  native semantics (FR-005), puts the address in the URL (FR-003: reload and Back work), and
  takes one action to switch (SC-001 allows two). `navigate` (not `patch`) remounts the screen
  so the `PlanBoard` hook loads the new plan from scratch, which guarantees pending edits are
  never applied to it (FR-004). Links are already intercepted by `assets/js/leave_guard.ts`,
  which the board installs while it has unsaved changes, so the existing Stay / Leave anyway
  dialog appears first with no new code (005 FR-015, 010).
- **Alternatives considered**:
  - *A menu button with a popup list*: two actions, needs focus management, Escape handling and
    a new documented component. Rejected (Principle VI, VIII rule 4).
  - *A `<select>` that navigates on change*: changing a select must not navigate (WCAG 3.2.2)
    and the leave guard does not see it. Rejected.

## R-06 Move up / Move down and focus

- **Decision**: each active row in the "My plans" list (03 §23) gets two secondary text buttons,
  "Move up" and "Move down" (`phx-click="move_plan"`, `phx-value-direction`, a fresh
  `request_id` per click as the other row actions), at 44-point targets. They render only when
  two or more plans are active. At the edges the button stays in place with
  `aria-disabled="true"` and a visually hidden description ("Already first" / "Already last"),
  and the server ignores it; this keeps the button the user pressed in the DOM when a plan
  reaches an edge, so focus can stay on it (US2-7, acceptance US2-4 "or is disabled and says
  why"). After a move the list is re-streamed (`reset: true`) and a colocated hook
  `.KeepOrderFocus` on `#plans-list` re-focuses the button id stored on click in `updated()`,
  because moving a focused node in the DOM blurs it. The result is announced through the
  existing `#plans-announcer` live region: "%{name} moved to position %{position} of %{count}".
  That region is `phx-update="ignore"` (the `PlansList` hook writes it for deletes), so the
  server sends the text with `push_event("plans:announce", %{text: ...})` and `.KeepOrderFocus`
  sets it in a `handleEvent` callback; a server render alone would never reach it.
- **Rationale**: matches the block reordering pattern (move up/down, text labels) the spec
  cites; no dragging (FR-008).
- **Alternatives considered**: removing the edge button (FR-007's first reading). Rejected for
  focus loss when the pressed button disappears; the acceptance scenario explicitly allows
  the disabled variant.

## R-07 Practice

- **Decision**: `Plans.active_day_blocks/2` sorts its groups by `plan_ranks/1`. Practice reads
  the groups only on mount (`Fretmonk.Practice` calls `active_day_blocks/2` at load), so an open
  Practice screen is never re-sorted and the new order applies on the next open (FR-012). Saved
  progress is keyed by plan and block ids, not positions, so nothing to migrate. With two or
  more plans active (`Plans.active_count/1 >= 2`), the session header shows a text
  link (02 §6.5) "Change plan order" to `/plans` (FR-010a); it is a plain `navigate` link and
  the session's offline queue keeps its facts (Principle I).
- **Alternatives considered**: a PubSub broadcast to re-sort open sessions. Rejected by
  Decision 5.

## R-08 Progress, export, defaults

- **Decision**: `Progress.plan_targets/2` tie-break uses `plan_ranks/1` instead of
  `plan_order_key/1`. `DataExport` adds `"order_position"` to each plan: the effective rank
  `1..3` from `plan_ranks/1` for active plans, `null` otherwise (FR-019). `default_plan/1`
  stays "first of `list_active_plans/1`", which now returns the effective order (FR-011).
- **Rationale**: one rank source for all consumers (R-02).

## R-09 Browser test placement

- **Decision**: new specs `plan-switcher.spec.ts` and `plans-order.spec.ts` match the `plans`
  project pattern (`/(plan-.*|plans-.*|progress.*)\.spec\.ts$/`); `practice-plan-order.spec.ts`
  matches the `practice` project. No change to `e2e/groups.json`; `check:groups -- --union`
  confirms the `plans` group stays under 400 tests. Targeted runs use
  `npm --prefix e2e run test:only -- <pattern>`.
