# Quickstart: Team Template Exercises

**Feature**: `009-template-exercises` | **Plan**: [plan.md](./plan.md) | Contracts:
[team-api](./contracts/team-api.md), [contexts-delta](./contracts/contexts-delta.md),
[ui-library](./contracts/ui-library.md) | Data: [data-model.md](./data-model.md)

Validation guide: how to prove the feature works end to end. It does not contain implementation.

## Prerequisites

```bash
mise install                    # Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0 (mise.toml)
docker compose up -d --wait db  # PostgreSQL 18 on localhost:5432, returns once pg_isready passes
mix setup                       # deps, ecto.create/migrate (includes add_template_exercises), assets
npm --prefix assets ci && npm --prefix e2e ci   # @playwright/test pinned to 1.65.2
```

Database inspection uses the container: `docker compose exec db psql -U postgres guitar_ritual_dev`.

## 1. Full automated gate

```bash
scripts/check.sh   # format, warnings-as-errors, gettext up to date, ExUnit, tsc, Vitest, Playwright
mix precommit      # before handover
```

Expected: exit code 0.

## 2. Server checks (ExUnit)

```bash
mix test test/guitar_ritual/templates_test.exs                 # apply_batch: load/update/unchanged, full replacement, all-or-nothing, every 422 code, records only on change, display copy + listed (R-02)
mix test test/guitar_ritual/templates/identities_test.exs      # grant/list/revoke, expiry, hash-only storage, revoke isolation
mix test test/guitar_ritual/templates/changes_test.exs         # append-only trigger refuses UPDATE/DELETE; records survive revocation
mix test test/guitar_ritual/templates/starter_content_test.exs # priv/content/templates.json applies cleanly; ≥3 pt templates incl. chromatic-1-2-3-4
mix test test/guitar_ritual/exercises_test.exs                 # list_library order/search/filter/count; update/delete template → {:error, :template}
mix test test/guitar_ritual/exercises_performance_test.exs     # 500 own + 100 templates within 003 limits (SC-007)
mix test test/guitar_ritual/plans_test.exs                     # add_block with template, defaults copied; template update leaves block values
mix test test/guitar_ritual/practice/tempo_entries_test.exs    # tempo log on visible template linked; hidden → unlinked; owner-only reads
mix test test/guitar_ritual_web/controllers/team_template_controller_test.exs  # 401 (none/session/wrong/expired/revoked), 200 results, 422 errors, idempotent resend, changes read
mix test test/guitar_ritual_web/live/exercises_live_test.exs   # badges, invitation vs empty state, "8 of 8"
mix test test/guitar_ritual_web/live/exercise_editor_live_test.exs  # read-only view, guarded events, customize prefill + save + second save updates
mix test test/guitar_ritual_web/live/plan_live_test.exs        # picker includes templates, invitation on Plan
mix test test/guitar_ritual_web/templates_logging_test.exs     # no template text or token in logs
```

## 3. Browser checks (Playwright, `MIX_ENV=e2e` build)

```bash
npm --prefix e2e test -- tests/templates-library.spec.ts    # US1: new user sees templates + invitation; search/filter count
npm --prefix e2e test -- tests/templates-readonly.spec.ts   # US2: no Edit/Delete, editor address shows read-only view
npm --prefix e2e test -- tests/templates-customize.spec.ts  # US3: customize → change to 10 min → save; template intact
npm --prefix e2e test -- tests/templates-plan.spec.ts       # US2: template in a block, practiced, clean tempo logged
npm --prefix e2e test -- tests/templates-update.spec.ts     # US4/US5: team update reaches template and block, not the copy
npm --prefix e2e test -- tests/templates-a11y.spec.ts       # axe, keyboard, 320/1920 px, PT/EN
```

Templates and team tokens in e2e come from a test-only route
(`POST /__test__/team/identities`) and the real `PUT /team/templates`.

## 4. Manual walkthrough (dev server)

```bash
mix team.identity.grant "Dev Team" --days 30     # prints grt_… once
export GUITAR_RITUAL_TEAM_TOKEN=grt_…
mix phx.server &                                 # http://localhost:4000
mix templates.push                               # priv/content/templates.json → 5 × loaded
mix templates.push                               # again → 5 × unchanged, no new records
curl -s -H "Authorization: Bearer $GUITAR_RITUAL_TEAM_TOKEN" \
  "http://localhost:4000/team/templates/changes?key=chromatic-1-2-3-4"   # one "load" by "Dev Team"
curl -s -o /dev/null -w '%{http_code}\n' -X PUT http://localhost:4000/team/templates \
  -H 'content-type: application/json' -d '{"templates":[]}'              # 401 (no token)
```

Then sign in (simulated Google) as a new user:

1. `/exercises` shows 5 rows labeled "modelo", "5 de 5 exercícios", and the invitation.
2. Open "Cromático 1-2-3-4": read-only view, Personalizar + Voltar, no Salvar/Excluir.
3. Personalizar → duration 10 → Salvar → list shows "seu exercício" with 10 min; the template still
   shows its original 5 min; count "6 de 6".
4. `/plan` → add the template to today; `/practice` → run it, log a clean tempo.
5. Edit `priv/content/templates.json` (change chromatic instructions and duration), `mix templates.push`
   → `updated`; reload: template and today's block show the new instructions; block duration and the
   customized copy are unchanged.
6. `mix team.identity.revoke <id>` → next `mix templates.push` fails with 401; the changes endpoint
   (with a new identity) still lists the old records.

## 5. Expected outcomes map

| Spec item | Proven by |
|---|---|
| US1, FR-001/004/005, SC-001 | §2 exercises tests, §3 templates-library |
| US2, FR-006/007/008/022, SC-003/008 | §2 editor/plans/tempo tests, §3 readonly + plan |
| US3, FR-009/010/011, SC-002 | §2 editor test, §3 customize |
| US4, FR-012–016/018/021, SC-004/005 | §2 templates + controller tests, §4 steps |
| US5, FR-017, SC-006 | §3 templates-update, §4 step 5 |
| FR-019 | §2 logging test |
| FR-020 | §3 a11y, catalog coverage test |
| SC-007 | §2 performance test |
