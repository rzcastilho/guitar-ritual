# Quickstart: validate "Team Moderation of the Gallery" (040)

Run and validation guide. Behavior lives in
[contracts/team-moderation-api.md](contracts/team-moderation-api.md),
[contracts/contexts.md](contracts/contexts.md), [contracts/ui.md](contracts/ui.md) and
[data-model.md](data-model.md).

## Prerequisites

- Toolchain from `mise.toml` (Erlang 28.5, Elixir 1.20.5, Node 24.23): `mise install`.
- PostgreSQL 18 from `compose.yaml`: `docker compose up --wait db` (returns once `pg_isready`
  passes on `localhost:5432`).
- Dependencies: `mix deps.get`, `npm ci --prefix assets`, `npm ci --prefix e2e` (Playwright
  1.65.2).

## Set up

```bash
mix ecto.migrate      # adds publications.team_prior_status and creates moderation_records
docker compose exec db psql -U postgres -d fretmonk_dev -c "\d moderation_records"
# expected: bigint identity id, no FK on publication_id, FK team_identity_id ON DELETE RESTRICT,
#           triggers moderation_records_no_update / moderation_records_no_delete
docker compose exec db psql -U postgres -d fretmonk_dev \
  -c "DELETE FROM moderation_records"      # expected: ERROR moderation records are permanent
```

Rollback check: `mix ecto.rollback` then `mix ecto.migrate` succeed.

## Automated validation

```bash
mix test test/fretmonk/moderation_test.exs test/fretmonk/publications_test.exs \
         test/fretmonk/templates_test.exs test/fretmonk/accounts_test.exs \
         test/fretmonk/reports_test.exs
mix test test/fretmonk_web/controllers/team_moderation_controller_test.exs \
         test/fretmonk_web/controllers/team_template_controller_test.exs \
         test/fretmonk_web/live/plan_team_withdrawn_live_test.exs \
         test/fretmonk_web/live/plans_live_test.exs
(cd e2e && npx playwright test moderation gallery-conformance-audit design-conformance)
mix precommit
```

All must pass. Key expectations:

- `moderation_test.exs`: every transition row of research R-05 with exactly one record each;
  restore keeps title/description/level/topics/content/`published_at`/id byte-identical;
  restore of a deleted-plan publication → `withdrawn_by_author`; immutability triggers; reason
  cleared and record kept after the author's account deletion; team withdraw serialized against
  a concurrent author publish/update/withdraw/plan delete and a gallery copy.
- `publications_test.exs`: block lifted by a block or exercise change, not by note/name/tempo log;
  reverted plan refused under lock with nothing written; republish keeps the id and clears
  `team_prior_status`; rate limit applies.
- `team_moderation_controller_test.exs`: identical 401 body for session-only, missing, malformed,
  unknown, expired and revoked tokens, each with one refused record of the right kind and no token
  bytes in any column; 404 and 422 recorded; `/team/templates` 401 still records nothing.

## Manual walkthrough (dev: author A, reader B, team token T)

Start with `iex -S mix phx.server`. Get a token: `mix team.identity.grant "Ana (moderation)"` →
`export T=grt_…`. `H=http://localhost:4000`.

1. **Withdraw (US1)**: A publishes a plan (037 flow); B copies it. Note its id `P` from
   `/gallery/publications/P`.
   ```bash
   curl -s -X POST $H/team/publications/$P/withdraw -H "authorization: Bearer $T" \
     -H "content-type: application/json" -d '{"reason":"copyright, request received 2026-12-01"}'
   # → {"publication":{"id":P,"state":"withdrawn_by_team"},"outcome":"changed","prior_state":"published",...}
   ```
   B reloads `/gallery` → not listed, not found by search; `/gallery/publications/P` → "plan not
   available"; B's earlier copy on `/plans` is unchanged and practisable. Repeat the curl →
   `"outcome":"no_change"`.
2. **Author notice (US2)**: A opens the plan → "Publication withdrawn by the team" with "change
   the plan first", no "Publish to gallery", no "Published". `/plans` row shows "Withdrawn by the
   team". A edits a block note or renames the plan → still no publish action. A changes a block's
   minutes → the notice says the plan can be published again and "Publish to gallery" appears;
   the form is prefilled with the earlier title/description/level/topics. A reverts the minutes →
   the action disappears again. A changes it again and publishes → same `/gallery/publications/P`
   is back with the new content; the notice is gone.
3. **Reports and restore (US3)**: B reports P (039). Withdraw P again, then:
   ```bash
   curl -s $H/team/publications/$P/reports -H "authorization: Bearer $T"
   curl -s -X POST $H/team/publications/$P/restore -H "authorization: Bearer $T"
   curl -s "$H/team/moderation/records?publication_id=$P" -H "authorization: Bearer $T"
   ```
   Reports list B's report (no email). Restore → `published`, same title and date in the gallery.
   Records list withdraw/read_reports/restore newest first with label "Ana (moderation)".
4. **Refusals (US4)**: call withdraw with no header, with `Bearer grt_bogus`, and (after
   `mix team.identity.revoke <id>`) with T; also while signed in as A in the browser devtools
   (cookie only) → always `401 {"error":"unauthorized"}`, P unchanged. With a fresh token read the
   records → one refused row per attempt with `missing_credential` / `invalid_credential` /
   `revoked_credential`, no label, and the revoked identity's earlier rows still present.
   `/sign-in` and `/plan` with `authorization: Bearer <token>` give no access.
5. **Edge cases**: a ready-made plan key or random UUID as `:id` → `404 publication_not_found`,
   recorded. A reason of 501 characters → `422 reason_too_long`, recorded `invalid_input`, P
   unchanged. A deletes the plan while P is `withdrawn_by_team` → P stays `withdrawn_by_team`;
   restore → `withdrawn_by_author`. A deletes their account → records about P keep id, action,
   outcome, states, label and time, with `reason` `NULL`.

## Pre-merge manual verification (operator)

- Compare the Plan screen in the team-withdrawn states (before and after a counted change) and the
  My plans row with `docs/system-design/screens/plan.png` and `my-plans.png` at 1440 points and
  check at 320 points, both themes; record the result in `06-screens.md`.
- After deploy, run the withdraw/restore recipe of `docs/operations/team-moderation.md` against
  a throwaway publication in production and record it in `docs/operations/go-live-log.md`.
