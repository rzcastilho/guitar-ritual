# Quickstart: UI/UX Audit Fixes (018)

**Feature**: `018-ui-ux-audit-fixes-across` | **Plan**: [plan.md](./plan.md) | Contracts:
[ui-contract](./contracts/ui-contract.md), [catalog-keys](./contracts/catalog-keys.md) |
Data: [data-model.md](./data-model.md)

This is a validation guide: how to prove the fixes work end to end. It contains no
implementation.

## Prerequisites

```bash
mise install                    # Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0 (mise.toml)
docker compose up -d --wait db  # PostgreSQL 18 on localhost:5432; returns once pg_isready passes
mix setup                       # deps, ecto.create + migrate (no migration in this feature), assets
npm --prefix assets ci && npm --prefix e2e ci   # @playwright/test pinned to 1.65.2
```

No schema change: `docker compose exec db psql -U postgres guitar_ritual_dev -c '\dt'` lists the
same tables as before.

## 1. Full automated gate (SC-007, FR-027)

```bash
mix gettext.extract --merge     # after template/catalog edits; then review the .po diffs
scripts/check.sh                # format, warnings-as-errors, gettext up to date, ExUnit, tsc, Vitest, Playwright
mix precommit
```

Expected: exit 0, including every pre-existing spec updated as listed in
[research.md](./research.md) (R-08, R-11, R-12, R-13, R-15, R-17).

## 2. Server rendering (ExUnit)

```bash
mix test test/guitar_ritual_web/shell_components_test.exs \
         test/guitar_ritual_web/live/account_menu_test.exs \
         test/guitar_ritual_web/landing_test.exs \
         test/guitar_ritual_web/controllers/page_controller_test.exs \
         test/guitar_ritual_web/public_pages_test.exs test/guitar_ritual_web/theme_pages_test.exs \
         test/guitar_ritual_web/live/plan_live_test.exs \
         test/guitar_ritual_web/live/exercises_live_test.exs \
         test/guitar_ritual_web/live/exercise_editor_live_test.exs \
         test/guitar_ritual_web/exercise_components_test.exs \
         test/guitar_ritual_web/catalog_test.exs test/guitar_ritual_web/catalog_coverage_test.exs \
         test/guitar_ritual_web/stylesheet_tokens_test.exs
```

Expected:

- **Initials and avatar:**
  - `initials/1` follows [data-model § 1](./data-model.md).
  - The account trigger and panel render `.avatar-frame[phx-hook=AvatarFallback]` with the
    initials span (hidden when there is a photo).
  - Without a photo and with a name, the initials are visible. With a blank name, the person
    icon is shown.
- **Landing and sign-in:**
  - The `#landing-hero-title` text contains "ritual," with no space before the comma.
  - `#sign-in-agreement` ends in "privacidade." with no space before the period.
  - Exactly 3 facts (`R$ 0`, `3`, `7`); the FAQ has an eyebrow.
  - Sign-in has `a#brand-lockup[href="/"][aria-label]`. Terms, privacy and offline keep
    `span#brand-lockup`.
- **Legal pages:** the `/terms` and `/privacy` bodies have no "nenhum dado pessoal" and mention
  "nome", "e-mail", "foto" and "áudio".
- **Plan:** `#plan-main` comes before `#plan-library` in the DOM.
- **Exercises list:**
  - `#exercise-search[placeholder]` is set.
  - `#exercise-toolbar` wraps the filter and the count.
  - The delete buttons have `block-action-danger`.
- **Editor:**
  - One instructions label and no `#exercise_instructions_hint`.
  - The duration unit is "min".
  - `#delete-exercise` is last in `.form-actions`.
- **Catalogs:** every new key exists in pt_BR and en, with no bare keys under locale `xx`.

## 3. Client logic (Vitest)

```bash
npm --prefix assets test -- avatar plan_model plan_render plan_board practice_session \
  practice_render practice_engine clip_view clip_preview practice_material catalog
```

Expected:

- **`avatar.test.ts` (new):** an image `error` event, or an already-failed image at mount,
  hides the `img` and reveals the initials. A loaded image is left as is.
