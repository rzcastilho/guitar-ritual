# Contract: `language:set` LiveView event

**Feature**: `034-english-interface` | Decisions: [research.md](../research.md) R-03, R-05

Handled in every LiveView of the internal frame (`:frame` and `:plan` live sessions) by the
`handle_event` hook already attached in `FretmonkWeb.FrameHooks.on_mount/4`, next to
`theme:set`. Screen LiveViews need no change.

## Request (client → server)

Sent by the `LanguageControl` hook: `this.pushEvent("language:set", payload, onReply)`.

```json
{ "language": "en-US", "seq": 2 }
```

| Field | Type | Rule |
|---|---|---|
| `language` | string | A code of `Fretmonk.Languages.codes()`; anything else → `ok: false`, nothing written |
| `seq` | integer ≥ 1 | Client counter, echoed unchanged |

The owner is `socket.assigns.current_scope.user`; no user id is accepted (Principle II).

## Reply (server → client)

| Outcome | Reply | Side effects |
|---|---|---|
| Stored | `{"ok": true, "language": "en-US", "seq": 2}` | `users.locale` updated; `current_scope.user` updated; `Gettext.put_locale/2` in the LiveView process |
| Same as stored | `{"ok": true, "language": "pt-BR", "seq": 2}` | none |
| Invalid `language` | `{"ok": false, "seq": 2}` | none |
| Database unavailable / injected `:locale_save` fault | `{"ok": false, "seq": 2}` | none; logged as `locale_save_failed` with `user_id` only |

## Client sequence

1. Apply at once: `document.documentElement.lang = language`; dispatch
   `window` event `fm:language-changed` `{detail: {language, previous}}`; mark the chosen
   option `aria-pressed="true"`; show "saving" after 300 ms.
2. Wait for the reply whose `seq` equals the latest sent.
3. **`ok: true`:** post `{type: "language-changed"}` to the service worker; then rejoin
   the LiveView (`liveSocket.disconnect()` → `liveSocket.connect()`) inside the
   `languageRejoin` window (≤ 5 s) during which the connection state does not show the
   offline banner. The remount renders server text in the new language; form recovery
   (`phx-auto-recover`) restores unsaved input.
4. **Failure** (`ok: false`, push rejected because disconnected, or no reply in 5 000 ms):
   restore the previous `lang`, dispatch `fm:language-changed` again, restore
   `aria-pressed`, and announce `account.language.not_saved` (in the restored language)
   in the control's live region. No rejoin.

## `fm:language-changed` (client-internal event)

Every module that renders catalog text into DOM it owns subscribes on mount and
unsubscribes on destroy, and on the event re-renders labels from its current model
**without** resetting state. Required subscribers: practice engine (`Engine.render()`),
plan board (`Board.render()`), tablature editor, fretboard editor, exercise editor hook,
clip player view, audio player view, save indicators, connection/offline states, theme
control announcements. A Vitest test per module asserts state is unchanged across the
event.

## Test seams (only in builds with `:test_routes`)

| Route | Effect |
|---|---|
| `POST /__test__/account/fail-next-locale-save` | Next `Accounts.update_locale/2` returns `{:error, :db_error}` |
| `POST /__test__/locale/pseudo` | Sets session `"pseudo_locale"`; requests and mounts in that session use `qps-ploc` |
