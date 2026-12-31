# Contract: the sign-in message (066)

Built by `Fretmonk.Accounts.SignInEmail.build/2` (`link`, `locale`) and handed to
`Fretmonk.Reminders.Mailer` by `Fretmonk.Accounts.Workers.DeliverSignInLink`.

## Envelope

| Field | Value |
|---|---|
| To | The normalized address, no display name. |
| From | `SIGN_IN_FROM_EMAIL`, else `REMINDER_FROM_EMAIL`, else `no-reply@<host>`; name "Fretmonk". |
| Subject | catalog `sign_in_email.subject` — "Your Fretmonk sign-in link" / PT equivalent. |
| Postmark stream | `SIGN_IN_MESSAGE_STREAM` (default `outbound`, transactional). |
| Headers | No `List-Unsubscribe` (transactional, not a reminder). Tracking off: `TrackOpens: false`, `TrackLinks: "None"` (Postmark must not rewrite or scan the link). |

## Body (HTML and plain text, same content)

1. Heading: "Sign in to Fretmonk".
2. One button-style link to `https://<host>/auth/email/open?token=<token>` — "Sign in".
3. "This link works once, for 15 minutes."
4. "If you did not ask for it, you can ignore this message."
5. Footer: product name, links to `/terms` and `/privacy` (only other links allowed).

No display name, no account information, no marketing content (FR-010). Identical for addresses with
and without an account (FR-011). Language: the link row's `locale` (the language the browser asked
for at request time) — `en-US` or `pt-BR`, all strings from Gettext domain `default`, no exclamation
marks (FR-035).

## Delivery rules

| Situation | Behavior |
|---|---|
| Link row gone (replaced, used, account deleted) | Job ends `:ok`, nothing sent. |
| `expires_at` passed | `{:cancel, :expired}`, nothing sent (FR-012). |
| Mailer `{:ok, _}` | Done; log `event=sign_in_link outcome=sent`. |
| Temporary error | Retry (backoff 5 s … 60 s), a fresh token each attempt (R-03). |
| Permanent refusal (Postmark 406, 300) | `{:cancel, :rejected}`; log `outcome=dropped`. |
| `NotConfigured` adapter (prod without token) | Temporary error until expiry, then dropped; boot already logged once. |
