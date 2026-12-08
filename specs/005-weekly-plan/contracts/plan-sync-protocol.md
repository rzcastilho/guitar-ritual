# Contract: Plan board ↔ `PlanLive` sync protocol

Transport: LiveView hook events on the `PlanBoard` hook (`id="plan-board"`, `phx-update="ignore"`).
All payloads JSON; no other channel.

## Client → server

### `load` (with reply)

Sent in `mounted()` and `reconnected()`.

```json
// request
{}
// reply
{"status": "ok", "plan": {"id": "uuid", "name": "Meu plano", "blocks": [
  {"id": "uuid", "day": 3, "position": 0, "exercise_id": "uuid",
   "exercise_name": "Escalas maiores", "category": "technique",
   "duration_minutes": 15, "start_bpm": 60, "target_bpm": 120,
   "tools": ["metronome"], "notes": "…"}]}}
// or, when the plan was not found (should not happen once the board is shown)
{"status": "no_plan"}
```

### `change` (with reply)

```json
{"id": "change-uuid", "op": "add", "block_id": "uuid", "exercise_id": "uuid", "day": 3}
{"id": "change-uuid", "op": "duplicate", "block_id": "uuid", "new_block_id": "uuid"}
{"id": "change-uuid", "op": "update", "block_id": "uuid", "field": "duration_minutes", "value": 20}
{"id": "change-uuid", "op": "set_tool", "block_id": "uuid", "tool": "metronome", "on": true}
{"id": "change-uuid", "op": "move", "block_id": "uuid", "direction": "next_day"}
{"id": "change-uuid", "op": "remove", "block_id": "uuid"}
```

Replies (`status` field):

| `status` | Extra fields | Meaning |
|---|---|---|
| `ok` | `block` (for add/duplicate), `duplicate: true` if already applied | confirmed |
| `invalid` | `errors: {field: "translated message"}` | refused value; client reverts the field |
| `full` | `day`, `message` | day has 30 blocks |
| `unavailable` | `message` | move impossible in stored order; client reloads snapshot |
| `gone` | `message` | block/exercise removed elsewhere; client drops the item and later changes that reference it |
| `retry` | `message` | server failure; keep pending, back off |

Messages are translated on the server with Gettext (same keys as the field rules) so the client
shows them verbatim.

## Client rules (`assets/js/plan/sync.ts`)

1. Every user action updates the local model first, then enqueues one change (notes: after 1 s
   idle or on blur; a newer notes value for the same block replaces a not-yet-sent one).
2. At most one change in flight; the next is sent only after a reply.
3. No reply within 10 s, a `retry` reply, or `disconnected()` → the change is *unsaved*: markers on
   the affected block and day (icon + "não salvo"), polite status message; the in-flight change goes
   back to the head of the queue.
4. Resend: immediately on `reconnected()` (after `load` and local re-application of the queue on
   the snapshot) and on `online`; after `retry` while connected with backoff 1, 2, 4, 8, 16, 30, 30… s.
5. `invalid`/`full`/`gone` are terminal: shown, never resent. Changes queued behind a `gone` that
   reference the same block are dropped.
6. When the queue empties, markers clear and the status says "Todas as alterações foram salvas".
7. `isDirty()` = queue non-empty (including a pending notes debounce) → used by the leave guard.

## Server rules (`PlanLive`)

- `handle_event("load", _, socket)` → `{:reply, payload, socket}`.
- `handle_event("change", params, socket)` → `Plans.apply_change(scope, params)` mapped to the reply
  table; `DBConnection.ConnectionError`/`Postgrex.Error` rescued → `retry`. The event payload is never
  logged.
- No broadcast to other tabs (they see the stored state on next load/reconnect, FR-023).
