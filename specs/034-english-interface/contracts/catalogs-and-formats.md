# Contract: Catalogs, fallback and formats

**Feature**: `034-english-interface` | Decisions: [research.md](../research.md) R-01, R-06, R-07, R-10

## Catalog rules (checked by tests that run in `mix precommit` and `npm test`)

| Rule | Check |
|---|---|
| Every `.pot` msgid has a non-empty msgstr in every configured language (`default`, `errors`) | `test/fretmonk_web/catalog_parity_test.exs` |
| Code and `.pot` agree | `mix gettext.extract --check-up-to-date` in the `precommit` alias |
| Every configured language has `assets/js/i18n/locales/<code>.json` | `catalog_parity_test.exs` |
| Every file in `locales/` is registered in `LOCALES`; identical key sets and plural shapes; non-empty values | `assets/test/catalog.test.ts` |
| `fretboard.note.*` and interval labels identical across languages | both suites |
| No interface text hard-coded | existing `catalog_coverage_test.exs` (locale `xx`) extended to the account menu language control |

## Runtime fallback

| Side | Lookup order | Never returns |
|---|---|---|
| Server (`FretmonkWeb.Gettext`) | active locale → `pt_BR` (via `handle_missing_translation/5`, `handle_missing_plural_translation/7`) | msgid, blank |
| Client (`t`, `tn`) | active catalog → `pt-BR` → key (logged; only reachable if pt-BR also lacks it, which the parity test forbids) | blank |

## Formatters (one per format, Principle VIII rule 3)

| Format | Client (`assets/js/i18n/format.ts`) | Server | `en-US` | `pt-BR` |
|---|---|---|---|---|
| Decimal | `formatDecimal(n, digits)` | `FretmonkWeb.Format.decimal/2` | `81.5` | `81,5` |
| Speed | `formatSpeed(rate)` | — | `0.75×` | `0,75×` |
| Time of day | `formatTime(date)` | — | `2:32 PM` | `14:32` |
| Day and month | `formatDayMonth(date)` | — | `Dec 12` | `12 de dez.` |
| Relative day + time | `formatRelativeDay(date)` | — | `Today, 2:32 PM` | `Hoje, 14:32` |
| Ordinal | `formatOrdinal(n)` | `FretmonkWeb.Format.ordinal/1` | `3rd` | `3ª` |
| Duration, tempo, media time, timer | existing (`Duration`, `format.ts`, `media_time.ts`) | existing | identical | identical |

Weekdays and month names come from catalog keys; Monday stays the first day of the week.

## Pseudo-language `qps-ploc` (test-route builds only)

`pseudo(text)`: keep `{name}` / `%{name}` placeholders and plural `#`; replace ASCII
letters by accented look-alikes; append padding so the result length is
`≥ ceil(1.4 × length(text))`; wrap in `⟦ ⟧`. Source text: pt-BR.
