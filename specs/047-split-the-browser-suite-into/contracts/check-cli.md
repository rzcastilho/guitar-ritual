# Contract: `scripts/check.sh` command line

Existing stages are unchanged except as noted.

| Invocation | Behavior | Exit code |
|---|---|---|
| `scripts/check.sh` | `fast`, then `browser` (all groups). | First failure's code. |
| `scripts/check.sh fast` | Existing fast checks **plus** the group coverage check (`coverage-check.md`), with no server and no browser. | Non-zero on first failure. |
| `scripts/check.sh browser` | Runs every group of `e2e/groups.json`, in file order, one after another, each exactly as `scripts/check.sh browser <group>` would. A failing group does **not** stop later groups. Ends with one line per group: `browser group <name>: passed (<m>m<s>s)` or `browser group <name>: failed (exit <code>, <m>m<s>s)`. | `0` if every group passed; otherwise `1`. |
| `scripts/check.sh browser <group>` | Runs that group only: `E2E_GROUP=<group> npm --prefix e2e test -- --project <p1> [--project <p2> …] [--workers=<n>]`. Never passes `--no-deps` (closure, groups-file.md, guarantees no project outside the group is pulled in). This is the exact command each CI job runs. | Playwright's exit code. |
| `scripts/check.sh browser <g1> <g2> …` | Runs the named groups in the order given, with the same keep-going loop and final per-group lines as the no-argument form. Used for targeted multi-group checks (quickstart row 10). | `0` if all named groups passed; otherwise `1`. |
| `scripts/check.sh browser <unknown>` | Prints `unknown browser group: <unknown>` then the usage with the valid group names; no group runs (all names are validated first). | `64` |
| `scripts/check.sh <other>` | Prints `usage: scripts/check.sh [fast|browser [<group>...]]`. | `64` |

Implementation note: the "keep going" loop must not call the group function inside a condition
(`set -e` is ignored there, see the comment in today's script); it runs each group in a subshell
and records `$?`.

## Environment

| Variable | Set by | Effect |
|---|---|---|
| `E2E_GROUP` | `check.sh browser <group>` | Split mode in `playwright.config.ts` (no cross-group dependencies); the summary reporter titles its table `### Browser suite: <group>`. |
| `CI` | GitHub Actions | Unchanged: `retries: 2`, `reuseExistingServer: false`. |
| `GITHUB_STEP_SUMMARY` | GitHub Actions | Unchanged: the per-project table is appended there. |

## Other commands

- `npm --prefix e2e test` (no `E2E_GROUP`): legacy chained mode — all projects in one Playwright
  run, each group's projects depending on the previous group's (R-04). Kept valid, no longer the
  documented gate.
- `npm --prefix e2e run test:only -- <pattern>`: targeted run, `--no-deps`, unchanged.
- `npm --prefix e2e run check:groups`: the coverage check alone.
