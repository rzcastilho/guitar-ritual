# Quickstart: validating "Export my data"

**Feature**: 035-export-data | **Plan**: [plan.md](plan.md) | Contracts:
[export-file](contracts/export-file.md), [http-export](contracts/http-export.md),
[ui-export-screen](contracts/ui-export-screen.md)

## Prerequisites

```bash
mise install                         # Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0
docker compose up -d --wait db       # PostgreSQL 18 on localhost:5432, healthy
mix deps.get && mix ecto.setup
(cd assets && npm ci) && (cd e2e && npm ci)
```

## 1. Automated checks

```bash
mix test test/fretmonk/data_export_test.exs                         # document builder: content, exclusions, ownership, empty user, volume
mix test test/fretmonk_web/controllers/data_export_controller_test.exs  # 200/401/403/500, headers, no identifier
mix test test/fretmonk_web/live/data_export_live_test.exs            # screen ids, gate, both languages, account menu link
mix test test/fretmonk_web/screen_registry_test.exs                 # /account/export has a registry row
(cd assets && npm test -- data_export)                               # hook states
(cd e2e && npx playwright test tests/data-export.spec.ts)            # US1–US4 end to end + layout 320/1440
mix precommit                                                        # compile with warnings as errors, gettext check, format, whole suite
```

Expected: everything passes. The e2e suite runs against the production build started by
`scripts/e2e/start_prod.sh`, with the simulated Google provider.

## 2. Manual walkthrough (dev server)

```bash
iex -S mix phx.server    # http://localhost:4000, sign in through the simulated Google screen
```

| # | Step | Expected |
|---|---|---|
| 1 | Open the account menu | An "Export my data" entry sits above "Sign out" (FR-001). |
| 2 | Choose it | `/account/export` opens. It lists the five contents and says that Recorder recordings are not included because they stay on your device (FR-002). No download starts (FR-003). |
| 3 | Switch the language in the account menu | Every text on the screen changes language (FR-015). |
| 4 | Click "Export my data" | Busy state, then `fretmonk-data-<UTC date>.json` downloads (FR-018). |
| 5 | Open the file | 2-space indented JSON. `format_version: 1` first, then `generated_at` and the five sections. Accents and emoji are intact. The account section has no `provider_uid` (contracts/export-file.md). |
| 6 | Double-click the action fast | Exactly one download (FR-014). |
| 7 | DevTools → Network → Offline | The action is disabled, and the offline notice is shown. Back online → enabled (FR-014). |
| 8 | `curl -i -X POST http://localhost:4000/account/export` (no cookie) | `403` (no CSRF) or `401`. Never a document (FR-012). |
| 9 | Sign in as a second user and export | The file contains none of the first user's data (FR-011, FR-016). |
| 10 | Force a failure: `curl -X POST -b <cookie> http://localhost:4000/__test__/account/fail-next-export` (test/e2e builds only), then export | Plain-words error with "Try again". Retry downloads and clears the message (FR-013). |
| 11 | Empty account: a fresh simulated user | The file has the `account` section and four `[]` arrays (FR-010). |

Database check that nothing changed (FR-017):

```bash
docker compose exec db psql -U postgres -d fretmonk_dev -c "select count(*), max(updated_at) from exercises"
# run before and after an export: identical
```

## 3. Pre-merge manual verification (operator)

- Compare `/account/export` at 1440 and 320 points, in both themes, with the composition
  recorded in `docs/system-design/06-screens.md` § 8. Record the result in that row's status.
- Open a real exported file from a seeded production-like account in a browser and a text
  editor, and confirm it reads on its own.
