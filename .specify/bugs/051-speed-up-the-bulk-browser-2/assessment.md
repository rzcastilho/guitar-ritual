# Bug Assessment: `bulk` browser group is the ~30 min long pole of CI (attempt 2, timed split)

- **Slug**: 051-speed-up-the-bulk-browser-2
- **Created**: 2026-12-19
- **Source**: https://github.com/rzcastilho/guitar-ritual/issues/111 (via the seed file `specs/autonomous/ad-hoc/106-speed-up-the-bulk-browser.md`)
- **Verdict**: valid
- **Severity**: medium

## Report (verbatim or summarized)

URL handling: `https://github.com/rzcastilho/guitar-ritual/issues/111`, host `github.com`. Policy branch:
`allowlisted`, but **not fetched**: the issue text is already copied into the seed file, and this session
must not contact the issue (no credential).

Summary of issue #111 ("Speed up the bulk browser group in CI (~30 min on one worker)"):

- `bulk` (Playwright project `chromium`) is the long pole of the `Tests` workflow: 35m25s, 29m08s
  (`1285 passed (28.5m)`), one run still going after the other groups had finished. Others take 3–7 min.
- Log: `Running 1288 tests using 1 worker`. `bulk` takes every spec no other project selects
  (`otherSpecs` in `e2e/playwright.config.ts`).
- **Decision**: option 3, split `bulk` into smaller named groups by feature area, no group over ~400 tests.
  Options 1 (workers), 2 (shards), 4 (per-test cost) out of scope.
- The rule goes into `.specify/memory/constitution.md` next to the E2E rules (≤ ~400 tests per group; split
  by feature area in `e2e/groups.json`, not sharded, not more workers), with version bump and sync impact report.
- Acceptance: replacement groups ≤ 10 min on `main` over several runs; `check:groups -- --union` passes; no
  more flaky tests; `AGENTS.md` and `docs/operations/fly-deploy.md` updated; constitution amended.

Unverified: no instruction-like text aimed at the agent was found in the issue. Its Decision and Acceptance
sections are the maintainer's scope and are treated as requirements.

## Previous attempt and why it did not hold

Attempt 1 (`.specify/bugs/051-speed-up-the-bulk-browser/`) split `bulk` by **test count** into five groups
(`shell` 360, `account` 236, `practice` 258, `exercises` 337, `plans` 137) and was approved, but its test
step was `partial`: no browser group ever ran, so the ≤ 10 min goal was never checked. The source change was
reverted.

Attempt 2's assess session timed that exact split in this container (1 worker, CI-like; numbers supplied by
the operator, **not re-measured here**):

| Attempt-1 group | Tests | Time here (1 worker) | Verdict vs ~8 min test budget |
|---|---|---|---|
| `shell` | 360 | 8.7 min (separate run: 558.8 s Playwright, 9m20s wall; `a11y.spec` alone 262 s) | **over** |
| `account` | 236 | 4.5 min | ok |
| `exercises` | 337 | **15.5 min** | **far over** |
| `plans` | 137 | 5.8 min | ok |
| `practice` | 258 | **10.2 min** | **over** |

Lesson: **test count is a poor proxy for duration**. `exercises` has fewer tests than `shell` but takes
almost twice as long (a11y and editor specs cost 2–6 s per test). Three of five groups miss the budget. The
split must be built from **measured seconds per spec file**, not from test counts. This is what attempt 1
missed, and it is the one thing this assessment changes.

The timing run had 964 expected, 3 skipped and **1 unexpected failure** (`theme-preference` US5-1, see
Risks); it is unrelated to grouping.

## Symptom

The `bulk` CI job runs 1,328 tests (1,288 when reported) on one runner in ~30 min and gates the whole
`Tests` workflow and any deploy that waits on it. Expected: every browser-group leg finishes in ≤ 10 min
including job set-up, i.e. about 8 min of test time.

## Reproduction

