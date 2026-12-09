# Contract: `theme:set` LiveView event

**Feature**: `011-theme-preference` | Decisions: [research.md](../research.md) R-05, R-12

Handled in every LiveView of the internal frame (`:frame` and `:plan` live sessions) by a
`handle_event` hook attached in `GuitarRitualWeb.FrameHooks.on_mount/4`. The hook halts for
`"theme:set"` and continues for every other event, so screen LiveViews need no change.

## Request (client → server)

Sent by the `ThemeControl` hook with `this.pushEvent("theme:set", payload, onReply)`.

```json
{ "theme": "light", "seq": 3 }
```

| Field | Type | Rule |
|---|---|---|
| `theme` | string | `"system"`, `"dark"` or `"light"`; anything else → `ok: false`, nothing written |
| `seq` | integer ≥ 1 | Client counter; echoed back unchanged; the server does not interpret it |

No user id is accepted: the owner is `socket.assigns.current_scope.user` (FR-016). The existing
`UserAuth` `:require_authenticated` event hook runs first and ends a revoked/expired session before
this handler.

## Reply (server → client)

| Outcome | Reply | Side effects |
|---|---|---|
| Stored | `{"ok": true, "theme": "light", "seq": 3}` | `users.theme` updated; `current_scope.user.theme` updated in the socket assigns |
| Invalid `theme` | `{"ok": false, "seq": 3}` | none |
| Database unavailable / injected `:theme_save` fault | `{"ok": false, "seq": 3}` | none; logged as `theme_save_failed` with `user_id` (no other data) |

## Client-side failure rules

The hook treats all of these as **Not saved**: `ok: false`; `pushEvent` rejected because the
LiveView is not connected; no reply within 5 000 ms. Only the reply whose `seq` equals the latest
sent `seq` may change the indicator.

## Test seam (only in builds with `:test_routes`)

| Route | Effect |
|---|---|
| `POST /__test__/account/fail-next-theme-save` | `FaultInjection.fail_next!(:theme_save)`: the next `Accounts.update_theme/2` raises `DBConnection.ConnectionError` once, which it turns into `{:error, :db_error}` |
