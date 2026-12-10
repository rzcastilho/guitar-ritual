# Quickstart: Validate the Fretmonk rename

**Feature**: 020-rename-the-application-to-fretmonk | Contracts: [rename-map](./contracts/rename-map.md), [brand-symbol](./contracts/brand-symbol.md), [client-storage](./contracts/client-storage.md), [operator-notes](./contracts/operator-notes.md) | Data: [data-model.md](./data-model.md)

## Prerequisites

- Toolchain from `mise.toml` (`mise install`), Docker Compose, Playwright 1.65.2 browsers (from `.autonomous.toml`).
- `docker compose up -d --wait db` (PostgreSQL 18 on `localhost:5432`).

## 1. Upgrade an existing developer database (US2, FR-011, FR-015)

```bash
# Before checkout: a guitar_ritual_dev database migrated by the old code exists.
docker compose exec db psql -U postgres -c "ALTER DATABASE guitar_ritual_dev RENAME TO fretmonk_dev"
mix ecto.migrations          # expected: all 13 versions "up", none "down"
mix phx.server               # app starts against fretmonk_dev with existing rows
```

Expected: no migration runs; plans, exercises and tempo history created before are visible after signing in again (the old `_guitar_ritual_key` cookie is ignored → one sign-in).

## 2. Full automated gate (SC-004)

```bash
scripts/check.sh
```

Runs, in order: format check, `mix compile --warnings-as-errors`, gettext up-to-date check, `mix test`, client typecheck + Vitest, Playwright e2e, and the new `scripts/check_old_name.sh`. Expected: exit 0, zero warnings.

## 3. Acceptance search (SC-001)

```bash
scripts/check_old_name.sh
git grep -inE "guitar.?ritual" | cut -d: -f1 | sort -u   # inspect: only rename-map.md § 4 paths
```

Expected: the script exits 0; the file list contains only the allowed exceptions.

## 4. Targeted checks

| Scenario | Command | Expected |
|---|---|---|
| Migrations keep versions | `mix test test/fretmonk/migrations_test.exs` | pass |
| Icon geometry and favicon | `mix test test/fretmonk_web/static_fonts_test.exs` | hood (transform, cy 39 r 7), light switch, 2-image ICO |
| Token files identical, `--fm-` only | `mix test test/fretmonk_web/design_tokens_test.exs test/fretmonk_web/stylesheet_tokens_test.exs` | pass |
| Symbol component (reduced ≤ 24, full > 24) | `mix test test/fretmonk_web/shell_components_test.exs` | pass |
| Catalog strings say Fretmonk, both locales | `mix test test/fretmonk_web/catalog_test.exs` | pass |
| Team token env var | `mix templates.push` with no `FRETMONK_TEAM_TOKEN` | raises `set FRETMONK_TEAM_TOKEN` |
| localStorage migration | `npm --prefix assets test -- storage_migration session_owner practice_mute` | old-only / new-only / both / neither pass |
| SW deletes old cache | `npm --prefix assets test -- sw` | `gr-offline-v1` removed on activate |
| IDB keeper | `npm --prefix assets test -- practice_outbox` | `DB_NAME === "guitar-ritual"` |
| Brand on screens | `npm --prefix e2e test -- brand.spec.ts theme.spec.ts landing-layout.spec.ts` | lockup, 56 full hood, titles in both languages |

## 5. Release and image (FR-016)

```bash
MIX_ENV=prod mix release        # produces _build/prod/rel/fretmonk/bin/fretmonk
scripts/release/build_image.sh  # tags fretmonk:<tag>, runs fretmonk-sim-check-* container
```

## 6. Device upgrade (browser, US2 scenario 2–3)

In a Chromium profile used with the old build (has `guitar-ritual-owner`, a `guitar-ritual:metronome:mute-video:<id>` key, queued facts in IndexedDB `guitar-ritual`, cache `gr-offline-v1`), open the new build:

- DevTools → Application → Local Storage: only `fretmonk-owner` and `fretmonk:metronome:mute-video:<id>` remain, with the old values.
- IndexedDB `guitar-ritual` still holds the queued facts; after reconnecting they are delivered once (server rows count unchanged on a second flush).
- Cache Storage: only `fm-offline-v1`.

## 7. Pre-merge manual verification (operator, not a task)

- Compare top bar, landing page (closing panel and footer), sign-in and browser tab with `docs/system-design/screens/` at 1440 and 320 wide, dark and light, pt-BR and en-US.
- Read the PR description: every row of [operator-notes.md § 2](./contracts/operator-notes.md) present.