1. Run the `Tests` workflow on `main`; open `Browser group: bulk`. The log shows `Running 1288 tests using
   1 worker` and the job takes ~29–35 min, the other groups 3–7 min.
2. Locally, size the group without a server: `cd e2e && E2E_GROUP=bulk npx playwright test --list
   --project=chromium` lists 1,328 tests in 137 spec files.
3. Timing (already done by attempt 2, do not repeat): `scripts/e2e/start_prod.sh` + docker compose `db`,
   then per-file durations of the `chromium` project on 1 worker. Totals: 44.7 min here for 1,328 tests
   (~2.0 s/test), against 28.5 min for 1,285 tests in CI (~1.33 s/test). **This container is ~1.5× slower
   than the CI runner**, so a budget met here has margin in CI.

## Suspected Code Paths

- `e2e/playwright.config.ts` — the `chromium` project is the catch-all (`testIgnore: otherSpecs`). Every spec
  without a prefix owned by another project lands there, so it grows with each feature.
- `e2e/groups.json:3` — `{ "name": "bulk", "projects": ["chromium"] }`: one group, one CI leg, one runner.
- `.github/workflows/tests.yml` — one matrix leg per group of `groups.json` (more groups = more legs, no
  workflow edit), **but** the "Save deps and builds" step is hard-wired to `matrix.group == 'bulk'`. If `bulk`
  disappears, the cache is never saved again.
- `e2e/support/check-groups.ts` — `--union` check: every spec in exactly one project and group. Prints
  per-group counts; no size limit.
- `e2e/support/reset-templates.ts` — `globalSetup` empties plans/templates once per invocation; the
  catch-all specs expect an empty library, so in chained mode the new groups must come **before**
  `templates` in `groups.json`.
- `AGENTS.md` (E2E section) — names "six groups (`bulk`, …)".
- `docs/operations/fly-deploy.md` — browser-suite paragraph (still says a failed project stops every project
  after it; stale since 047).
- `.specify/memory/constitution.md` — Development Workflow and Quality Gates + Sync Impact Report (v1.6.0).

## Root Cause Hypothesis

A scaling problem in the suite layout, not a code defect. Feature 047 split the suite into CI groups but kept
one catch-all project (`chromium`) in one group (`bulk`); every feature since added its specs there, so
`bulk` owns ~82% of browser tests and runs serially on one runner (1 worker: Playwright's default is half the
logical CPUs, most likely a 2-vCPU runner; unverified, and irrelevant to option 3, which adds runners, not
workers). Attempt 1 found the right shape of fix but sized groups by test count; the timing run shows per-test
cost varies ~3× between areas, so three of its five groups still exceed the budget. Confidence: **high** that
group duration is the cause and that the split below meets the budget (built from measured per-file times);
**medium** on the exact CI times (inferred via the ~1.5× container/CI ratio).

## Proposed Remediation

**Preferred**: replace `bulk` with **nine feature-area groups**, sized from the measured per-file seconds.
Budget: ≤ 480 s of test time per group **measured here** (≈ 320 s in CI by the 1.5× ratio), so each leg
stays ≤ 10 min with set-up and has room to grow. All counts ≤ 400 tests.

