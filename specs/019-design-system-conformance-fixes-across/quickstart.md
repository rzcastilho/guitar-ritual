# Quickstart: Validating Design System Conformance Fixes (019)

This guide shows how to prove the feature works. The contracts it checks against are
[contracts/ui-contract.md](./contracts/ui-contract.md) and
[contracts/catalog-keys.md](./contracts/catalog-keys.md). The design decisions are in
[research.md](./research.md).

## 0. Prerequisites

Tool versions come from `mise.toml`: Erlang 28.5.0.9, Elixir 1.20.5-otp-28 and Node 24.23.0.
PostgreSQL 18 runs as the Docker Compose service `db`.

```bash
mise install
docker compose up --wait db          # returns once pg_isready passes on localhost:5432
mix deps.get
npm --prefix assets ci
npm --prefix e2e ci                  # @playwright/test 1.65.2, matching the browser image
MIX_ENV=test mix ecto.reset          # or: mix test runs its own sandboxed setup
```

To inspect the database, run `docker compose exec db psql -U postgres`. No migration is
expected: `mix ecto.migrations` shows nothing new.

## 1. Whole gate

```bash
mix precommit          # format, compile --warnings-as-errors, deps.unlock --unused, test
scripts/check.sh       # + gettext check, Vitest, typecheck, Playwright
```

Expected result: both exit with 0.

## 2. Stylesheet and tokens (FR-002 – FR-006, SC-003, SC-004)

```bash
mix test test/guitar_ritual_web/stylesheet_tokens_test.exs test/guitar_ritual_web/design_tokens_test.exs
```

Expected results:
- The new `@tokens-only` blocks exist: `plan-block-editor`, `practice-legacy`, `clip-player`,
  `landing-layout`, `gallery` and `sign-in-provider`.
- Those blocks contain no raw `px`, `rem`, `em`, `ms` or `s` value outside `@media` preludes.
- No colour literal appears except the Google neutral pair.
- No `practice-button` remains.
- No selected or pressed rule uses an accent fill.
- `assets/css/tokens.css` is identical to `docs/system-design/tokens.css` and contains
  `--gr-size-button-provider: 52px`.

To spot-check by hand:

```bash
grep -n "practice-button" assets/css/app.css assets/js -r            # → no output
grep -n "size-button-provider" assets/css/tokens.css docs/system-design/tokens.json
```

## 3. Server rendering (ExUnit)

```bash
mix test test/guitar_ritual_web/live/plans_live_test.exs \
         test/guitar_ritual/plans/management_test.exs \
         test/guitar_ritual_web/live/plan_live_test.exs \
         test/guitar_ritual_web/plans_logging_test.exs \
         test/guitar_ritual_web/landing_test.exs \
         test/guitar_ritual_web/controllers/page_controller_test.exs \
         test/guitar_ritual_web/live/exercises_live_test.exs \
         test/guitar_ritual_web/live/exercise_editor_live_test.exs \
         test/guitar_ritual_web/exercise_components_test.exs \
         test/guitar_ritual_web/live/gallery_live_test.exs \
         test/guitar_ritual_web/catalog_test.exs test/guitar_ritual_web/catalog_coverage_test.exs \
         test/guitar_ritual_web/navigation_test.exs
```

Expected outcomes:

| Scenario | Expected result |
|---|---|
| `/plans` with 3 plans (one active) | `#plans-list` rows appear in 010 order. Only the active row has `#plans-active-tag-<id>` and no `#plans-activate-<id>`. Each row shows the summary text. |
| Rename, duplicate, activate on `/plans` | Status texts from `plan.status.*`. The list is re-sorted. A duplicate opens `#plans-rename-form-<copy>`. |
| `delete_plan` on the active plan | The row is gone, `#plans-no-active-notice` is shown, and no plan has `active = true`. |
| `delete_plan` on the last plan | `#plans-empty` with `#plans-empty-gallery` and `#plans-empty-scratch` is shown. |
| An action on a plan deleted elsewhere | Flash `plan.not_found`, and the rows reload. |
| 100 plans + `create_plan` | Flash with the `plan.error.limit` text. |
| `/plan` | `#plan-my-plans[href="/plans"]` is present. `#plan-list` and `.plan-header-bar` are absent. `#practice-today .hero-play` is present. |
| `Plans.list_plan_rows/1` | It returns the 010 order with the correct `week_minutes` and `study_days`, and it is owner-scoped. Another user's plans never appear. |
| Landing | 4 facts, 5 FAQ items, `section#plans` with a `/sign-in` CTA, nav `#plans`, and no unbuilt-feature terms. |
| Sign-in | No `page-main-centered`. `#feature-practice .hero-clock` is present. |
| Exercises | `#exercises-intro` is present. The filter chips have no `.category-marker`. `#new-exercise .hero-plus` is present. Editor: `#exercise-info`, top `#back-to-list`, `#cancel-exercise`, `table#summary-material`. |
| Template view | No `flex`, `gap-3`, `min-h-11` or `whitespace-pre-line` class. |
| Gallery | `#gallery-heading` = "Galeria", `#gallery-intro`, `#gallery-empty.empty-state`. |
| pt-BR catalog | `exercise.category.improvisation` = "Improviso", `exercise.category.ear_training` = "Ouvido". |

