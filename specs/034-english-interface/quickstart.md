# Quickstart: validating the English interface (034)

Validation guide; behavior details live in [contracts/](contracts/) and
[data-model.md](data-model.md).

## Prerequisites

```bash
mise install                         # Erlang 28, Elixir 1.20, Node 24 from mise.toml
docker compose up -d --wait db       # PostgreSQL 18 on localhost:5432
mix setup                            # deps, DB, migrations (incl. localize_team_content)
(cd assets && npm ci) && (cd e2e && npm ci)
```

## 1. Server unit and LiveView tests

```bash
mix test test/fretmonk/languages_test.exs              # Accept-Language table (contracts/language-resolution.md)
mix test test/fretmonk/accounts_test.exs               # update_locale/2, first-sign-in language, existing accounts keep pt-BR
mix test test/fretmonk_web/catalog_parity_test.exs     # every key in every language, client catalog files present
mix test test/fretmonk_web/live/language_switch_test.exs   # language:set replies, fault seam, html lang
mix test test/fretmonk_web/language_stub_test.exs      # third language via config only (FR-012)
mix test test/fretmonk/templates_test.exs test/fretmonk/gallery_test.exs test/fretmonk/plans_test.exs  # localize/2, search, copy
```

Expected: all pass. Changing one en msgstr to `""` makes `catalog_parity_test.exs` fail.

## 2. Client tests

```bash
cd assets && npm run typecheck && npm test
```

Expected: catalog parity, pt-BR fallback, formatters (`0.75×`/`0,75×`, `2:32 PM`/`14:32`,
`3rd`/`3ª`), stub `es-ES` formats, and `fm:language-changed` re-render tests for each
subscriber pass with state unchanged.

## 3. Browser checks (Playwright, production build with test routes)

```bash
cd e2e && npx playwright test tests/i18n-detection.spec.ts tests/i18n-switch.spec.ts \
  tests/i18n-content.spec.ts tests/i18n-pseudo-layout.spec.ts
```

| Spec | Proves |
|---|---|
| `i18n-detection` | Browser `pt-BR` → Portuguese, `en-US` → English, `es-ES` → English, no header → English; `lang` attribute matches; account in English stays English on a `pt-BR` browser (US1, SC-003, SC-005) |
| `i18n-switch` | Switch in ≤ 2 interactions; typed exercise-editor fields, clips and tablature survive; running practice timer keeps counting; reload and a second context keep the choice; injected save failure restores the previous language with a notice (US2, SC-002) |
| `i18n-content` | Template with no en text shows in Portuguese; own exercise unchanged; gallery search by English title finds the plan for an English user; copy creates English names (US3) |
| `i18n-pseudo-layout` | Every registry route, signed out and in, at 320 and 1440 with `qps-ploc`: no overflow, clipping or overlap (US4, SC-004) |

Then the full suite (`npx playwright test`) must stay green with `use.locale: "pt-BR"`.

## 4. Gate

```bash
mix precommit      # compile --warnings-as-errors, gettext check, format, tests
```

## 5. Manual smoke (operator, before merge)

Run `mix phx.server`, sign in with the simulated provider, open the account menu, choose
English and confirm the screens at 1440 and 320 against their pictures, including the
account menu composition in `02-components.md` § 6.3.