| Group / project | Spec files (by name) | Tests | Time here |
|---|---|---|---|
| `shell` (catch-all, keep last in config) | everything else: `layout`, `design-conformance-layout`, `audit-052-layout`, `audit-fixes`, `audit-label-inset`, `frame`, `keyboard`, `motion`, `offline`, `performance`, `shell`, `states`, `system-states-offline`, `system-states-save`, `transport`, … | 227 | ≈ 297 s |
| `a11y` | `a11y.spec.ts` (app-wide accessibility sweep) | 133 | 262 s |
| `account` | `sign-in*`, `google-sign-in`, `account-*`, `restricted`, `session-expiry`, `data-export`, `landing*`, `logo-animation`, `i18n-detection`, `i18n-switch`, `not-found`, `health`, `brand`, `fonts`, `theme*` | 236 | ≈ 270 s |
| `practice` | `practice-*` except the tool specs below and `practice-metronome-timing` (stays in `timing`) | 106 | ≈ 241 s |
| `practice-tools` | `practice-tuner*`, `practice-metronome*` (not `-timing`), `practice-recorder*`, `practice-note-reader*` | 152 | ≈ 378 s |
| `exercises` | `exercises-*`, `tablature-*` | 119 | ≈ 353 s |
| `diagrams` | `fretboard-*`, `chords-*` | 119 | ≈ 273 s |
| `media` | `clips-*`, `clip-player-real`, `audio-*` | 99 | ≈ 301 s |
| `plans` | `plan-*`, `plans-*`, `progress*` | 137 | ≈ 348 s |
| **total** | 137 files | **1,328** | ≈ 2,723 s (44.7 min measured) |

