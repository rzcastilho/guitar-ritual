# Quickstart: validate "Update and Withdraw a Publication" (038)

Run and validation guide. Behavior details live in [contracts/ui.md](contracts/ui.md),
[contracts/contexts.md](contracts/contexts.md) and [data-model.md](data-model.md).

## Prerequisites

- Toolchain from `mise.toml` (Erlang 28.5, Elixir 1.20.5, Node 24.23): `mise install`.
- PostgreSQL 18 from `compose.yaml`: `docker compose up --wait db` (returns once `pg_isready`
  passes on `localhost:5432`).
- Dependencies: `mix deps.get`, `npm ci --prefix assets`, `npm ci --prefix e2e`.

## Set up

```bash
mix ecto.migrate                      # applies add_publication_status
docker compose exec db psql -U postgres -d fretmonk_dev \
  -c "SELECT status, count(*) FROM publications GROUP BY status"
# expected: no 'published' row with source_plan_id IS NULL
docker compose exec db psql -U postgres -d fretmonk_dev \
  -c "SELECT count(*) FROM publications WHERE status = 'published' AND source_plan_id IS NULL"
# expected: 0
```

Rollback check: `mix ecto.rollback` then `mix ecto.migrate` succeed on a database with
published and withdrawn rows.

## Automated validation

```bash
mix test test/fretmonk/publications_test.exs test/fretmonk/gallery_test.exs \
         test/fretmonk/plans_test.exs
mix test test/fretmonk_web/live/plan_live_test.exs test/fretmonk_web/live/plans_live_test.exs \
         test/fretmonk_web/live/publish_plan_live_test.exs \
         test/fretmonk_web/live/gallery_plan_live_test.exs
(cd e2e && npx playwright test publication- publish- gallery-community- gallery-conformance-audit design-conformance)
mix precommit
```

All must pass.

## Manual walkthrough (two browsers: author A, reader B)

1. **Marks (US1)**: A publishes plan P1 (037 flow), keeps P2 unpublished. `/plans` → only P1
   shows "Published in the gallery". Open P1: no "Unpublished changes".
2. Add a block to P1 → "Unpublished changes" on `/plan/:id` and `/plans`; B's
   `/gallery/publications/:id` still shows the old week. Edit only a block note → no indication.
   Remove the added block → indication disappears.
3. **Update (US2)**: add a block, "Update publication" → preview of the new week with the
   "never published" statement; change the description; confirm → "Your publication is
   updated."; B reloads the detail and sees the new block and description; the gallery order is
   unchanged. In a second tab, edit P1 between preview and confirm → "This plan changed…" with
   the refreshed preview.
4. At the publish limit (5 publications in 24 h), an update still succeeds.
5. **Withdraw (US3)**: B opens P1's detail. A presses "Withdraw from gallery", reads the
   statement, cancels (nothing changes), then confirms → status message; P1 shows "Publish to
   gallery". B presses "Copy to my account" → "plan not available", nothing in B's plans.
   `/gallery` and search no longer list P1.
6. A opens "Publish to gallery" on P1 → title, description, level and topics prefilled; publish
   → P1 is listed first in the gallery with the same `/gallery/publications/:id` address. A copy
   B made before the withdrawal triggers the "already copied" warning on a new copy.
7. **Delete (US4)**: on `/plans`, press Delete on published P1 → the armed hint says the
   publication will be withdrawn too; confirm → P1 gone, its publication absent from the gallery;
   B's earlier copy intact with its origin line. Delete unpublished P2 → usual text.

## Expected outcomes

Every step behaves as written, in PT and EN, with keyboard only, at 320 and 1440 points wide.
