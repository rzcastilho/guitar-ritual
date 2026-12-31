# Contract: messages (067)

Both messages use the envelope rules of 066 (`specs/066-email-sign-in/contracts/email.md`): sender
`SIGN_IN_FROM_EMAIL` → `REMINDER_FROM_EMAIL` → `no-reply@<host>`, name "Fretmonk"; stream
`SIGN_IN_MESSAGE_STREAM`; no `List-Unsubscribe`; `TrackOpens: false`, `TrackLinks: "None"`; HTML and
plain text with the same content; every string from Gettext (`en-US`, `pt-BR`), no exclamation
marks, no error codes (FR-042). Delivered through `Fretmonk.Reminders.Mailer`, so tests read them
from the existing capture (`FakeMailbox`, 066 FR-032 test routes).

## 1. "Add this address" link message

Built by `SignInEmail.build/2` when `link.purpose == :add_method`; sent by `DeliverSignInLink`
exactly as a sign-in link (fresh token each attempt, only its hash stored).

| Part | Content |
|---|---|
| To | The normalized address, no display name. |
| Subject | `sign_in_methods.email.add.subject` — "Add this address to Fretmonk". |
| Heading | `sign_in_methods.email.add.heading` — "Add this address as a way to sign in". |
| Button | one link to `https://<host>/auth/email/open?token=<token>` — `sign_in_methods.email.add.button` "Add this address". |
| Lines | "It adds this address as a way to sign in to a Fretmonk account." · "This link works once, for 15 minutes." · "If you did not ask for it, you can ignore this message." |
| Footer | product name; links to `/terms` and `/privacy` only. |

No display name, no account information, nothing that differs with whether the address is held
elsewhere (FR-011, FR-013). Language: the link row's `locale` (the account's language at request,
066 FR-011).

## 2. Change notice

Built by `Fretmonk.Accounts.MethodNoticeEmail.build/1` from a `sign_in_method_notices` row; sent by
`DeliverMethodNotice`.

| Part | Content |
|---|---|
| To | `notice.recipient` — always one of the account's own addresses (FR-032). |
| Subject | `sign_in_methods.notice.subject.added` "A sign-in method was added to your Fretmonk account" / `…subject.removed` "A sign-in method was removed from your Fretmonk account". |
| Body line 1 | `sign_in_methods.notice.added` "%{method} sign-in (%{address}) was added to your account on %{time}." / `…removed` "…was removed from your account on %{time}." — `method` is "Google" or "Email" from the catalog, `address` is `method_email`. |
| Time | `FretmonkWeb.Format.utc_datetime(occurred_at, locale)`: en-US `December 31, 2026, 04:20 UTC`; pt-BR `31 de dezembro de 2026, 04:20 UTC`. Always ends with "UTC". |
| Body line 2 | `sign_in_methods.notice.not_you` "If you did not make this change, open Sign-in methods in your account menu and remove the method you do not know." (plain text, **not a link**). |
| Footer | product name; links to `/terms` and `/privacy` only. |

Forbidden: any link to sign in or act, display name, marketing, the other account's data (FR-030).

## 3. Delivery rules of the notice

| Situation | Behavior |
|---|---|
| Notice row gone (account deleted) | `:ok`, nothing sent. |
| `occurred_at` older than 15 minutes | delete row, `{:cancel, :expired}`, log `outcome=dropped` (FR-031). |
| Mailer `{:ok, _}` | delete row, `:ok`, log `outcome=sent`. |
| Temporary error | `{:error, reason}`; retry with backoff `min(5·2^(n−1), 60)` s. |
| Permanent refusal (Postmark 406, 300) | delete row, `{:cancel, :rejected}`. |

Uniqueness on `notice_id` plus deleting the row before returning `:ok` means a retry after success
finds no row: no duplicate message (FR-031). Logs: `event=sign_in_method_notice outcome=<…>` and
`user_id` only (FR-038). The change never waits for delivery; the screen announces the change, not the
message (FR-031).

## 4. Who gets a notice (FR-029)

| Change | Methods before | Added address | Recipients |
|---|---|---|---|
| Google (g) adds email e | {g} | e | g |
| Google (g) adds email g (own Google address) | {g} | g | none |
| Email (e) adds Google with email g | {e} | g | e |
| Remove email e from {g, e} | {g, e} | — | g, e |
| Remove Google from {g, g'} where g ≡ g' (case) | {g} | — | g (once) |
| Connect a at sign-in (Google account with email a) | {a} | a | none |