- **`formatDuration`:** 45 → "45 min", 65 → "1h 05min", 70 → "1h 10min", 120 → "2h 00min".
- **Block panel:**
  - Children are `block-move-up`, `block-move-down`, `block-move-prev-day`,
    `block-move-next-day`, `block-more`, `block-remove`.
  - The icon buttons have `aria-label` and `title`.
  - The `#block-more` disclosure follows [data-model § 5](./data-model.md): open, Escape, outside
    pointerdown, Duplicate.
  - `#block-remove` has `block-action-danger`.
- **Metronome toggle:** it has the `.tool-toggle-check` icon, and `aria-pressed` toggles.
- **Practice status:**
  - `displayStatus` matches the table in [data-model § 3](./data-model.md).
  - The engine shows "Próximo" on a fresh session, "Em andamento" after start and "Próximo"
    after restart. `data-status` stays `in_progress`.
- **Tools copy:** a block with clips and no tools uses `practice.tools.none_with_video` with the
  `/plan` link.
- **Clip view:**
  - Restart and loop have `outline-button`.
  - The speeds group has `segmented`, and its options have `segmented-option`.
  - `#…-open` has `external-link` and the icon.
  - `#…-loading` has `clip-player-loading`.
- **Clip preview:** `#clip-preview-selector` is absent with 1 clip and present with 2.

## 4. Browser (Playwright 1.65.2, Chromium)

```bash
npm --prefix e2e test -- audit-label-inset audit-fixes
npm --prefix e2e test -- plan-screen plan-a11y plan-reorder plan-limits plan-block \
  practice-screen practice-clips account-menu sign-in-screen shell landing exercises-list
```

Expected:

- **`audit-label-inset.spec.ts`:** at 1440×900 and 390×844, dark and light, on `/`, `/sign-in`,
  `/plan` (block selected, "Mais ações" open), `/practice`, `/exercises`, the editor and the
  account menu open:
  - Every text-labelled button has ≥ 12 px inset on both sides and a single-line label (SC-001,
    SC-002).
  - At 390 px, `#top-bar` is ≤ 120 px tall on `/plan`, `/practice` and `/exercises` (SC-003).
- **`audit-fixes.spec.ts`:**
  - Opening the account menu moves `main` by 0 px (SC-005).
  - The e2e persona's unreachable photo shows "AS"-style initials and no visible broken
    `img` (SC-006).
  - The clip time labels are one line each.
  - `#practice-player-loading` and `#practice-player-title` do not intersect.
  - At 390 px the week is above the library, today's column is inside the `#plan-week-card`
    scrollport, and `scrollY` is unchanged.
  - `#library-category-*` and `#category-chip-*` have `scrollWidth ≤ clientWidth`.
  - `#clip-preview .clip-player` is ≤ 480 px wide.
  - At 1440 px the sign-in logo's left edge is within 1 px of the landing logo's.
  - The landing feature cards leave no orphan row.
- **Updated existing specs** pass: week-first order, the "Mais ações" step before Duplicate,
  "Próximo", "1h 15min", the sign-in lockup link, and 3 facts.

## 5. Behavior unchanged (constitution I, III)

```bash
npm --prefix e2e test -- practice-timer practice-metronome-timing practice-offline \
  practice-clips clip-player-real offline
```

Expected: same results as on `main`. The timer, metronome (≤ 5 ms interval, no drift), clip
start/stop/loop within 1 s and offline queue tests all pass, because no timing code changed.

## 6. Pre-merge manual verification (operator; not tasks)

These go to `### Pre-merge manual verification` in `tasks.md`. Record the results in the PR
description.

- **SC-004 walkthrough:** check landing, sign-in, plan (with and without a selected block),
  practice, exercises, editor, account menu, terms and privacy. Check each in light and dark, at
  1440 and 390 px. Confirm that none of the 30 audit findings of issue #29 can be reproduced.
- **Screen reader:** listen to the account trigger (name with avatar only), the "Mais ações"
  expanded state, the metronome pressed state, the speed segmented state and "Abrir no YouTube
  (abre em uma nova aba)".
- **Copy review:** check the legal copy, facts and tools-panel copy in both languages.
