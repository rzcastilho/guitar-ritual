# Contract: `.github/workflows/tests.yml` browser jobs

Triggers, permissions and the `concurrency` block are unchanged (C-15, C-07). The `Fast checks`
job is unchanged except two steps: `npm --prefix e2e ci` added to "Install dependencies", and the
coverage check now running inside `scripts/check.sh fast`.

## Jobs

| Job id | Name (UI) | Runs when | Purpose |
|---|---|---|---|
| `fast` | `Fast checks` | every trigger | unchanged + coverage check |
| `browser-groups` | `Browser groups` | `github.event_name != 'pull_request'` | Checks out the repo and outputs `groups` = `jq -c '[.groups[].name]' e2e/groups.json`. No toolchain install. |
| `browser-group` | `Browser group: <group>` | same, `needs: browser-groups` | Matrix over `fromJSON(needs.browser-groups.outputs.groups)`; one runner, server and database per group. |
| `browser` | `Browser suite` | `needs: [browser-groups, browser-group]`, `if: ${{ always() && github.event_name != 'pull_request' }}` (runs even when a leg failed, was cancelled or timed out) | Fails unless `needs.browser-groups.result == 'success' && needs.browser-group.result == 'success'`. Keeps today's single pass/fail name (C-08). |

## `browser-group` job

- `runs-on: ubuntu-24.04`, `timeout-minutes: 60` (≤ 120, C-07).
- `strategy.fail-fast: false`; no `max-parallel` (C-07).
- Steps, in order:
  1. checkout (pinned SHA as today, `persist-credentials: false`);
  2. `jdx/mise-action` (pinned as today);
  3. `actions/cache/restore` of `deps` + `_build`, key `browser-${{ runner.os }}-${{ hashFiles('mise.toml', 'mix.lock') }}` (same key for every group, C-10);
  4. install: `mix local.hex/rebar`, `npm --prefix e2e ci`, `playwright install --with-deps chromium`;
  5. `scripts/check.sh browser ${{ matrix.group }}`;
  6. `actions/cache/save` only when `matrix.group == 'bulk' && !cancelled() && cache-hit != 'true'` (one writer, C-10), with `continue-on-error: true` so a save problem never fails or delays the job;
  7. on `failure()`: `actions/upload-artifact` of `e2e/results/`, name `playwright-results-${{ matrix.group }}`, `if-no-files-found: ignore`, `retention-days: 7` (C-09).
- Step summary: written by the project summary reporter, titled `### Browser suite: <group>` (FR-005).

## `Browser suite` result

| Group jobs | `browser-group` result | `Browser suite` |
|---|---|---|
| all passed | `success` | passes |
| any failed / timed out | `failure` | fails |
| any cancelled | `cancelled` | fails |

Its step prints the outcome; it uploads nothing.
