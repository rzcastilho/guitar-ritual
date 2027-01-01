# Contract: the opening and closing action (team, outside the product)

Decisions: [research.md](../research.md) R-01–R-03, R-07. Data: [data-model.md](../data-model.md) §§ 1–3.

## Invocation

| Where | Open | Close |
|---|---|---|
| Production release | `bin/fretmonk eval 'Fretmonk.Release.open_sales(by: "Name", terms_published: true, test_purchase_passed: true)'` | `bin/fretmonk eval 'Fretmonk.Release.close_sales(by: "Name")'` |
| Dev (Mix) | `mix sales.open --by "Name" --terms-published --test-purchase-passed` | `mix sales.close --by "Name"` |
| ExUnit | `Fretmonk.Billing.Launch.open(by: "t", terms_published: true, test_purchase_passed: true, now: dt)` | `Launch.close(by: "t", now: dt)` |
| Browser specs (test support only) | `POST /test/billing/launch/open` `{by, terms_published, test_purchase_passed}` | `POST /test/billing/launch/close` `{by}` |

No product route, LiveView event or socket message reaches `Fretmonk.Billing.Launch`. A router test
asserts that every route whose controller is `TestSupportController` lives under the `/test` scope
compiled only when `:test_support` is enabled (US2-8).

## `Launch.open(opts) :: result`

Options: `by` (non-blank string, required), `terms_published` (boolean, required `true`),
`test_purchase_passed` (boolean, required `true`: a test purchase of each period and payment method has
worked), `now`
(defaults to `Clock.utc_now/0`).

```elixir
{:opened, %{at: DateTime.t(), kind: :open | :reopen, trials_granted: n, trials_resumed: n,
            announcements_enqueued: n}}
{:already_open, %{since: DateTime.t(), trials_granted: n, announcements_enqueued: n}}
    # n counts only what this run completed (FR-005); 0 on a clean second run
{:refused, [:prices | :seller_name | :cancel_in_product | :terms_statement |
             :test_purchase_statement]}
    # every missing item, in this order; nothing written
```

Effects of `:opened` (one transaction, then the enqueue step): see research R-03. The
`sales_openings` row stores `by`, both statements and the counts.

Output printed by the Mix task / release function (and the exit status of the Mix task):

| Result | Text (en-US, team-facing, not catalogued) | Exit |
|---|---|---|
| opened | `Sales opened at 2027-02-01T12:00:00Z (open). Trials granted: 312. Trials resumed: 0. Announcement emails queued: 312.` | 0 |
| already open | `Sales already open since 2027-02-01T12:00:00Z. Completed now: 0 trials, 0 emails.` | 0 |
| refused | `Refused, nothing changed. Missing: prices, seller_name, cancel_in_product, terms_statement, test_purchase_statement.` (only the missing ones) | 1 |

`mix sales.status` / `Fretmonk.Release.sales_status/0` prints: open or closed, `first_opened_at`,
trials per state, and announcement and ending emails per state (`pending`, `sent`, `failed`) — the
"emails sent or failed" report of FR-006, which is final only after the email jobs ran.

## `Launch.close(opts) :: result`

```elixir
{:closed, %{at: DateTime.t(), trials_paused: n}}
{:already_closed, %{}}
```

Effects: lock `sales_state`, `open = false`, `sales_openings` row `kind: :close`, running trials →
`paused` with `remaining_seconds`, every `users.tier` → `:pro`, broadcast `{:tier_changed, :pro}`
per changed account. Subscriptions are untouched (070/071 keep working).
