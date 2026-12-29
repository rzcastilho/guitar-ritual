# Contract: HTTP routes (063)

All routes are added to `lib/fretmonk_web/router.ex`. Page routes get a row in
`docs/system-design/06-screens.md` (registry) and a visit in the runtime conformance audit.

## 1. `GET /account/reminders` — Reminders screen (LiveView)

- Pipeline/live_session: existing `[:browser, :require_authenticated]`, `live_session :frame`
  (same as `/account/export`). Signed-out visitors are sent to `/sign-in` with the return destination.
- Module: `FretmonkWeb.RemindersLive`. UI contract: [ui-reminders.md](./ui-reminders.md) § 1.
- Events (all scoped to `socket.assigns.current_scope`; no id in params):

| Event | Params | Effect | Reply / assigns |
|---|---|---|---|
| `validate` | `%{"reminders" => %{"enabled", "time_of_day"}}` | changeset only | form errors |
| `save` | same | `Reminders.save(scope, attrs, device_zone)` | status announced; form reset to saved |
| `set_enabled` | `%{"value" => "on" \| "off"}` | updates the form only (not saved) | segmented state |
| `use_device_zone` | none | `Reminders.use_zone(scope, device_zone)` | saved zone replaced; announcement |

`device_zone` comes from `get_connect_params(socket)["time_zone"]`, validated; never from event params.

## 2. `GET /reminders/off/:token` — turn off by link (controller, signed out allowed)

- Pipeline `:reminders_off` (new): `accepts ["html"]`, `fetch_session`, `fetch_current_scope` (only for
  the top bar), `put_locale`, `put_root_layout`, `put_secure_browser_headers`, `put_no_store`; no
  `require_authenticated`, no sign-in side effect. Adds `referrer-policy: no-referrer` and
  `x-robots-tag: noindex`.
- Module: `FretmonkWeb.ReminderOffController.show/2`.
- `token` is the URL-safe base64 of 32 bytes. Decode failure or no match → `200` with the neutral page
  ("This link is no longer valid", "Sign in" link). Match → `Reminders.turn_off_by_token/1`, `200` with
  the confirmation page in the account's `locale`. Same response on every repeat (FR-028).
- Never writes the session, never sets a sign-in cookie, never renders account data (FR-029).

## 3. `POST /reminders/off/:token` — one-click unsubscribe (RFC 8058)

- Pipeline `:reminders_one_click` (new): no session, no CSRF, `accepts` any; body
  `List-Unsubscribe=One-Click` (form-encoded) accepted and ignored.
- Module: `FretmonkWeb.ReminderOffController.one_click/2`. Same effect as § 2. Always `200` with an empty
  body, match or not (no account oracle).

## 4. `POST /webhooks/email/postmark` — sending-service reports

- Pipeline `:email_webhook` (new): `accepts ["json"]`, body limit 64 KB, no session.
- Auth: HTTP basic, password compared with `POSTMARK_WEBHOOK_SECRET` via `Plug.Crypto.secure_compare/2`.
  No secret configured → `404`. Wrong or missing credentials → `401`.
- Module: `FretmonkWeb.EmailWebhookController.create/2` → `Reminders.record_report/1`.
- Payloads read (other fields ignored):
  - `{"RecordType": "Bounce", "Type": "HardBounce" | "BadEmailAddress" | "ManuallyDeactivated" | "SpamComplaint", "MessageID": "…"}` → permanent rejection.
  - `{"RecordType": "SpamComplaint", "MessageID": "…"}` → permanent rejection.
  - `{"RecordType": "Delivery", "MessageID": "…"}` → accepted, count reset.
  - any other record or bounce type → ignored.
- Always `200 {}` once authenticated (unknown message ids included), so the service does not retry
  forever; malformed JSON → `400`.

## 5. Practice button target

`GET /practice` (existing). The email links to it with no query string. A signed-out visitor goes
through the existing `require_authenticated` → `/sign-in?return_to=/practice` flow (spec 002).

## 6. Test-only routes (`:test_routes`, never in prod)

Under `scope "/__test__"`, pipeline `:health_json`:

| Route | Effect |
|---|---|
| `POST /__test__/reminders/clock` `{"now": ISO8601 \| null}` | fixes `Fretmonk.Clock` to `now` (null restores) |
| `POST /__test__/reminders/dispatch` | runs `Dispatch` and every enqueued `Deliver` job inline; returns `{"sent": n}` |
| `POST /__test__/reminders/mailbox/fail` / `…/recover` | fake mailbox temporary failure on/off |
| `POST /__test__/reminders/mailbox/reject` `{"email"}` | fake mailbox permanently rejects that address |
| `GET /__test__/reminders/mailbox` / `DELETE` | delivered emails (`to`, `subject`, `text`, `html`, `headers`) / clear |
| `POST /__test__/reminders/report` `{"record_type", "type", "message_id"}` | posts a webhook payload through `Reminders.record_report/1` |
