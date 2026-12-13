# Quickstart: validate "Report a Publication" (039)

Run and validation guide. Behavior lives in [contracts/ui.md](contracts/ui.md),
[contracts/contexts.md](contracts/contexts.md), [contracts/team-channel.md](contracts/team-channel.md)
and [data-model.md](data-model.md).

## Prerequisites

- Toolchain from `mise.toml` (Erlang 28.5, Elixir 1.20.5, Node 24.23): `mise install`.
- PostgreSQL 18 from `compose.yaml`: `docker compose up --wait db` (returns once `pg_isready`
  passes on `localhost:5432`).
- Dependencies: `mix deps.get`, `npm ci --prefix assets`, `npm ci --prefix e2e` (Playwright
  1.65.2).

## Set up

```bash
mix ecto.migrate      # creates publication_reports and report_backlog_alerts
docker compose exec db psql -U postgres -d fretmonk_dev -c "\d publication_reports"
# expected: unique index (publication_id, reporter_id), partial pending index,
#           FKs ON DELETE CASCADE (publication) / SET NULL (reporter)
docker compose exec db psql -U postgres -d fretmonk_dev -c "SELECT * FROM report_backlog_alerts"
# expected: one row, id = 1, alerted_at NULL
```

Rollback check: `mix ecto.rollback` then `mix ecto.migrate` succeed.

## Automated validation

```bash
mix test test/fretmonk/reports_test.exs test/fretmonk/reports/ \
         test/fretmonk/accounts_test.exs
mix test test/fretmonk_web/live/gallery_report_live_test.exs \
         test/fretmonk_web/live/gallery_plan_live_test.exs
(cd e2e && npx playwright test gallery-report gallery-conformance-audit design-conformance)
mix precommit
```

All must pass. Key expectations:

- `reports_test.exs`: one row under concurrent double submit; 11th report in 24 h refused with
  the wait and nothing written; refused attempts not counted; detach on both account-deletion
  paths; cascade on author deletion.
- `forward_report_test.exs`: payload matches contracts/team-channel.md and has no email; 2xx
  sets `forwarded_at`; 500, timeout and transport error leave it `NULL`; a forwarded report is
  not sent again.
- `check_backlog_test.exs`: 10 pending → exactly one `report_backlog` error log with
  `alert: true`; 9 young → none; one older than 1 h → one; re-arms only after both drop.

## Manual walkthrough (dev, two browsers: author A, reader B)

Dev uses the simulated channel: every forwarded report logs `report_forwarded` with the report
id. Start with `iex -S mix phx.server`.

1. **Report (US1)**: A publishes a plan (037 flow). B opens `/gallery/publications/:id` → outline
   "Report" next to "Copy to my account". Press it → panel "Report this plan", no reason
   selected. Send with only a comment → "Choose a reason…", comment kept. Choose "Broken or
   malicious link", type a comment (the remaining count decreases), send → "Report received —
   the team will review this plan"; the header shows "Report sent" (not a button). Reload → still
   "Report sent".
2. **Delivery (US2)**: the dev log shows `report_forwarded` for the report id; in psql,
   `SELECT forwarded_at FROM publication_reports` is set.
3. **Channel down**: restart with `REPORT_CHANNEL_SIMULATE=fail iex -S mix phx.server`, report
   another publication as B → same confirmation; `forwarded_at` stays `NULL`; with 10 pending
   (or one older than 1 hour) the log shows one `report_backlog` error with `alert: true`.
   Restart without the variable → pending reports are forwarded within ~1 minute, oldest first,
   each once.
4. **Not offered (US3)**: A opens their own publication → no "Report", "Yours" tag shown. Any
   user opens a team plan `/gallery/plans/:key` → no "Report". Sign out and open the publication
   address → sign-in page.
5. **Withdrawn while open (US4)**: B opens the panel on a third publication; A withdraws it from
   the Plan screen; B sends → "This plan is no longer available"; no row created.
6. **Nothing visible to the author**: A's Plan screen, `/plans`, the gallery card and the detail
   show no report marker; the publication is still listed, searchable and copyable.
7. **Account deletion**: B deletes their account (`/account/delete`) → B's reports have
   `reporter_id` and `reporter_name` `NULL`; a pending one is forwarded with reporter
   "deleted account". A deletes their account → reports about A's publications are gone.

## Production configuration check

- `REPORT_CHANNEL_URL` (HTTPS) and optional `REPORT_CHANNEL_TOKEN` set in the deployment
  (`docs/operations/report-channel.md`). Boot without `REPORT_CHANNEL_URL` logs one
  `report_channel_missing` error at startup; reporting still works.
- Monitoring watches error-level entries with `alert: true` (`report_backlog`,
  `report_channel_missing`), as for `sign_in_failure_spike`.
