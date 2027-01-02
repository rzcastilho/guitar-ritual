# Contract: trial context functions, workers, emails and team figures

Decisions: [research.md](../research.md). Data: [data-model.md](../data-model.md).

## `Fretmonk.Billing.Trials`

| Function | Contract |
|---|---|
| `grant_at_sign_up!(user, now)` | Called inside the account-creation transaction of `Accounts.create_google_user/4` and the email-method creation of `Accounts.EmailSignIn`. Reads `sales_state` `FOR SHARE`; if open, inserts a `running` trial, origin `at_sign_up`, `starts_at = now`, `ends_at = now + trial_days`; `ON CONFLICT DO NOTHING`. Returns `:granted \| :closed \| :exists`. Never called by sign-in method linking (067). |
| `get(scope)` | The account's own trial or `nil`; owner from the scope only. |
| `menu_line(scope, now \\ Clock.utc_now())` | `nil` unless sales open and trial `running`; else `%{days_left: pos_integer, ends_at: DateTime.t(), show_end_date?: boolean}` with `days_left = ceil((ends_at − now)/86 400)`, `show_end_date? = days_left <= 3`. |
| `plans_note(scope)` | `%{ends_at: DateTime.t()}` for a running trial (the plans-page sentence), else `nil`. |
| `announcement(scope)` | `%{ends_at: DateTime.t()}` when sales open, trial `running`, `announced_at` set, `notice_dismissed_at` nil; else `nil` (an announcement never outlives the trial it announces). |
| `dismiss_announcement(scope)` | Sets `notice_dismissed_at` once; idempotent; `:ok`. |
| `record_payment!(user_id, paid_at)` | Called by `Billing.extend_paid_until/2` in the payment transaction: `running → converted`, or `ended → converted` when `paid_at ≤ ends_at + conversion_window`; otherwise no change. |
| `export(user)` | The export map of data-model § 7 or `nil`. |

## `Fretmonk.Billing.Tier`

| Function | Contract |
|---|---|
| `desired(user_id, now)` | The rule of data-model § 5. |
| `apply!(user_id, now)` | Locks the user `FOR UPDATE`, writes `desired/2` when it differs, broadcasts `{:tier_changed, tier}` on 070's per-user topic after commit. Returns the tier. |

`Billing.end_period/2` (070) additionally requires `Tier.desired(user_id, now) == :free` before it
writes Free (FR-017).

## `Fretmonk.Entitlements` additions

`trial_days/0`, `trial_notice_hours/0`, `session_bound_ms/0`, `conversion_window_days/0`,
`email_retry_window_hours/0` (data-model § 4); `for_session(scope, mounted_at)` returns the
mount-time entry (held by the caller) while `now − mounted_at < session_bound_ms()`, else
`for_scope/1`.

## `Fretmonk.Billing.cancel_in_product?/0`

`Application.get_env(:fretmonk, :cancel_in_product, false) == true`; `Sales.openable?/0` and
`Launch.open/1` both use it (one place).

## Workers

| Worker | Queue / schedule | Uniqueness | Effect |
|---|---|---|---|
| `Workers.TrialSweep` | `billing`, cron `* * * * *` | `period: 60` | While open: grant missing, enqueue due ending emails, end trials (research R-06). |
| `Workers.DeliverTrialEmail` | `billing_email` | `keys: [:user_id, :kind]`, `period: :infinity` | Args `user_id`, `kind` (`announcement \| ending_soon`), `first_attempt_at`. Re-checks conditions; sends; sets `<kind>_email_state` to `sent`; on failure retries with backoff until `first_attempt_at + email_retry_window`, then `failed` and `{:cancel, :window_passed}` (FR-025). |

Cron entry added to `config/config.exs` next to `EndPaidPeriods`; `config/test.exs` keeps cron off as
today (tests call `perform_job/2`).

## Emails (`Fretmonk.Billing.TrialEmail`)

Both: to the account's own address, subject and body from Gettext in the account's `locale` at send
time (English when unknown), plain text + HTML as 071's `SubscriptionEmail`, link to
`url(~p"/account/pro")`, no card data, no other person's data, no marketing, no unsubscribe footer
of the reminders feature (service notice).

| Kind | Sent when | Content (FR) |
|---|---|---|
| `announcement` | Enqueued by `Launch.open/1` for each trial granted at opening/reopen (origin `at_opening`) | Sales open; what Free and Pro are (from `Entitlements.comparison/0`); 14 days start today; end date; nothing charged without an explicit purchase; nothing deleted when Pro ends; plans page link (FR-024). |
| `ending_soon` | `TrialSweep` at `ends_at − 72 h` for a `running` trial with no payment | What changes (Pro tools, larger limits stop; extras read-only) and what does not (daily loop, data, export, deletion; nothing deleted); plans page link (FR-023). |

## Team figures (`GET /team/metrics`, 058 `:team_api` pipeline, unchanged auth)

New top-level key added by `Metrics.signals/1` and `TeamMetricsJSON`:

```json
"tiers": {
  "accounts": {"on_trial": 40, "free": 300, "pro_subscribed": 25, "pro_other": 0, "total": 365},
  "trials": {
    "all":          {"decided": 10, "undecided": 40, "converted": 3, "conversion_share": {"available": true,  "percent": "30.0"}},
    "at_opening":   {"decided": 8,  "undecided": 12, "converted": 2, "conversion_share": {"available": true,  "percent": "25.0"}},
    "at_sign_up":   {"decided": 2,  "undecided": 28, "converted": 1, "conversion_share": {"available": true,  "percent": "50.0"}}
  }
}
```

With no decided trials: `"conversion_share": {"available": false, "percent": null}` (never `"0.0"`).
Without a team identity: 401 as today; a signed-in user's session grants nothing. No id, email or name
in the body (FR-034).
