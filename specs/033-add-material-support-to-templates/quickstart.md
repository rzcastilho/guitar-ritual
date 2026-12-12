# Quickstart: validating material support in templates (033)

## Prerequisites

```bash
mise install                       # Erlang/Elixir/Node from mise.toml
docker compose up -d --wait db     # PostgreSQL 18 on localhost:5432 (pg_isready healthcheck)
mix setup
```

## 1. Automated checks

```bash
mix test test/fretmonk/templates/material_input_test.exs   # every code and field path (data-model § 8)
mix test test/fretmonk/templates_test.exs                  # store, full replacement, change detection
mix test test/fretmonk/team_content_test.exs               # combined push parity, section "templates"
mix test test/fretmonk/plans_test.exs                      # copy with material; copies untouched; template block payload
mix test test/fretmonk_web/controllers/team_template_controller_test.exs \
         test/fretmonk_web/controllers/team_content_controller_test.exs   # 422 shape, 413 JSON body
mix test test/mix/tasks                                    # push tasks print the 413 message, exit non-zero
(cd assets && npm test)                                    # material_view hook (Vitest)
(cd e2e && npx playwright test templates-material gallery-conformance-audit)
mix precommit
```

Expected: all green. The SC-006 test builds 200 templates with starter-size texts, 2 clips,
2 audio items, a 64-note tablature and a diagram, asserts the JSON is under 1 000 000 bytes and
that the push answers `200`.

## 2. Manual run against a local server

```bash
mix phx.server &
export FRETMONK_TEAM_TOKEN=$(mix team.identity.grant "local" | grep -o 'grt_[A-Za-z0-9_-]*')
mix templates.push                               # starter data; ≥ 1 template now has tab + diagram
```

Expected: one `key: loaded|updated` line per template. Run it again: every line is `unchanged`.

Push the full example of [contracts/team-api-material.md § 1](contracts/team-api-material.md)
in a file, then:

| Step | Expected |
|---|---|
| Push the file | `major-scale-caged-shapes: updated` |
| Push it again | `unchanged` |
| Change only one clip's `end_seconds`, push | `updated`; `GET /team/templates/changes?key=…` shows a new `update` |
| Replace the clip URL with `https://www.youtube.com/watch?v=<same id>`, push | `unchanged` |
| Remove `clips` from the item, push | `updated`; the template has no clips |
| Send 21 clips, one clip with `end_seconds` ≤ start, and `measures: 17` | exit non-zero; three errors (`clips_invalid`, `clips.N.end_seconds end_after_start`, `tablature tablature_invalid`); nothing changed |
| Push a file over 1 MB | prints the `body_too_large` message naming 1,000,000 bytes; exit non-zero; nothing changed |

## 3. Screens

Sign in (simulated Google in dev) and check:

1. `/exercises` → open the template → videos, audio, tablature and fretboard shown read-only;
   a template with no material shows no material section.
2. `/gallery/plans/<key>/exercises/<template_key>` → the same material card.
3. Customize the template → the editor draft holds its clips, audio, tuning, tab and diagram;
   Save → the new own exercise has them and can edit/remove them.
4. Add the template directly to a plan block and practice it → clips play, audio plays, the
   tab (if it has notes) and the diagram show; with the network off after load, practice
   continues.
5. Copy a gallery plan built from the template, then push a material change to the template →
   the copied exercise is unchanged; the directly referenced block shows the new material on
   next practice.

Design comparison at 1440 and 320 points wide is pre-merge manual verification (see plan.md).
