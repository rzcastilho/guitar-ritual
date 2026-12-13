# Contract: server functions

All functions take a `%Fretmonk.Accounts.Scope{}` where a user acts. Ids come from the scope or
the route, never from form params. Every Repo call uses `log: false`.

## 1. `Fretmonk.Reports` (new)

```elixir
@spec change_form(map()) :: Ecto.Changeset.t()
```
A `ReportForm` changeset for `to_form/2` (empty params → no reason, no comment). Used for
`phx-change` validation with `action: :validate` only after the first submit.

```elixir
@spec reported?(Scope.t(), term()) :: boolean()
```
`true` iff a report by `scope.user` exists for that publication id (any publication status).
Malformed id → `false`.

```elixir
@spec submit(Scope.t(), term(), map(), keyword()) ::
        {:ok, Report.t()}
        | {:ok, :already_reported}
        | {:error, Ecto.Changeset.t()}
        | {:error, :unavailable}
        | {:error, :not_found}
        | {:rate_limited, {:minutes, pos_integer()} | {:hours, pos_integer()}}
        | {:error, :failed}
def submit(scope, publication_id, form_params, url: publication_url)
```
Rules in data-model.md § 6. `publication_url` is built by the caller with
`url(~p"/gallery/publications/#{id}")` on the server (never from the client).
`{:error, :failed}` is a database failure (rolled back, nothing written). On `{:ok, %Report{}}`
exactly one `ForwardReport` job is committed with the row.

```elixir
@spec detach_reporter!(Ecto.UUID.t()) :: non_neg_integer()
```
Sets `reporter_id` and `reporter_name` to `NULL` on every report by that user. Called inside the
account-deletion transactions only.

```elixir
@spec log_channel_config() :: :ok
```
Called once from `Fretmonk.Application.start/2`; logs `report_channel_missing` at error level with
`alert: true` when the `Http` channel has no `channel_url` (R-10).

```elixir
@spec payload(Report.t()) :: map()
```
Builds the team-channel body (contracts/team-channel.md) from a report row joined with its
publication's `user_id`. Public for the worker and its tests.

## 2. `Fretmonk.Reports.Channel` (new behaviour)

```elixir
@callback deliver(payload :: map()) :: :ok | {:error, term()}
@spec deliver(map()) :: :ok | {:error, term()}   # dispatches to the configured implementation
```
`Channel.Http`: 2xx → `:ok`; other status → `{:error, {:status, code}}`; Req exception →
`{:error, exception}`; no URL → `{:error, :not_configured}`. `Channel.Simulated`: `:ok` or
`{:error, :simulated}` per config.

## 3. Workers (new)

`Fretmonk.Reports.Workers.ForwardReport` — `use Oban.Worker, queue: :reports, max_attempts:
100_000, unique: [keys: [:report_id], states: [:available, :scheduled, :executing,
:retryable], period: :infinity]`. `perform/1`:

1. Load the report (with publication `user_id`); missing → `:ok`; `forwarded_at` set → `:ok`.
2. `Channel.deliver(Reports.payload(report))`.
3. `:ok` → `UPDATE … SET forwarded_at = now WHERE id = ? AND forwarded_at IS NULL`, return `:ok`;
   `{:error, reason}` → return `{:error, reason}` (Oban retries; reason logged without user text).

`backoff/1`: `min(2^attempt, 600)` seconds + up to 10 % jitter.

`Fretmonk.Reports.Workers.CheckBacklog` — `use Oban.Worker, queue: :default, max_attempts: 1`;
cron every minute. Sweep then alert (research R-07). Log entry when alerting:

```elixir
Logger.error("report_backlog",
  event: "report_backlog", alert: true, count: count, oldest_age_seconds: age)
```
No other metadata.

## 4. Changed functions

- `Fretmonk.Accounts.delete_account/1` and `delete_own_account/1`: call
  `Reports.detach_reporter!(user_id)` in the transaction, before the `users` delete and next to
  `Publications.erase_for_user!/1` (whose cascade removes reports about the user's publications).
- `Fretmonk.Application.start/2`: after `Supervisor.start_link/2` succeeds, call
  `Reports.log_channel_config/0`.
- No change to `Fretmonk.Gallery` or `Fretmonk.Publications` read models: they never read
  `publication_reports` (FR-012, FR-013).

## 5. Test-only controller actions (`:test_routes` builds)

In `FretmonkWeb.TestSupportController`, `health_json` pipeline, scope `/__test__`:

| Method + path | Behavior |
|---|---|
| `POST /reports/channel` | Simulated team endpoint: records the JSON body; answers 200, or 503 while failing. |
| `POST /reports/channel/fail` | Switch the simulated endpoint to 503. |
| `POST /reports/channel/recover` | Switch it back to 200. |
| `GET /reports/channel/deliveries` | `{"deliveries": [...]}`; optional `?publication_id=`. |
| `DELETE /reports/channel/deliveries` | Clear recorded bodies. |
| `POST /reports/age` | Body `{"email": ..., "seconds": n}`: moves that user's reports' `inserted_at` back by `n` seconds (rate-limit spec). |

The recording `Agent` (`FretmonkWeb.TestSupport.ReportChannel`) is started only when
`:test_routes` is compiled in.
