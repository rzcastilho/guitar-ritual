# Quickstart: validating account tiers (057-account-tiers)

Validation guide only; design details live in [data-model.md](./data-model.md) and
[contracts/](./contracts/).

## Prerequisites

- Toolchain from `mise.toml` (Elixir 1.20 / OTP 28, Node 24): `mise install`.
- Database: `docker compose up --wait db` (PostgreSQL 18 on localhost:5432, `pg_isready` healthcheck).
- Dependencies: `mix deps.get`, `npm --prefix assets ci`, `npm --prefix e2e ci`.
- Migrate: `mix ecto.migrate` (adds `users.tier`).

## 1. Stored tier (US 1, FR-001, FR-002, FR-018)

```bash
docker compose exec db psql -U postgres -d fretmonk_dev \
  -c "select tier, count(*) from users group by tier;"
```

Expected: one row, `pro`, with the count of all users; no `free`, no NULL.

```bash
docker compose exec db psql -U postgres -d fretmonk_dev \
  -c "update users set tier = 'gold' where false;" \
  -c "\d users"
```

Expected: `\d users` shows `tier ... not null default 'pro'` and the check constraint
`users_tier_check`. An insert or update with any value other than `free`/`pro` is rejected.

Sign in with the local fake Google provider as a new person and as a returning one; re-run the first
query: the new row is `pro`, the returning row is unchanged.

## 2. The one place (US 5, FR-003 to FR-008)

```bash
mix run -e 'IO.inspect(Fretmonk.Entitlements.tiers(), pretty: true)'
```

Expected: Free and Pro side by side with the values of data-model.md § 2, and
`Fretmonk.Entitlements.safety(:blocks_per_day) == 30`.

## 3. Limits unchanged (US 1, US 2, SC-002, SC-003)

In the running app (`mix phx.server`), signed in:
- Activate 3 plans, try a fourth from the plan list, the plan page and a gallery plan: refused with
  "You can have up to 3 active plans. Deactivate one to activate this plan." (and the PT text).
- Add 20 clips and 20 audio links to an exercise, try a 21st: refused as before.
- Add 8 tablatures: the add control stops at 8 with "You've reached the limit of 8 tablatures."

## 4. Export states the tier (US 3, FR-011)

From the account menu, export data; in the downloaded JSON the `account` object holds
`"tier": "pro"` after `"sign_in_provider"`, and `format_version` is `1`.

## 5. Request tampering has no effect (US 4, FR-012)

Covered by ExUnit: each tier-affecting action is called with extra `tier`/`limit` params and a
profile/preference update with `tier: "free"`; results and the stored tier are unchanged.

## Automated checks

| What | Command |
|---|---|
| Entitlements table, safety values, device constants match, single-source guard | `mix test test/fretmonk/entitlements_test.exs test/fretmonk/entitlements_single_source_test.exs` |
| Tier storage, sign-in keeps the tier, changesets ignore `tier` | `mix test test/fretmonk/accounts_test.exs` |
| Plan limits and active-plan message follow the tier | `mix test test/fretmonk/plans_test.exs test/fretmonk/plans test/fretmonk_web/live/plans_live_test.exs test/fretmonk_web/live/plan_live_test.exs test/fretmonk_web/live/gallery_plan_live_test.exs` |
| Clip, audio and tablature limits; team content uses Pro | `mix test test/fretmonk/exercises_test.exs test/fretmonk/exercises test/fretmonk/templates_test.exs test/fretmonk/templates test/fretmonk_web/live/exercise_editor_live_test.exs` |
| Export account section | `mix test test/fretmonk/data_export_test.exs` |
| Device variation cut-off from `data-max-tablatures`, plural message | `npm --prefix assets test -- tablature` |
| Active-plan limit in the browser | `npm --prefix e2e run test:only -- plans-limits plan-limits plans-multi-active gallery-plan` |
| Clips, audio and tablature limits in the browser | `npm --prefix e2e run test:only -- clips-errors audio-errors tablature-variations` |
| Export in the browser | `npm --prefix e2e run test:only -- data-export` |
| Final gate | `scripts/check.sh fast` |

The full browser suite is not run in the session; CI runs it when the `e2e` label is added to the
pull request.
