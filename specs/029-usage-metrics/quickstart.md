# Quickstart: validating Usage Metrics (029)

**Feature**: `029-usage-metrics` | Contracts: [team-metrics-api.md](contracts/team-metrics-api.md),
[metrics-context.md](contracts/metrics-context.md) | Model: [data-model.md](data-model.md)

## Prerequisites

```bash
mise install                      # Erlang/Elixir/Node from mise.toml
docker compose up -d --wait db    # PostgreSQL 18 on localhost:5432
mix deps.get
mix ecto.migrate                  # creates usage_events + trigger, backfills existing data
```

## 1. Automated checks (the merge gate)

```bash
mix test test/fretmonk/metrics_test.exs \
         test/fretmonk/metrics \
         test/fretmonk_web/controllers/team_metrics_controller_test.exs \
         test/fretmonk/migrations_test.exs
mix precommit                     # compile --warnings-as-errors, format, full test suite
```

Expected: all green. These cover US1 scenarios 1–6, US2 scenarios 1–5, US3 scenarios 1–2 and
SC-001 – SC-006 (see research.md R-10 for the file-by-file mapping).

## 2. Manual end-to-end walk (local dev)

1. Start the app: `mix phx.server`; sign in with the simulated Google provider at
   `http://localhost:4000/sign-in`.
2. Grant a team identity and keep the printed token:
   `mix team.identity.grant "Metrics check" --days 1`
3. Read the signals:

   ```bash
   curl -s -H "Authorization: Bearer $TOKEN" http://localhost:4000/team/metrics | jq
   ```

   Expected: `growth.months[0].accounts` ≥ 1 (your new account); 12 entries in each list.
4. Complete a practice session on `/practice`, then repeat step 3 within a minute:
   `consistency.weeks[0].sessions` increased by exactly 1 (SC-006). Reloading the page or
   replaying the offline queue does not increase it again.
5. Inspect the stored rows — only four columns, no content (SC-002):

   ```bash
   docker compose exec db psql -U postgres -d fretmonk_dev \
     -c "SELECT * FROM usage_events ORDER BY date DESC LIMIT 5"
   ```
6. Refusals (US2 scenario 5) — each returns `401 {"error":"unauthorized"}`:

   ```bash
   curl -si http://localhost:4000/team/metrics
   curl -si -H "Authorization: Bearer grt_invalid" http://localhost:4000/team/metrics
   # after `mix team.identity.revoke <id>`:
   curl -si -H "Authorization: Bearer $TOKEN" http://localhost:4000/team/metrics
   ```
7. Anonymization (US3): note the figures from step 3, then in `iex -S mix`:

   ```elixir
   user = Fretmonk.Repo.get_by!(Fretmonk.Accounts.User, email: "you@example.com")
   Fretmonk.Accounts.delete_account(user)
   ```

   `SELECT count(*) FROM usage_events WHERE account_id = '<old id>'` returns 0, and step 3 returns
   the same growth / consistency / retention figures as before.
8. Privacy text (FR-011): open `/privacy` in English and Portuguese; the measurement paragraph is
   present in both.

## 3. Backfill re-run check

```bash
mix ecto.rollback --step 1 && mix ecto.migrate
docker compose exec db psql -U postgres -d fretmonk_dev \
  -c "SELECT type, count(*) FROM usage_events GROUP BY type"
```

Counts equal the source records (users; practice sessions; tempo entries minus tombstones;
gallery-origin plans) — no duplicates after re-running.
