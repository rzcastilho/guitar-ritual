# Quickstart: Validate the Design System Conformance Fixes

This guide proves that the feature works. The values being checked are in
[contracts/ui-contract.md](./contracts/ui-contract.md), the audit rules are in
[contracts/conformance-audit.md](./contracts/conformance-audit.md), and the copy is in
[contracts/catalog-keys.md](./contracts/catalog-keys.md).

## 1. Prerequisites

- **Toolchain:** installed from `mise.toml` with `mise install`:
  - Erlang 28.5.0.9
  - Elixir 1.20.5-otp-28
  - Node 24.23.0
- **Database:** PostgreSQL 18 through Docker Compose. `docker compose up -d --wait db` returns
  once `pg_isready` passes. `psql` runs as `docker compose exec db psql -U postgres`.
- **Dependencies:**
  - `mix deps.get`
  - `npm --prefix assets ci`
  - `npm --prefix e2e ci`
  - Playwright 1.65.2 Chromium, from the image.
- **Accounts:** none needed. Tests sign in through the local fake Google provider. No real
  `GOOGLE_CLIENT_ID` or `GOOGLE_CLIENT_SECRET` is needed or used.

## 2. Automated checks

Run these in order. Browser runs are always targeted (`test:only`, which skips project
dependencies). The full suite appears only as the last row.

| # | Command | Proves |
|---|---|---|
| 1 | `mix test test/fretmonk_web/design_tokens_test.exs test/fretmonk_web/stylesheet_tokens_test.exs` | New tokens (`color.bg.scrim`, `radius.landing-card`, `radius.landing-panel`) are consistent across the four files, and no raw value appears in a `@tokens-only` block |
| 2 | `mix test test/fretmonk_web/page_titles_test.exs test/fretmonk_web/catalog_parity_test.exs test/fretmonk_web/catalog_test.exs test/fretmonk_web/catalog_coverage_test.exs` | H2 (every `page_title.*` is translated), the new and changed keys, and no hard-coded text |
| 3 | `mix test test/fretmonk_web/live/progress_live_test.exs test/fretmonk_web/live/exercises_live_test.exs` | M16 and M8: the shared load failure, with groups absent; L24 copy; L6 icon |
| 4 | `mix test test/fretmonk_web/live/plans_live_test.exs test/fretmonk_web/live/plan_live_test.exs test/fretmonk_web/live/publish_plan_live_test.exs` | L10 team wording, M20 secondary Save, L8 DOM order, L21 card, H2 title |
| 5 | `mix test test/fretmonk_web/live/gallery_plan_live_test.exs test/fretmonk_web/live/gallery_report_live_test.exs test/fretmonk_web/landing_test.exs test/fretmonk_web/screen_registry_test.exs` | S2, L18, L19, L23, S5, and the registry still valid |
| 6 | `npm --prefix assets test -- practice_render chords_editor chords_view fretboard_view connection catalog` | M3, M4, L15, L16, S3 (practice render); M9 and M10 (chords); M12 (fretboard flag); L17 (offline text); locale parity |
| 7 | `npm --prefix e2e run test:only -- audit-045-layout` | Every measured value in ui-contract §§ 2–5 at 320, 768, 1440 and 1920 |
| 8 | `npm --prefix e2e run test:only -- gallery-conformance-audit` | D1 (all registry routes, including `/plan/:id/publish/update`; no false danger or transition failures); D10 (radius, spacing and well checks plus the self-test, SC-007); titles in both languages |
| 9 | `npm --prefix e2e run test:only -- chords-layout fretboard-layout landing-layout offline gallery-a11y a11y` | Updated layout expectations and axe A/AA with no violations (SC-008) |
| 10 | `mix precommit` | Compile without warnings, format, and the whole ExUnit suite |
| 11 | `scripts/check.sh` | **Final gate, run once.** Full ExUnit, Vitest and Playwright suites, including `practice-metronome-timing` (no timing change) |

**Expected result:** every command exits 0. Command 8 reports the registry test passing with no
missing route, and 0 soft failures.

## 3. Spot checks in the running app (optional, for the implementer)

These need a dev server and Compose:

```
docker compose up -d --wait db
mix ecto.setup
mix phx.server
```

Then sign in through the dev fake provider and look at:

| Scenario | Steps | Expected |
|---|---|---|
| Dialog | `/exercises/:id`, change a field, click Back | The unsaved-changes dialog is centered on a dimmed backdrop |
| Timer | DevTools at 320 px, open `/practice` | "MM:SS" on one line; Previous, Start and Next on one row |
| Phone navigation | 320 px, `/progress` | The navigation wraps; "Progresso" (current) and "Galeria" are fully visible |
| Load failure | Reached through the Playwright helper `failNextLoad(page, "progress")` (`e2e/support/states.ts`). The seam is test-only, so it is not reachable on the dev server. | The sentence, the advice and a secondary "Tentar de novo" |
| Practice tools | Practice a block with metronome, tuner and recorder | Three bordered wells 16 apart; both "Permitir microfone" buttons are secondary and aligned |

## 4. Pre-merge manual verification

This step is for the operator, not a task. Results are recorded in the PR description.

- Compare each changed screen with its picture at 1440 px, in both themes, and check it at
  320 px. The screens and their pictures:
  - `session.png`, `progress.png`, `plan.png`, `my-plans.png`
  - `exercise-list.png`, `exercise-editor.png`, `gallery.png`, `published-plan.png`
  - `landing.png`, `sign-in.png`
  - the publish and account pages against 06 § 8
  - `/offline`, `/terms`, `/privacy`, the 404 page and the offline banner on `/practice`
    (frame and offline changes from T018, T053 and T031) against the Frame pictures `plan.png`
    (top bar) and `brand.png` (ui-contract §1)
- Read the pt-BR copy on `/progress`, `/`, `/sign-in` and the offline banner for natural wording.
- Listen with a screen reader to one dialog opening, to the report form error, and to the load
  failure on `/progress`.
