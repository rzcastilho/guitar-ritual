# Quickstart: validate the exercise list and editor screens

How to prove this feature works end to end. Behavior details live in
[contracts/ui-exercise-list.md](./contracts/ui-exercise-list.md),
[contracts/ui-exercise-editor.md](./contracts/ui-exercise-editor.md),
[contracts/live-events.md](./contracts/live-events.md) and
[contracts/catalog-keys.md](./contracts/catalog-keys.md); state machines in
[data-model.md](./data-model.md).

## 1. Prerequisites

- Toolchain from `mise.toml` (Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0): `mise install`.
- PostgreSQL 18 as the compose service `db` (`localhost:5432`):
  `docker compose up -d --wait db` (returns once `pg_isready` passes). Inspect data with
  `docker compose exec db psql -U postgres guitar_ritual_dev`.
- Dependencies: `mix deps.get`, `npm --prefix assets ci`, `npm --prefix e2e ci`
  (`@playwright/test` pinned to 1.65.2, the image's browser version).

## 2. Run the app

```bash
mix ecto.setup            # first time
mix phx.server            # http://localhost:4000, sign in with the simulated Google provider
```

Seed a library from the test routes when running with `MIX_ENV=test` (Playwright does this
through `e2e/support/exercises.ts` and `e2e/support/templates.ts`).

## 3. Automated checks (the merge gate)

```bash
scripts/check.sh          # format, compile --warnings-as-errors, gettext up to date, ExUnit, typecheck, Vitest, Playwright
mix precommit             # before finishing
```

Focused runs while iterating:

```bash
mix test test/guitar_ritual_web/live/exercises_live_test.exs
mix test test/guitar_ritual_web/live/exercise_editor_live_test.exs
mix test test/guitar_ritual_web/catalog_test.exs test/guitar_ritual_web/catalog_coverage_test.exs
npm --prefix assets test -- two_press_delete exercise_editor exercise_list clip_preview clip_view save_indicator
npm --prefix e2e test -- exercises- clips- templates-
```

## 4. Scenario → check map

| Spec scenario | Expected outcome | Where it is verified |
|---|---|---|
| US1-1 rows | Four columns per row; dot + name + "{categoria} · {origem}", "15 min · 96→120 bpm", "1 vídeo"/"Só instruções"; exactly one `.primary-button` (`#new-exercise`). | ExUnit `exercises_live_test.exs`; Playwright `exercises-list.spec.ts` |
| US1-2 search/chips | Typing narrows; chip `aria-pressed` follows `?category=`; pressing the selected chip returns to All. | ExUnit + `exercises-list.spec.ts` |
| US1-3 no result | `#exercises-no-results` sentence + `#clear-filters` outline resets `q` and `category`; no other button. | ExUnit + Playwright |
| US1-4 template row | Template: only `#customize-{id}`; own: `#edit-{id}` + `#delete-{id}`; hand-built `delete_exercise` on a template replies `refused`. | ExUnit; `templates-library.spec.ts` |
| US1-5 / SC-004 widths | 320, 390, 1440, 1920: no sideways scroll; at 390 row columns stack. | `exercises-list.spec.ts` via `e2e/support/layout.ts` |
| US2-1 arm | One press: label "Confirmar exclusão", danger, `aria-label` has the name, focus unchanged, polite announcement, row still present; "usado em N blocos" when N ≥ 1. | Vitest `two_press_delete.test.ts`; Playwright `exercises-delete.spec.ts` |
| US2-2 confirm | Second press deletes (and its blocks), count updates, "Exercício excluído." announced, focus to next row / previous / heading. | ExUnit (stream + counts + blocks gone); Playwright |
| US2-3 revert | Escape, Tab away, click elsewhere, arming another row → back to "Excluir", nothing deleted. | Vitest + Playwright |
| US2-4 failure | Armed `fail-next-delete` or offline: row stays, label back, in-row alert. Nothing queued. | ExUnit (seam) + Playwright (`/__test__/exercises/fail-next-delete`, `context.setOffline`) |
| US3-1 steppers | −/+ by 5 (5–120) and 1 (40–240); disabled at limits; typed value + arrows; summary follows. | Vitest `stepValue`; Playwright `exercises-editor.spec.ts` |
| US3-2 save | "Salvo. Ver exercícios" inline, polite, stays until next input; link returns to the filtered list. | Vitest `save_indicator.test.ts`; Playwright |
| US3-3 invalid | Empty name → message right below `#exercise_name`, focus there. | ExUnit + Playwright |
| US3-4 customize | `?template=` prefilled; Save creates an own copy. | `templates-customize.spec.ts` (updated selectors) |
| US3-6 editor delete | Same two-press on `#delete-exercise`; confirming lands on the list with the notice. | Playwright `exercises-delete.spec.ts` |
| US3-5 width | Editor columns stack form → summary at 390/320, no sideways scroll. | Playwright |
| US4-1 clip rows | Thumbnail 112 × 64 (placeholder when blocked), name, "2:15 – 3:40 · 1:25 de duração", link text `youtube.com/watch?v=…` with `target=_blank rel=noopener noreferrer`, loop chip `aria-pressed`, named remove. | ExUnit component test; `clips-add.spec.ts`, `clips-loop-remove.spec.ts` |
| US4-2 invalid address | Message under `#clip_url`, `aria-invalid`, text in `#clip-alert` (role=alert), focus on the field. | ExUnit + `clips-errors.spec.ts` |
| US4-3 add | New clip in the list, in the selector and in `#summary-videos`. | `clips-summary.spec.ts`, `clips-preview.spec.ts` |
| US4-4 preview | Selector picks; position bar spans the clip ("0:12" / "0:30" example with the fake player); restart; player loop leaves the form clean (no unsaved-changes prompt); speeds 0,5×/0,75×/1×; Open on YouTube at `t={start}s`. | Vitest `clip_preview.test.ts`, `clip_view.test.ts`; `clips-preview.spec.ts` with `fake_youtube_iframe_api.js` |
| US4-5 unavailable | 16:9 kept, "Este vídeo não pode ser tocado aqui." + reason + link; Save still works. | `clips-availability.spec.ts` |
| US4-6 lazy load | No request to the platform script/iframe before play or pick; removing the selected clip selects the first; removing the last hides the preview. | Playwright request log; Vitest |
| SC-005/006/007, FR-020 | axe in dark + light on list and editor states; 44-pt targets (`e2e/support/targets.ts`); every category occurrence has its name; catalog coverage with the `xx` locale and `en` msgstrs present. | `exercises-a11y.spec.ts`, `clips-a11y.spec.ts`, `catalog_coverage_test.exs`, `catalog_test.exs` |

## 5. Pre-merge manual verification (operator; not tasks)

These need a person or the real platform and go under `### Pre-merge manual verification` in
`tasks.md`:

- Visual review of list and editor against `docs/system-design/screens/` in both themes at 1440
  and 390 (spacing, display-face values, chip and danger styles); notes in the PR description.
- Screen-reader pass (VoiceOver or NVDA) of the two-press delete, chip filter, steppers and clip
  errors, confirming announcements are spoken as described; notes in the PR description.
- Real YouTube preview of one public clip: thumbnail loads, nothing loads before pressing play,
  start/loop/end within 1 s (the Principle III clip limit already measured by 007; repeat once
  in the new layout), `clip-player-real.spec.ts` result attached.
- SC-001 and SC-003 (find in < 10 s, create in < 2 min) are usability outcomes observed after
  release, not merge checks.
