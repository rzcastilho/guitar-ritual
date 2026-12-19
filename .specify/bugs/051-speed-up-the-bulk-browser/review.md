# Bug Review: `bulk` browser group is the ~30 min long pole of CI

- **Slug**: 051-speed-up-the-bulk-browser
- **Decision**: approve

## Reasons

The root cause matches the cited code:

- `e2e/playwright.config.ts:37-52`: `chromium` is the catch-all project (`testIgnore: otherSpecs`), so every
  spec without a prefix that another project owns runs there.
- `e2e/groups.json:3`: `bulk` holds only `chromium` and sets no `workers` key. One group means one
  CI leg on one runner.
- `.github/workflows/tests.yml`: there is one matrix leg per entry in `groups.json`, so more groups
  mean more parallel runners with no workflow edit.

The assessment correctly says the 1-worker cause is not verified. That does not affect the fix,
because option 3 adds runners, not workers. The per-group test counts were measured with `--list`
and are believable.

The remediation stays inside the report. It implements option 3, which the issue's Decision
chose: feature-area groups of at most about 400 tests each. It also covers the issue's Acceptance
items: `check:groups -- --union`, `AGENTS.md`, `docs/operations/fly-deploy.md`, and the
constitution amendment with a version bump and a sync impact report. The other edits follow from
the split or are things the report asks for:

- **Cache-writer condition** (`tests.yml:128`, `matrix.group == 'bulk'`): this must change once
  `bulk` is gone, or no leg saves the cache again.
- **Stale fly-deploy sentence**: rewriting it is part of updating that file for the new group
  layout.

Option 1 (more workers), option 2 (sharding) and option 4 (trimming per-test cost) stay out of
scope.

No existing test is weakened or removed. Every spec still runs in exactly one project, and the
`--union` check proves it. Groups are placed before `templates` to keep the chained-mode order.
Step 7 (a size limit in `check-groups.ts`) only adds a check and is marked optional.

Notes for the fix step:

- Keep the catch-all project so new specs still land somewhere.
- Derive the cache writer from `groups.json` rather than hard-coding a new name, if that is
  practical.
- Step 7 is welcome but not required. If it is done, keep it to a pure size check with no other
  changes to `check-groups.ts`.
