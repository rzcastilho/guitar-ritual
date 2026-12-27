# Quickstart: Feature-use signals for the team

Validation guide. Contracts: [feature-use-api.md](./contracts/feature-use-api.md),
[team-metrics-feature-use.md](./contracts/team-metrics-feature-use.md),
[client-feature-use.md](./contracts/client-feature-use.md). Data: [data-model.md](./data-model.md).

## Prerequisites

```bash
mise install                      # Erlang, Elixir, Node from mise.toml
docker compose up -d --wait db    # PostgreSQL 18 on localhost:5432 (pg_isready healthcheck)
mix setup                         # deps, database, migrations (adds feature_use_events)
npm --prefix assets ci && npm --prefix e2e ci
```

## Automated checks

| # | Command | Proves |
|---|---|---|
| 1 | `mix test test/fretmonk/metrics/feature_use_test.exs` | write rules: nine names, unknown name ignored, window D−30..D+1 (D+2 and D−31 ignored), duplicate ignored, removed account ignored, row holds only three facts (US1, US2, FR-002/003/008) |
| 2 | `mix test test/fretmonk/metrics/feature_use_metrics_test.exs` | 12 × 9 grid, newest first, zeros, `nil` share with no active account, union for active, half-up rounding (4 of 20 → 20.0, 1 of 3 → 33.3), four existing signals unchanged (US3, SC-005/006) |
| 3 | `mix test test/fretmonk/metrics/anonymization_test.exs test/fretmonk/accounts/delete_account_test.exs` | deleting an account re-keys both tables with one shared random id; past figures equal (US4, SC-007) |
| 4 | `mix test test/fretmonk_web/controllers/feature_use_controller_test.exs` | `204` for stored/duplicate/ignored, `401` signed out, `413` oversized, `503` on the fault seam, account from the session only (FR-005) |
| 5 | `mix test test/fretmonk_web/controllers/team_metrics_controller_test.exs` | `feature_use` member shape; refusal without a valid Team identity or with only a session (FR-012) |
| 6 | `mix test test/fretmonk_web/live/progress_live_test.exs` | viewing the 3rd previous week records nothing; the 4th previous week schedules one `older_history` job; repeated navigation schedules at most one per day |
| 7 | `mix test test/fretmonk_web/controllers/page_controller_test.exs` | privacy page in `pt_BR` and `en` lists the nine features and the audio statement (FR-014) |
| 8 | `npm --prefix assets test -- feature_use` | queue guarantees G1 to G10 (dedupe, owner filter, statuses, backoff, quota failure silent, no pending source) |
| 9 | `npm --prefix assets test -- speed_trainer note_reader recorder audio_controller clip tablature fretboard engine` | each trigger fires once on its use and never on open/view/initial render |
| 10 | `npm --prefix e2e run test:only -- feature-use` | in a browser: speed trainer five times → one row; offline Note Reader → row after reconnect with the day of use; fault seam → recorder works, no message; signed out → no row |
| 11 | `npm --prefix e2e run test:only -- practice-recorder-privacy practice-note-reader-privacy account-delete` | affected existing specs still pass |
| 12 | `npm --prefix e2e run check:groups -- --union` | the new spec runs in exactly one group and no group exceeds 400 tests |
| 13 | `scripts/check.sh fast` | format, warnings, gettext up to date, all ExUnit, typecheck, all Vitest, group check |

## Manual scenario (dev server)

1. `mix phx.server`, sign in with the simulated Google provider, open a practice session, run the
   speed trainer three times. `docker compose exec db psql -U postgres -d fretmonk_dev -c "select
   feature, date from feature_use_events"` → one `speed_trainer` row with today's local date.
2. DevTools → Network offline, start Note Reader: it works, no banner change. Go online: one
   `note_reader` row appears within a minute (SC-009).
3. Open `/progress`, step back four weeks: one `older_history` row; stepping back three: none.
4. `curl -H "Authorization: Bearer $TEAM_TOKEN" localhost:4000/team/metrics | jq .feature_use.weeks[0]`
   → 9 features, the speed trainer and Note Reader counted.
5. Delete the account from the account-deletion screen; the rows remain with a single unknown
   `account_id`, and step 4 shows the same counts.
