# Quickstart: Ready-made Plans Gallery

**Feature**: `011-ready-made-plans-gallery` | **Plan**: [plan.md](./plan.md) | Contracts:
[team-api](./contracts/team-api.md), [contexts](./contracts/contexts.md),
[ui-gallery](./contracts/ui-gallery.md) | Data: [data-model.md](./data-model.md)

Validation guide: how to prove the feature works end to end. It contains no implementation.

## Prerequisites

```bash
mise install                    # Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0 (mise.toml)
docker compose up -d --wait db  # PostgreSQL 18 on localhost:5432, returns once pg_isready passes
mix setup                       # deps, ecto.create/migrate (includes create_gallery_plans), assets
npm --prefix assets ci && npm --prefix e2e ci   # @playwright/test pinned to 1.65.2
```

Database inspection uses the container, never a host client:
`docker compose exec db psql -U postgres guitar_ritual_dev`.

## 1. Full automated gate

```bash
scripts/check.sh   # format, warnings-as-errors, gettext up to date, ExUnit, tsc, Vitest, Playwright
mix precommit      # before handover
```

Expected: exit code 0.

## 2. Load the starter content through the team operation (US5, FR-015, FR-022)

```bash
mix phx.server &                                   # dev server on http://localhost:4000
mix team.identity.grant "Quickstart"               # prints a grt_… token once
export GUITAR_RITUAL_TEAM_TOKEN=grt_…
mix templates.push                                 # the 5 starter templates (009)
mix content.push                                   # priv/content/plans.json
```

Expected: `plans <key>: loaded` for 6 keys. Running `mix content.push` again prints
`unchanged` for all 6 and writes no record:

```bash
curl -s -H "authorization: Bearer $GUITAR_RITUAL_TEAM_TOKEN" \
  "http://localhost:4000/team/plans/changes?key=pentatonic-starter"
```

Expected: exactly one `load` record with the identity label and a UTC time.

Refusals (each → no change, no record):

```bash
curl -si -X PUT http://localhost:4000/team/content -H 'content-type: application/json' -d '{"plans":[]}'
# 401 {"error":"unauthorized"}  (no token)
mix team.identity.revoke <id>; mix content.push   # 401 after revocation
```

A request with one valid and one invalid plan (e.g. a block with `"duration_minutes": 7`) answers
`422` naming `section: plans`, the plan key and `blocks[i].duration_minutes`; the valid plan is not
loaded (`SELECT count(*) FROM gallery_plans` unchanged).

## 3. Browse, search and filter (US1, US2)

Sign in with the simulated Google provider, open **Galeria** from the main menu.

Expected:
- Section "Do time" with 6 cards, newest first; each shows title, "Do time", level, topics and
  e.g. "4 dias por semana · 80 min por semana".
- Typing "penta" narrows the list without pressing Enter; "tonica" finds nothing; the count
  "N planos" changes and is announced (polite live region).
- Level "Iniciante" + a topic + search combine; "Limpar filtros" restores all 6.
- The address holds `q`, `level`, `topic`; reload keeps the results.
- Signed out, `/gallery` and `/gallery/plans/pentatonic-starter` redirect to sign in.

## 4. Read a plan and an exercise (US3)

Open a card. Expected: title, description, level, topics, totals, Monday–Sunday with blocks in
position order (exercise name, category, duration, tempos, metronome when set), "Descanso" on rest
days, per-day totals, weekly total ("1 h 20 min" format) and the days-with-study count. No edit,
save, delete or copy control. Open a block: template name, category, default duration, tempos,
"Apenas instruções", instructions as plain text, "Voltar ao plano"; no clip player, no
"Personalizar". Back to gallery restores search and filters.

Stale address: `/gallery/plans/does-not-exist` shows "Este plano não está mais disponível" with a
link back to the list.

## 5. Empty Plan screen (US4)

Sign in as a user with no plan and open **Plano**. Expected: "Escolher um plano pronto" (opens
`/gallery#gallery-team`) and "Criar plano vazio" (creates the plan exactly as before). A user with a
plan never sees this state.

## 6. Updates never touch user data (FR-019, SC-006)

```bash
MIX_ENV=test mix test test/guitar_ritual/team_content_test.exs
```

Expected: after a plan update and a template update, a fixture user's plans, blocks, exercises,
active plan and practice rows are byte-identical (compared before/after); the gallery shows the new
plan content and the new template name; block durations and tempos unchanged; no plan record
written for the template update.

## 7. Performance with 5,000 plans (FR-021, SC-002)

```bash
MIX_ENV=test mix test test/guitar_ritual/gallery/performance_test.exs
npm --prefix e2e exec playwright test gallery-performance
```

Expected: every search, level, topic and combined query returns well under 2 s (server-side
budget 200 ms in ExUnit); in the browser, results update within 2 s of the last keystroke.

## 8. Spec-to-test map

| Spec item | Automated check |
|---|---|
| US1 1–4, FR-001–FR-005, FR-007a, FR-008 | `test/guitar_ritual_web/live/gallery_live_test.exs`; `e2e/tests/gallery-browse.spec.ts` |
| US2 1–5, FR-006, FR-007, FR-012, FR-021 | `test/guitar_ritual/gallery_test.exs` (search rule examples, filters, order); `gallery_live_test.exs`; `e2e/tests/gallery-search.spec.ts`, `gallery-performance.spec.ts` |
| US3 1–4, FR-009–FR-011, FR-023 | `test/guitar_ritual_web/live/gallery_plan_live_test.exs`; `e2e/tests/gallery-plan.spec.ts` |
| US4 1–4, FR-014 | `test/guitar_ritual_web/live/plan_live_test.exs` (extended); `e2e/tests/gallery-entry.spec.ts` |
| US5 1–5, FR-015–FR-019 | `test/guitar_ritual/gallery/plan_input_test.exs`, `test/guitar_ritual/team_content_test.exs`, `test/guitar_ritual_web/controllers/team_content_controller_test.exs`; existing `team_template_controller_test.exs` still green |
| FR-013, FR-024 | `test/guitar_ritual_web/catalog_coverage_test.exs`; `e2e/tests/gallery-a11y.spec.ts` (axe, keyboard, 320/1920 px, reduced motion) |
| FR-020 | `test/guitar_ritual_web/gallery_logging_test.exs` |
| FR-022, SC-009 | `test/guitar_ritual/gallery/starter_content_test.exs` |
