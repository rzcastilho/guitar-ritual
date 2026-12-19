# Bug Review: `bulk` browser group is the ~30 min long pole of CI (timed split)

- **Slug**: 051-speed-up-the-bulk-browser-2
- **Decision**: approve

## Reasons

- **Root cause is supported by the cited code.** `e2e/groups.json:3` maps the single group `bulk` to the
  single catch-all project `chromium`. In `e2e/playwright.config.ts:50-51` that project uses
  `testIgnore: otherSpecs`, so every spec without an owning project lands there. That explains why one
  group owns most of the suite and runs on one runner. The other claims also check out:
  - `.github/workflows/tests.yml:130` hard-wires the cache save to `matrix.group == 'bulk'`.
  - The matrix comes from `groups.json` (`tests.yml:86`), so new groups need no matrix edit.
  - `globalSetup` is `reset-templates.ts` (`playwright.config.ts:170`), which explains why the new groups
    must come before `templates`.
  - The constitution is at v1.6.0.
  - The pre-existing `theme-preference` US5-1 failure matches the code: `.tablature-tab` uses
    `--fm-color-border-default` (`assets/css/app.css`), and the test expects `--fm-color-border-control`
    (`e2e/tests/theme-preference.spec.ts:194`).
- **The remediation stays within the report.** The issue picks option 3: split `bulk` into named groups by
  feature area, each with ≤ ~400 tests. It also asks to amend the constitution, update `AGENTS.md` and
  `docs/operations/fly-deploy.md`, and keep `check:groups -- --union` passing. The proposed nine-group split
  does this, and it explicitly rules out workers, shards and per-test trimming (options 1, 2 and 4).
  Supporting edits are direct consequences of removing `bulk` or enforcing the rule the issue asks for:
  - the cache-save condition in `tests.yml`;
  - the > 400-test size check in `check-groups.ts`.

  Basing the split on measured per-file times, rather than test counts, serves the issue's own ≤ 10 min
  acceptance criterion. Attempt 1 showed that test counts alone miss that target.
- **No existing test is weakened or removed.** No spec is changed or skipped. The known `theme-preference`
  failure is left alone and only reported. The `--union` check gets stricter, not looser.
- Notes for the fix step:
  - The constitution rule must keep the issue's wording: ≤ ~400 tests, split by feature area, not sharded,
    not more workers. The duration guidance may be added alongside it.
  - Use `--list` per project to confirm that the regexes put every spec in exactly one project. Watch the
    `clips-` vs `practice-clips-` and `audio-` vs `audit-` overlaps.
  - The assessment repeats one Open Questions line; this does not matter.