## 4. Client (Vitest)

```bash
npm --prefix assets run typecheck
npm --prefix assets test -- two_press_delete practice_render practice_material clip_view plan_render catalog
```

Expected results:
- **Two-press delete:** for `data-delete-event="delete_plan"` it pushes `delete_plan` with
  `plan_id` and `request_id` on the second press. Escape and focusout reset it to idle. Exercise
  behaviour is unchanged.
- **Practice header:** shows `#practice-day` (weekday), `#practice-block-count`,
  `#practice-total` and `a#practice-edit-plan[href="/plan"]`. It has no long-date line.
- **Transport buttons:** they contain `.hero-backward`, `.hero-forward` and `.hero-play`, and
  their `aria-label`s are unchanged.
- **Clip chips:** no `.clip-pick-duration` and no `.clip-pick-selected`. The current chip has
  `aria-current="true"`.
- **Clip view, design layout:** renders `.clip-player-poster` before the first play and removes
  it on `playing`. The play button keeps its accessible name.
- **Plan render:** an empty day's total reads "Livre", and its body reads "Descanso".

## 5. Browser (Playwright 1.65.2)

```bash
npm --prefix e2e test -- design-conformance-layout.spec.ts
npm --prefix e2e test -- plans- plan-screen plan-a11y landing sign-in-screen practice-screen \
  practice-midnight practice-leave exercises-list exercises-editor templates-readonly \
  gallery-browse layout theme audit-label-inset
```

Expected results:
- **At 1440 on every screen** (`/`, `/sign-in`, `/plan`, `/plans`, `/practice`, `/exercises`,
  `/exercises/new`, `/gallery`):
  - the brand's left edge is at 40 ± 2
  - the main content box is 1360 ± 2 wide
  - there is no horizontal overflow
  - every target is ≥ 44
- **At 320:** no overflow and every target ≥ 44.
- **`/plan` at 1440:** `#plan-week-card` has no horizontal scroll, all seven days are inside it,
  and no text is clipped.
- **`/` at 1440:** the height of `#landing-card-plan` is about the height of its content (no
  empty stretch).
- **`/exercises` at 1440:** the search field and the chips are on one row.
- **`/sign-in` at 1440:** the content column's x equals the brand's x ± 2, it starts 48 ± 2
  below the header, and the Google button is ≥ 52 tall.
- **Selected state:** each pressed or selected control computes `bg.selected`, an accent
  border and `text.on-selected`, in both dark and light. No non-primary control is
  accent-filled.
- **The moved 010 flows** in the `plans-*` specs pass on `/plans`: create, rename, duplicate,
  activate, two-press delete (active included), last-plan empty state, two tabs, limits,
  performance with 50 plans, and leave-with-unsaved-changes from `/plan` to `/plans`.

## 6. Behaviour-unchanged reruns (Principles I and III)

```bash
npm --prefix e2e test -- practice-timer practice-metronome practice-metronome-timing \
  practice-offline practice-tempo-offline clip-player-real practice-clips
```

Expected result: these all pass unchanged. No timer, metronome, offline-queue or clip-timing
code changes. The video poster only covers the embed before the first play.

## 7. Pre-merge manual verification (not tasks)

These checks are listed under `### Pre-merge manual verification` in `tasks.md`, and the
results are recorded in the PR description:
- Compare each changed screen side by side with its `docs/system-design/screens/*.png` at
  1440 px, in the dark theme: landing, sign-in, plan, my-plans, session, exercise-list,
  exercise-editor and gallery.
- Check each of those screens at 320 px.
- Spot-check the light theme for the selected state and the field-label legibility.
- Listen with a screen reader to the two-press delete on `/plans` (armed name and hint) and to
  the practice transport buttons.