Per-area seconds (sums of the operator's per-file figures): practice general 140 + tempo 27 + clips 74 = 241;
note-reader 161 + recorder 106 + tuner 69 + metronome 42 = 378; exercises 202 + tablature 151 = 353;
fretboard 193 + chords 80 = 273; clips 189 + audio 112 = 301. `shell` = 558.8 − 262 (`a11y`).
Largest group 378 s here (~6.3 min), ~4.2 min in CI.

Changes:

1. `e2e/playwright.config.ts`: add eight projects (`a11y`, `account`, `practice`, `practice-tools`,
   `exercises`, `diagrams`, `media`, `plans`) with `testMatch` regexes anchored on the file name
   (`/\/clips-/` must not match `practice-clips-*`; `audio-` must not match `audit-*`). `practice` uses
   `testIgnore: [timingSpec, practiceToolsSpec]`; `practice-tools` uses `testIgnore: timingSpec`. Add every
   new regex to `otherSpecs`. Keep the catch-all (rename `chromium` → `shell`, or keep the name in group
   `shell`; renaming is cleaner) and update its comment. All use `desktop` and default parallelism.
2. `e2e/groups.json`: replace `bulk` with the nine groups **at the top, before `templates`** (chained
   order). No `workers` key.
3. `.github/workflows/tests.yml`: the cache-save condition must name a live group. Best: have the
   `browser-groups` job also output the first group's name from `groups.json` and compare against it, so
   `groups.json` stays the only list (attempt 1 did this; `jq` is on GitHub runners).
4. `e2e/support/check-groups.ts` (`--union`): fail when a group lists > 400 tests (pure size check). It
   cannot enforce time; record in the constitution that size is also judged by duration.
5. `AGENTS.md`: "six groups" → fourteen, new names; `scripts/check.sh browser <group>` text unchanged.
6. `docs/operations/fly-deploy.md`: one job per group of `e2e/groups.json`; replace the stale "a failed
   project stops every project after it" sentence.
7. `.specify/memory/constitution.md`: bullet next to the browser-test rules — no group in `e2e/groups.json`
   owns more than ~400 tests **or ~8 min of single-worker test time**; an outgrown group is split into named
   groups by feature area (not sharded, not more workers). MINOR 1.6.0 → 1.7.0, new Sync Impact Report
   (keep 1.6.0 as previous), `Last Amended` updated.

**Alternatives** (optional):
- Seven groups (two fewer runners): `exercises` = exercises + tablature + audio (158 tests, ≈ 465 s) and
  `diagrams` = fretboard + chords + clips (179 tests, ≈ 462 s), merging `media` away. Meets the budget here
  but with ~15 s headroom; the next exercise spec breaks it. Not preferred.
- Keep `a11y.spec` in `shell` (559 s, 9m20s wall measured): rejected, over budget.
- Attempt 1's five groups: rejected by measurement (`exercises` 15.5 min, `practice` 10.2 min).
- Options 1, 2, 4 of the issue: out of scope by the issue's decision.

**Files likely to change**:
- `e2e/playwright.config.ts`
- `e2e/groups.json`
- `.github/workflows/tests.yml`
- `e2e/support/check-groups.ts`
- `AGENTS.md`
- `docs/operations/fly-deploy.md`
- `.specify/memory/constitution.md`

**Tests to add or update**:
- `npm --prefix e2e run check:groups -- --union`: passes, shows the nine groups with the counts above
  (each ≤ 400) and total = whole suite (each spec exactly once). Negative case: lower the limit temporarily
  and see the check fail; manual, no new spec.
- `scripts/check.sh fast`.
- `--list` per new project (no server) to confirm the counts in the table; e.g.
  `cd e2e && npx playwright test --list --project=practice-tools`.
- One targeted spec per new project via `npm --prefix e2e run test:only -- <pattern>` (e.g. `plans-list`,
  `practice-tuner-layout`, `clips-summary`, `chords-a11y`) to prove project wiring on the real stack.
- **Do not re-time whole groups in the fix/test sessions**: the per-file times above are the evidence; a
  full run costs ~45 min here and ran out the clock last time. Final runtime proof is CI on `main`: two or
  more `Tests` runs with every browser leg ≤ 10 min and no new flaky tests.

## Risks & Considerations

- **Cache writer**: if `tests.yml` still says `matrix.group == 'bulk'`, no leg saves deps/build; every leg
  rebuilds the release and the gain shrinks.
- **Chained-mode order**: new groups before `templates` (empty template library expected).
- **Hidden cross-spec coupling**: each group now gets its own server and database. The timing run executed
  every spec in per-area runs and found only one failure (below), so coupling is unlikely.
- **Pre-existing failure, not caused by grouping**: `theme-preference.spec.ts` US5-1 ("in light every
  operable control keeps the control border color") fails on `/exercises/new`: `BUTTON#tablature-tab-0
  .tablature-…` is off `border.control`. It belongs to `account` (theme). Pre-existing on `main` since 049
  (`.tablature-tab` uses `border.default`); see Open Questions. Do not fix here; it will fail the `account`
  leg exactly as it fails `bulk` today.
- **CI cost**: 6 browser legs today → 14. More runner minutes for less wall time; the issue accepts this.
- **Time estimates**: CI times derive from the ~1.5× container/CI ratio of one run each; variance is
  unknown. Every group is ≤ 378 s here, so even at ratio 1.0 each stays under 8 min.
- **Catch-all regrowth**: new specs land in `shell` (~297 s). The size check plus the constitution rule
  (tests and minutes) guard it.
- Renaming `chromium` changes per-project names in CI logs and the summary reporter; cosmetic.

## Open Questions

- `theme-preference` US5-1 on `main`: **pre-existing, confirmed by code reading** (no browser run needed).
  The test (`e2e/tests/theme-preference.spec.ts:194`) wants every bordered, non-pressed control on
  `/exercises/new` to use `--fm-color-border-control`. `.tablature-tab` (`assets/css/app.css:7069`) uses
  `--fm-color-border-default`, and the selected tab (`aria-selected`, which the test does not skip) uses
  `--fm-color-accent-default`. The rule is byte-identical on `main` (`7b90b39`); it came in with
  `10b3b6a feat(tablature): support multiple labeled tablatures per exercise` (049, merged to `main`), after
  the spec's last change (`1877761`). The only branch-vs-`main` source diff (`99800ac`, `.tab-row`/
  `.tab-cell` rules) does not touch it. So it fails deterministically on `main` and is unrelated to grouping.
  Follow-up outside this fix: give `.tablature-tab` the control border (or teach the test about
  `aria-selected`). Until then the `account` leg (or `bulk` today) is red on that one test.
- Exact group names are a fix-step design choice; the table is a measured, workable split. No clarification
  needed.
- Exact group names are a fix-step design choice; the table is a measured, workable split. No clarification
  needed.
