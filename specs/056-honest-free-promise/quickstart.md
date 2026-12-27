# Quickstart: Honest free promise on public pages

Validation guide. Exact strings are in [contracts/public-copy.md](./contracts/public-copy.md);
the catalog entries are in [data-model.md](./data-model.md).

## Prerequisites

- Toolchain from `mise.toml` (Elixir 1.20 / OTP 28, Node 24).
- Database: `docker compose up --wait db` (PostgreSQL 18 on localhost:5432).
- `mix setup` done; `npm --prefix e2e ci` done for the browser check.

## Manual scenarios

1. `mix phx.server`, open `http://localhost:4000/` (English). In "What you get" the free fact reads
   `$0` / "Free to start". Badge "Free · in the browser · in Portuguese and English" and "Start free"
   are unchanged.
2. Open `/pt-BR`: `R$ 0` / "Gratuito para começar"; badge and "Começar grátis" unchanged.
3. Open "Is it really free?" / "É gratuito mesmo?" on both: the answer names planning, timer,
   metronome, tuner, tempo logging and copying plans as free, and says optional paid features may
   come later. No price, no date.
4. Open `/terms` and `/pt-BR/terms`: provisional notice and body unchanged, followed by the new
   paid-features paragraph. Sign in and open `/terms` again: same paragraph.
5. View source of `/`, `/terms`, `/privacy` (both languages): no "no paid tier" / "sem plano pago"
   in `<meta>` descriptions; no pricing, upgrade or buy link anywhere; no "Pro".

## Automated checks

| Check | Command | Expected |
|---|---|---|
| Copy, forbidden phrases, no purchase path (ExUnit) | `mix test test/fretmonk_web/honest_free_promise_test.exs` | all pass |
| Exact catalog strings and parity | `mix test test/fretmonk_web/catalog_test.exs test/fretmonk_web/catalog_parity_test.exs` | all pass |
| Landing and public pages unchanged otherwise | `mix test test/fretmonk_web/landing_test.exs test/fretmonk_web/controllers/page_controller_test.exs` | all pass |
| Browser: fact label, opened FAQ answer, terms passage | `npm --prefix e2e run test:only -- landing-honest-free` | all pass |
| Browser: existing landing spec | `npm --prefix e2e run test:only -- landing.spec` | all pass |
| Fast gate | `scripts/check.sh fast` | exit 0 |

The full browser suite is not run in a session; CI runs it when the `e2e` label is added to the pull
request.
