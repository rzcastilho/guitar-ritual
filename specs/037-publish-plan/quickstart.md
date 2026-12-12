# Quickstart: validate "Publish a plan to the gallery" (037)

Run guide only. Behavior details live in [contracts/contexts.md](contracts/contexts.md),
[contracts/ui.md](contracts/ui.md) and [data-model.md](data-model.md).

## Prerequisites

- Toolchain from `mise.toml` (Erlang 28, Elixir 1.20, Node 24): `mise install`.
- PostgreSQL 18 from `compose.yaml`: `docker compose up --wait db` (returns when `pg_isready`
  passes on `localhost:5432`).
- Dependencies: `mix deps.get`, `npm ci --prefix assets`, `npm ci --prefix e2e`.
- Database: `mix ecto.setup` (dev) — the test alias creates and migrates the test database.
- Inspect data when needed: `docker compose exec db psql -U postgres -d fretmonk_dev`.

## Automated validation

```bash
mix test test/fretmonk/publications_test.exs        # publish, preview, refusals, rate limit, idempotency, privacy
mix test test/fretmonk/publications                 # snapshot builder and digest (pure)
mix test test/fretmonk/gallery_test.exs             # union list, source filter, search, author name, no email
mix test test/fretmonk/plans_test.exs               # copy_publication, origin, shared copy rate limit
mix test test/fretmonk/accounts_test.exs            # account deletion erases publications, copies remain
mix test test/fretmonk_web/live/publish_plan_live_test.exs
mix test test/fretmonk_web/live/gallery_live_test.exs test/fretmonk_web/live/gallery_plan_live_test.exs
mix precommit                                       # the project's gate: warnings as errors, then the full suite
cd e2e && npx playwright test publish- gallery-community- gallery-conformance-audit design-conformance
```

Expected: all green. The conformance audit visits `/plan/:id/publish`,
`/gallery?source=community`, `/gallery/publications/:id` and
`/gallery/publications/:id/exercises/:ref` at 1440 and 320 in both themes.

## Manual scenarios (map to spec acceptance scenarios)

Start the app with `mix phx.server` and sign in through the simulated Google provider as user A.

1. **Publish (US1)** — Create a plan with blocks on 4 days totalling 180 minutes; give one block a
   note. On `/plan/:id` press "Publish to gallery". Fill title, description, level, two topics;
   "Continue to preview". The preview shows the week, every exercise with its material, A's
   display name, and the "not published" sentence; the note is absent. Confirm → back on the
   plan with "Your plan is live in the gallery." and "Published in the gallery" + link; the publish
   action is gone.
2. **Snapshot (US1-4)** — Rename an exercise of the plan and remove a block; open the publication:
   unchanged.
3. **Discover (US2)** — Sign in as user B. On `/gallery` type the first word of the title: the card
   shows "4 days · 180 min a week" and "by <A's name>", no email. Switch source to "Team" (card
   gone) and "Community" (only publications). The address carries `source=`.
4. **Yours (US2-3)** — As A, the card and the detail header show "Yours".
5. **Copy (US2-4)** — As B, open the publication and "Copy to my account"; answer "Not now"; the
   new plan reads "Copied from “title” by <A's name>".
6. **Untrusted text (US3-1/2)** — As A, publish a plan whose description is
   `<script>alert(1)</script><b>bold</b>`; as B the text shows literally, no dialog appears.
7. **Rate limit (US3-3)** — As A, publish five plans; the sixth confirmation is refused with
   "You can publish up to 5 plans a day. Try again in N hours." and nothing is created.
8. **No blocks (US4-1)** — Open an empty plan: "Publish to gallery" is disabled with the
   explanation.
9. **Changed since preview (edge)** — Open the preview in tab 1; in tab 2 change a block's
   duration; confirm in tab 1 → refused with the "plan changed" notice and a refreshed preview.
10. **Account deletion (US4-2/3)** — With B's copy in place, delete A's account at
    `/account/delete`. As B: the publication is absent from list and search, its address shows
    "plan not available", and B's copy is intact with A's name.
