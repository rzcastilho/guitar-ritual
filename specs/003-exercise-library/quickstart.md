# Quickstart: validating the Exercise Library (003-exercise-library)

A run guide proving the feature works end to end. Contracts:
[http-routes.md](./contracts/http-routes.md), [ui-screens.md](./contracts/ui-screens.md),
[exercises-context.md](./contracts/exercises-context.md),
[observability.md](./contracts/observability.md). Data: [data-model.md](./data-model.md).

## Prerequisites

- Toolchains from `mise.toml` (`mise install`): Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0.
- Database: `docker compose up -d --wait db` (PostgreSQL 18 on `localhost:5432`; `--wait` returns
  once `pg_isready` passes). Inspect with `docker compose exec db psql -U postgres -d guitar_ritual_dev`.
- Dependencies: `mix deps.get`, `npm --prefix assets ci`, `npm --prefix e2e ci`
  (Playwright browsers 1.65.2 are provided by the image).

## 1. Full automated gate

```bash
scripts/check.sh        # format, warnings-as-errors, gettext up to date, ExUnit, tsc, Vitest, Playwright
mix precommit           # before handover
```

Expected: every step exits 0.

## 2. Focused server checks (ExUnit)

```bash
mix test test/guitar_ritual/exercises_test.exs              # CRUD, validation table, ordering, search, duplicates, optimistic lock, ownership matrix
mix test test/guitar_ritual/exercises/name_key_test.exs     # normalisation examples (data-model § 3)
mix test test/guitar_ritual_web/live/exercises_live_test.exs        # list, count, empty/no-results, query params, stream reset
mix test test/guitar_ritual_web/live/exercise_editor_live_test.exs  # defaults, save/refuse, duplicate warning, stale/deleted-elsewhere, delete, 404s, failed save
mix test test/guitar_ritual_web/exercises_logging_test.exs  # sentinel never logged
mix test test/guitar_ritual_web/catalog_coverage_test.exs   # new screens show only catalog keys
```

Expected outcomes to look for:
- Saving `name: "   "` → `#exercise-form` shows the name error, `Repo.aggregate(Exercise, :count)` unchanged.
- Duration 0/3/7/125 and tempo 39/241/60.5 → refused with field messages.
- Two users: user B opening user A's id, a random UUID and `"abc"` → identical 404.
- Update with an old `lock_version` → `{:error, :stale, latest}`; after delete → `{:error, :not_found}`.
- 500 seeded exercises → list query < 100 ms and uses the `(user_id, name_key, inserted_at)` index.

## 3. Client checks (Vitest)

```bash
npm --prefix assets run typecheck
npm --prefix assets test -- exercise_editor dialog
```

Expected: summary re-renders on input (placeholder when name empty, category label + marker,
"N min", "start → target bpm"); dirty is false at baseline, true after a change, false after
reverting or a baseline update; `beforeunload` prevented only when dirty; link clicks intercepted
only when dirty; Stay keeps values; Discard follows the link; dialog focus returns to the opener.

## 4. Browser scenarios (Playwright, `e2e/tests/exercises*.spec.ts`)

```bash
npm --prefix e2e test -- exercises
```

| Scenario | Spec reference |
|---|---|
| New → type only a name → Save → confirmation + "Back to list"; list shows Technique, 15 min, 60 → 120 bpm, "Instructions only" | US1-1, US1-3 |
| Save empty / whitespace name → error next to name, nothing stored | US1-2 |
| Summary updates as you type, including while offline (`context.setOffline(true)` before typing proves no server round trip) | US1-7 |
| Second save of a new exercise updates it (count stays 1) | US1-8 |
| Duplicate name ("escala" vs " ESCALA ") → saved with warning | US1-6 |
| 11 exercises, filter to 3 → "3 of 11"; clear → "11 of 11"; nothing found → "0 of 11" + Clear filters + New exercise | US2-1, US2-3 |
| Order of "b", "A", "c" is A, b, c | US2-8 |
| Search + category kept after opening an exercise and returning by "Back to list" and by browser back | US2-7 |
| Two browser contexts see only their own exercises | US2-5 |
| Dirty editor: menu link → dialog → Stay keeps values; Discard leaves; reload → `beforeunload` dialog event | US3-2 |
| Clean / just-saved editor leaves without a prompt | US3-3 |
| Delete → Cancel (still there) → Delete → Confirm → list with notice and count − 1; new editor has no Delete | US4 |
| `POST /__test__/exercises/fail-next-save` then Save → "not saved" message, values intact, retry succeeds; `context.setOffline(true)` → same message, values survive reconnect | US5-1 |
| Two tabs on one exercise, save in A then B → stale dialog; Reload shows A's values; Overwrite stores B's | US5-2, US5-3 |
| Delete in tab A, save in tab B → deleted-elsewhere notice, "Save as new exercise" creates a new one | US5-4 |
| Seed 500 → list usable < 2 s, search update < 1 s | FR-018, SC-002 |
| Name `<img src=x onerror=alert(1)>` renders literally everywhere | FR-020 |
| axe + keyboard walk + 320/1280 px layouts | FR-021 |

## 5. Manual smoke (dev server)

```bash
docker compose up -d --wait db && mix ecto.migrate && mix phx.server
```

Sign in through the simulated Google at `http://localhost:4000/`, open **Exercises**, create two
exercises with names differing only by accents, search for one unaccented, filter by category,
edit one in two tabs, delete one. Confirm the URL carries `?q=…&category=…` and that the server log
shows `[FILTERED]` instead of names and queries.

## 6. Database checks

```bash
docker compose exec db psql -U postgres -d guitar_ritual_dev -c '\d exercises'
```

Expected: the columns, six `CHECK` constraints and the `(user_id, name_key, inserted_at)` index
listed in data-model.md § 1. Backup/restore scripts (`scripts/db/`) need no change: the new table
is in the default schema and covered by `pg_dump`.
