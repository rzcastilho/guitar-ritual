# Quickstart: validate the browser suite split

Validation guide for feature 102. Contracts: [groups file](contracts/groups-file.md),
[check CLI](contracts/check-cli.md), [coverage check](contracts/coverage-check.md),
[CI workflow](contracts/ci-workflow.md). Design: [data-model.md](data-model.md),
[research.md](research.md).

## Prerequisites

- Toolchain from `mise.toml` (Erlang, Elixir, Node 24); Docker for the compose `db` service.
- `npm --prefix e2e ci`; browser: `npm --prefix e2e exec -- playwright install chromium` (the
  autonomous image already has Playwright 1.65.2's browsers).
- `docker compose up -d --wait db`.

## Automated checks

Targeted commands only; the full suite appears once, last (constitution, Development Workflow).

| # | What | Command | Expected |
|---|---|---|---|
| 1 | Coverage check passes | `npm --prefix e2e run check:groups` | exit 0, `browser groups: 6 groups, 10 projects, 189 specs, all assigned once` (numbers follow the repo); < 1 min |
| 2 | Coverage check catches an unassigned spec (SC-007) | add a file matched by no project (e.g. temporarily make `chromium` ignore `health.spec.ts`), run #1, revert | exit 1, line `spec in no group: health.spec.ts` |
| 3 | Coverage check catches a stray group entry | add `"nope"` to a group's `projects`, run #1, revert | exit 1, `group entry matches no project: … → nope` |
| 4 | Union equals whole suite (SC-004) | `npm --prefix e2e run check:groups -- --union` | per-group counts printed; total equals the whole-suite `--list` total (1,569 today: 1,525 − 2 old title tests + 46 per-route ones); no test ID twice |
| 5 | Fast stage runs the check | `scripts/check.sh fast` | coverage line printed; exit 0 |
| 6 | Unknown group rejected | `scripts/check.sh browser nope; echo $?` | `unknown browser group: nope`, usage, `64` |
| 7 | Small groups pass alone on a fresh database (C-05) | `docker compose exec -T db dropdb -U postgres --if-exists fretmonk_e2e` then `scripts/check.sh browser quiet` | group passes; summary titled `Browser suite: quiet` |
| 8 | Same, other small groups | `scripts/check.sh browser templates`, `… community`, `… gallery`, `… audits` (database dropped before each) | each passes |
| 9 | Title audit split (FR-010) | `npm --prefix e2e run test:only -- gallery-conformance-audit -g "title"` | 46 tests (23 routes × 2 locales), each well under 15 s in the list reporter |
| 10 | Failure stays in its group (SC-002, C-04) | make one `templates` test fail on purpose (e.g. `expect(1).toBe(2)` at the top of one test in `templates-library.spec.ts`), run `scripts/check.sh browser templates quiet; echo $?`, revert | `browser group templates: failed (exit 1)`, then `quiet` still runs all its tests and reports `passed`; final exit `1` |
| 11 | **Final gate (once per feature)** | `scripts/check.sh` | every group passes; per-group durations printed and recorded in `timings.md` (the bulk duration feeds research.md R-06); no title-audit test over 15 s (SC-006) |

Rows 7–10 are targeted group runs; row 11 is the only full-suite run (constitution: at most once
per feature). Row 10 needs no full run because `scripts/check.sh browser` accepts several groups
(contracts/check-cli.md) with the same keep-going loop as the no-argument form.

## Pre-merge manual verification (operator, C-01)

- Start `Tests` by hand (`workflow_dispatch`) on the feature branch.
- Record in `specs/047-split-the-browser-suite-into/timings.md`: wall-clock from run start to the end
  of `Browser suite`, and each `Browser group: <group>` duration. Target < 15 min (SC-001).
- Check every group job wrote `### Browser suite: <group>` in its step summary, and that the run
  shows six `Browser group` legs plus `Browser suite` (SC-003).
- If `bulk` alone keeps the run above 15 min, open the sharding follow-up issue (research.md R-06).
