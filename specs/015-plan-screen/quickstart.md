# Quickstart: validate the rebuilt Plan screen

How to prove this feature works end to end. Structure and ids live in
[contracts/ui-plan-screen.md](./contracts/ui-plan-screen.md); events in
[contracts/live-events.md](./contracts/live-events.md); copy in
[contracts/catalog-keys.md](./contracts/catalog-keys.md); selection, formats and stepper rules in
[data-model.md](./data-model.md); decisions in [research.md](./research.md).

## 1. Prerequisites

- Toolchain from `mise.toml` (Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0): `mise install`.
- PostgreSQL 18 as the compose service `db` (`localhost:5432`):
  `docker compose up -d --wait db` (returns once `pg_isready` passes). Inspect data with
  `docker compose exec db psql -U postgres guitar_ritual_dev`.
- Dependencies: `mix deps.get`, `npm --prefix assets ci`, `npm --prefix e2e ci`
  (`@playwright/test` pinned to 1.65.2, the image's browser version).
- No migration in this feature (`mix ecto.migrate` is a no-op for it).

## 2. Run the app

```bash
mix ecto.setup            # first time
mix phx.server            # http://localhost:4000 → sign in with the simulated Google provider → /plan
```

Create the plan from the empty state, create two or three exercises from "Criar novo exercício",
then add them to a few days. Playwright seeds plans through `e2e/support/plans.ts` (`seedPlan`).

## 3. Automated checks (the merge gate)

```bash
scripts/check.sh          # format, compile --warnings-as-errors, gettext up to date, ExUnit, typecheck, Vitest, Playwright
mix precommit             # before finishing
```

Focused runs while iterating:

```bash
mix test test/guitar_ritual_web/live/plan_live_test.exs
mix test test/guitar_ritual_web/catalog_test.exs test/guitar_ritual_web/catalog_coverage_test.exs
npm --prefix assets test -- plan_ stepper exercise_editor catalog
npm --prefix e2e test -- plan- templates-plan practice-today
```

## 4. Scenario → check map

| Spec scenario | Expected outcome | Where it is verified |
|---|---|---|
| US1-1 header | `h1` plan name, `#plan-intro`, `#week-total` "4h 05", `#study-days` "5 de 7", `#practice-today` primary inside the header aside; no "Meus planos". | ExUnit (labels, placement); Playwright `plan-screen.spec.ts` (values after seed of 245 min / 5 days) |
| US1-2 today | Only today's `#day-N-total` ends with "· hoje"; `aria-current="date"` on its header; name unchanged. | Vitest `plan_render.test.ts`; Playwright `plan-today.spec.ts` (updated) |
| US1-3 rest | Empty day: `.plan-rest-label` "Descanso", total "0 min". | Vitest; Playwright |
| US1-4 initial selection | Today `data-selected=true`, its header `aria-pressed=true`; no block pressed; editor shows `#block-panel-empty`. | Vitest; Playwright |
| US1-5 / SC-003 zero shift | Bounding boxes of the next block and the next day are identical before and after selecting a block and a day. | Playwright `plan-screen.spec.ts` |
| US1-6 / SC-004 widths | At 320, 375, 768, 1024, 1440, 1920: `document.documentElement.scrollWidth <= innerWidth`; below 920 card width `#plan-week-card.scrollWidth > clientWidth`; columns stack library-first when narrow. | Playwright (`e2e/support/layout.ts`) |
| US1-7 / SC-007 clamp | A 60-character name in a day column at 1440: `.plan-block-name` height ≤ 2 × line height; `getByRole("button", {name})` with the full name resolves. | Playwright; Vitest (text content full) |
| US1-8 over limit | 245 min: icon + "mais de 4 h" in the total line; 240 min: none. | Vitest; Playwright `plan-limits.spec.ts` |
| US2-1 add-to line | `#library-add-to` "Toque para adicionar em **Sexta**" (`strong`); items named "Adicionar {exercício} a Sexta". | Vitest `plan_library.test.ts`; Playwright `plan-library.spec.ts` |
| US2-2 / SC-002 add | Block appended to Friday and pressed; day/week totals and practice days update; indicator "Salvando…" → "Salvo" within 1 s. | Vitest `plan_board.test.ts`; Playwright |
| US2-3 day change | Pressing another header re-renders the add-to line and clears the block selection. | Vitest; Playwright |
| US2-4 full day | 30 blocks: nothing added, `#plan-alert` day-full message. | Playwright `plan-limits.spec.ts` |
| US2-5 no results | Chip/search with no match: "Nenhum exercício com esse filtro." + `#library-clear-filters`; chips `aria-pressed`, "Todas" first. | ExUnit; Playwright |
| US3-1 empty editor | Only `#block-panel-empty`. | Vitest; ExUnit not applicable (client-rendered) |
| US3-2 editor content | Context, heading, actions in order (Remove last, outline), rule, three steppers, metronome chip, notes. | Vitest `plan_render.test.ts` (DOM order); Playwright |
| US3-3 / SC-006 limits | Start 240 → `#block-start-bpm-stepper-increase` disabled, value 240; likewise 40, duration 5/120, target 40/240. | Vitest `plan_board.test.ts` + `stepper.test.ts`; Playwright `plan-block.spec.ts` |
| US3-4 independent tempos | Start 130 / target 120 accepted and stored after reload. | Vitest; Playwright |
| US3-5 duration step | 15 → 20: meta "20 min · …", day and week totals update, indicator confirms. | Vitest; Playwright |
| US3-6 move/duplicate | Week reflects change; moved block or copy pressed; its day selected; persisted after reload. | Vitest; Playwright `plan-reorder.spec.ts` |
| US3-7 remove | Immediate, no dialog; totals update; editor empty prompt; day stays selected; focus on `#day-N-select`. | Vitest; Playwright |
| US3-8 unavailable | Monday single block: up/down/prev `aria-disabled` with reason; Sunday next; full destination day. | Vitest; Playwright `plan-reorder.spec.ts` |
| Edge: offline / failed save | Dashed border + " · ainda não salvo"; "Não salvo…" + "Tentar de novo"; nothing lost. | Playwright `plan-resilience.spec.ts` |
| Edge: loading / load failure | Two card skeletons after 300 ms; failure block with "Tentar de novo". | Playwright `system-states-load.spec.ts` (plan cases) |
| SC-005 a11y | axe WCAG 2.x AA zero violations at 320 and 1440 in dark and light; keyboard-only add → step → move → remove. | Playwright `plan-a11y.spec.ts` |
| SC-005 catalog | Client locales key-identical; every plan Gettext id has an `en` msgstr. | Vitest `catalog.test.ts`; ExUnit `catalog_test.exs` |
| 005 regression | Every 005 acceptance scenario still passes (selectors updated, behavior not). | Playwright `plan-*.spec.ts`; ExUnit `plan_live_test.exs`, `plans_test.exs` |

## 5. Pre-merge manual verification (operator, not tasks)

To be listed under `### Pre-merge manual verification` in `tasks.md`; results recorded in the PR
description:

- Compare `/plan` with `docs/system-design/screens/plan.png` at 1440 in the dark theme and once in
  light (spacing, type sizes, selected-day frame, block card, editor layout).
- Screen-reader pass (VoiceOver on macOS Safari or NVDA on Firefox): day headers announce name,
  total, "hoje" and pressed state; a clamped block announces its full name; −/+ announce
  "Diminuir/Aumentar {rótulo}" and become unavailable at limits; unavailable moves read their
  reason.
- Resize a real browser window from 1920 down to 320 and confirm only the week card scrolls
  sideways.
