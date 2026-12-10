# Contract: Plan board ↔ `PlanLive` sync protocol delta

Extends `specs/005-weekly-plan/contracts/plan-sync-protocol.md`. Transport and every rule not
listed here are unchanged.

## Board element

```heex
<div id={"plan-board-#{@selected.id}"} class="plan-board" data-plan-id={@selected.id}
     phx-hook="PlanBoard" phx-update="ignore"></div>
```

A different selected plan means a different element id: LiveView destroys the old hook (its
queue dies with it) and mounts a new one. The board reads `data-plan-id` once in `mounted()` and
never changes it (R-05).

## Client → server

### `load` (with reply)

```json
// request
{"plan_id": "uuid"}
// reply
{"status": "ok", "plan": {"id": "uuid", "name": "Repertoire", "active": false, "blocks": [ … 005 block shape … ]}}
{"status": "plan_gone", "message": "This plan was deleted. Your unsaved changes to it were discarded."}
```

`no_plan` is replaced by `plan_gone` (missing, malformed or foreign `plan_id`).

### `change` (with reply)

Every 005 change gains `plan_id`:

```json
{"id": "change-uuid", "plan_id": "uuid", "op": "add", "block_id": "uuid", "exercise_id": "uuid", "day": 3}
```

New reply status:

| `status` | Extra fields | Meaning | Client rule |
|---|---|---|---|
| `plan_gone` | `message` | the plan of this change no longer exists for this user | terminal for the **whole queue**: drop every pending change and debounced notes, show `message` in `#plan-alert`, stop sending, then `pushEvent("refresh_plans", {})` so the server re-renders the list and falls back to the default selection |

All 005 statuses (`ok`, `invalid`, `full`, `unavailable`, `gone`, `retry`) keep their meaning.

### `refresh_plans` (no reply)

Sent by the board after `plan_gone`. The server reloads the list and, when the selected plan no
longer exists, `push_patch(to: ~p"/plan", replace: true)` with the not-found flash.

## Leave guard (`assets/js/leave_guard.ts`)

`navigate` option becomes `navigate?: (href: string, kind: "patch" | "redirect") => void`. On
"Leave anyway" for a link with `data-phx-link="patch"` the guard calls `navigate(href, "patch")`;
the `PlanBoard` hook maps it to `this.js().patch(href)` and `"redirect"` to
`this.js().navigate(href)`. Switching the selected plan with unsaved changes therefore shows the
005 dialog first (FR-014).

## Server rules (`PlanLive`)

- `handle_event("load", %{"plan_id" => id}, socket)` → `Plans.snapshot(scope, id)`; `nil` →
  `plan_gone`.
- `handle_event("change", params, socket)` → `Plans.apply_change(scope, params)`; `:plan_gone` →
  `%{status: "plan_gone", message: gettext("plan.status.plan_deleted")}`.
- Payloads are never logged (unchanged).
