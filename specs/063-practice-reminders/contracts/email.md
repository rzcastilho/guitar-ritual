# Contract: Reminder email (063)

Built by `Fretmonk.Reminders.Email.build/4`, sent by `Fretmonk.Reminders.Mailer` from the
`Deliver` Oban job.

## 1. Envelope and headers

| Field | Value |
|---|---|
| From | `{gettext("reminders.email.from_name"), REMINDER_FROM_EMAIL}` ("Fretmonk") |
| To | the account's `users.email` only (FR-035) |
| Subject | `reminders.email.subject`: "Your practice for today" / Portuguese equivalent |
| `List-Unsubscribe` | `<https://HOST/reminders/off/TOKEN>` |
| `List-Unsubscribe-Post` | `List-Unsubscribe=One-Click` |
| Postmark | `MessageStream` = `POSTMARK_MESSAGE_STREAM`; `TrackOpens: false`; `TrackLinks: "None"`; `Tag: "reminder"` |

## 2. Body (text and HTML parts, same content)

1. Greeting line without the name (`reminders.email.intro`: "Today's practice is waiting.").
2. One line per active plan with blocks today, in plan order: plain-text name, truncated to 60
   characters with "…" (HTML-escaped in the HTML part).
3. Totals line: `ngettext("1 block", "%{count} blocks")` · minutes via the server duration formatter
   `FretmonkWeb.Duration.format_total/1` (04-patterns § 5.3: "45 min" / "1 min" / "0 min" / "1h 05");
   no inline minute text or `ngettext` for minutes.
4. Button (HTML) / line (text) "Open today's practice" → `https://HOST/practice`.
5. Footer: "You receive this because you turned on practice reminders." and the link "Turn off
   reminders" → `https://HOST/reminders/off/TOKEN`.

Never contains: exercise names or instructions, block notes, tempos, streaks, tier text, promotions,
images, tracking (FR-019). Language: `users.locale` read at sending time (FR-017). No string hard-coded.

## 3. Catalog keys

`reminders.email.from_name`, `reminders.email.subject`, `reminders.email.intro`,
`reminders.email.plans_heading`, `reminders.email.blocks` (plural), `reminders.email.totals`,
`reminders.email.open`, `reminders.email.why`, `reminders.email.off`.

## 4. Mailer results mapped by `Deliver`

| Mailer result | Meaning | Day row | Settings |
|---|---|---|---|
| `{:ok, %{id: id}}` | accepted | `sent`, `provider_message_id = id` | — |
| `{:error, {status, %{"ErrorCode" => 406 \| 300}}}` | permanent rejection | `dropped`, `rejected_at` | `rejection_count + 1`; at 3 → off, `stopped_reason: :rejected` |
| any other `{:error, _}`, timeout, raise | temporary | stays `sending` | job retried (≤ 2 h after due) |
