# Quickstart: Visual foundations and app shell

**Feature**: `010-foundations-and-shell` | **Plan**: [plan.md](./plan.md) | Contracts:
[ui-shell](./contracts/ui-shell.md), [styles](./contracts/styles.md),
[static-assets](./contracts/static-assets.md) | Data: [data-model.md](./data-model.md)

This is a validation guide: how to prove the feature works end to end. It contains no
implementation.

## Prerequisites

```bash
mise install                    # Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0 (mise.toml)
docker compose up -d --wait db  # PostgreSQL 18 on localhost:5432; returns once pg_isready passes
mix setup                       # deps, ecto.create/migrate (no new migration in this feature), assets
npm --prefix assets ci && npm --prefix e2e ci   # @playwright/test pinned to 1.65.2
```

No database change: `docker compose exec db psql -U postgres guitar_ritual_dev -c '\dt'` lists
the same tables as before this feature.

## 1. Full automated gate

```bash
scripts/check.sh   # format, warnings-as-errors, gettext up to date, ExUnit, tsc, Vitest, Playwright
mix precommit      # before handover
```

Expected: exit code 0.

## 2. Server and stylesheet checks (ExUnit)

```bash
mix test test/guitar_ritual_web/design_tokens_test.exs      # tokens.css == docs copy; data-theme="dark" on root, error and offline pages; offline inline values == tokens
mix test test/guitar_ritual_web/stylesheet_tokens_test.exs  # no color literal in app.css/fonts.css; no raw length/time inside @tokens-only sections; no legacy --color-* vars
mix test test/guitar_ritual_web/static_fonts_test.exs       # every fonts.css url exists; OFL.txt per family; SOURCES.md SHA-256 match; icon.svg geometry
mix test test/guitar_ritual_web/shell_components_test.exs   # lockup link vs plain text; aria-hidden symbol; nav order + one aria-current; page_header slots
mix test test/guitar_ritual_web/live/frame_test.exs test/guitar_ritual_web/live/account_menu_test.exs test/guitar_ritual_web/navigation_test.exs
mix test test/guitar_ritual_web/catalog_test.exs test/guitar_ritual_web/catalog_coverage_test.exs   # changed values in pt-BR and en; app.name identical in both
MIX_ENV=test mix gettext.extract --check-up-to-date
```

Expected: all pass.

## 3. Browser checks (Playwright, `MIX_ENV=e2e`)

```bash
npm --prefix e2e test -- tests/theme.spec.ts      # US1-1/2: page #14151c, surface #1c1d27, raised #232532; light-OS emulation still dark; accent only on allowed roles
npm --prefix e2e test -- tests/fonts.spec.ts      # US1-3..6, SC-006: families in use, tabular numerals, diacritics + ♭/♯ in-family, other origins blocked, fallback when /fonts is blocked
npm --prefix e2e test -- tests/shell.spec.ts      # US2: lockup → /plan, current item per page (editor → Exercises), account menu open/close/focus, no-photo avatar, panel ≤ min(280, vw−32), tab icon links, sign-in lockup not focusable
npm --prefix e2e test -- tests/states.spec.ts     # US4-1..6: focus ring only under keyboard modality, hover one step, primary +8 %, disabled 0.45 + default cursor, selection rule, 120 ms vs 0 s with reduced motion
npm --prefix e2e test -- tests/layout.spec.ts     # US3, SC-003: 320/375/768/1024/1440/1920 no sideways scroll; container ≤ 1360 centered; 16 px padding ≤ 480; header title left / action right, stacking; 44 px targets
npm --prefix e2e test -- tests/a11y.spec.ts       # US4-7, SC-002: axe (incl. color-contrast) zero violations on the five screens at 1440 and 320
npm --prefix e2e test -- tests/keyboard.spec.ts   # SC-004: skip link, lockup, Plan, Practice, Exercises, account pill, each with the ring
npm --prefix e2e test                              # whole suite: existing 001–009 specs still pass with the new shell
```

Expected: all pass.

## 4. Manual walk-through (dev server)

```bash
mix phx.server   # http://localhost:4000, simulated Google sign-in enabled in dev
```

1. Open `/` signed out: dark page, top bar with the pick + "Guitar Ritual" as plain text (Tab
   skips it), no navigation or account menu.
2. Sign in: the plan opens; "Plano"/"Plan" is the only highlighted nav item; activating the
   lockup reloads `/plan`.
3. Open `/exercises/new`: "Exercícios" is current.
4. Activate the account pill: panel opens under it, right-aligned, focus on "Sair"; Escape closes
   and returns focus to the pill; click outside closes.
5. Resize to 320: top bar wraps onto rows, side padding 16, no sideways scroll; long user names
   end with "…" in the pill.
6. With the OS set to reduced motion, hovering buttons changes color instantly.
7. DevTools → Network, filter "font": only `/fonts/...` from the app's origin.

## 5. Tab icon legibility (manual, required before merge — FR-009)

Regenerate the raster fallback after any change to `priv/static/images/icon.svg`:

```bash
NODE_PATH=e2e/node_modules node scripts/favicon.mjs   # renders icon.svg (light scheme) at 16 and 32 with Playwright Chromium, writes priv/static/favicon.ico (PNG-in-ICO)
```

Check the tab icon at 16 and 32 px on one standard-density and one high-density display, in a
light and a dark browser theme, and record the result below. If it is judged illegible, raise it
at PR review; do not draw an alternative (clarification).

| Display | Density | Browser theme | 16 px legible? | 32 px legible? | Checked by / date |
|---|---|---|---|---|---|
| _to be filled before merge_ | standard | light | | | |
| _to be filled before merge_ | standard | dark | | | |
| _to be filled before merge_ | high (2×) | light | | | |
| _to be filled before merge_ | high (2×) | dark | | | |

> **Status**: not yet recorded. The headless implementation session has no display and port 4000
> is reserved, so neither the dev-server walk-through (§ 4) nor the 16/32 px legibility check could
> be done by a person. Fill the table above before merge (T049).

## 6. Production build

```bash
MIX_ENV=prod mix assets.deploy && ls priv/static/fonts/*/ | head   # digested font files present
docker build -t guitar-ritual:local .                              # image builds without npm and without docs/
```

Expected: `priv/static/assets/css/app-*.css` references digested `/fonts/...-<hash>.woff2`
names; the existing `production_build_test.exs` still passes.
