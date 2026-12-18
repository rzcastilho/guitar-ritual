# Contract: group coverage check

**Command**: `npm --prefix e2e run check:groups` (script `node --disable-warning=MODULE_TYPELESS_PACKAGE_JSON support/check-groups.ts`; Node 24
strips the types natively). Called by `scripts/check.sh fast`, so it runs in the `Fast checks` job on
every pull request (C-06).

**Needs**: `npm --prefix e2e ci` (no browser download, no server, no database). The fast CI job gains
that install step.

**Budget**: under 1 minute (SC-007). Measured locally: `playwright test --list` over all 189 files
takes about 20 s.

## How it works

1. Reads `e2e/groups.json` (validates the shape of `groups-file.md`).
2. Runs `playwright test --list --reporter=json` once; `--list` starts neither the web server nor
   `globalSetup`. From the JSON it builds: project → spec files, and the project list with each
   project's `dependencies` (from the loaded config). The script sets `E2E_GROUP` to the first group's name so the config loads in split mode, where closure is checked.
3. Lists `e2e/tests/**/*.spec.ts` on disk.
4. Checks, and collects **every** violation before exiting:

| Check | Failure line |
|---|---|
| Each spec file on disk is run by at least one project | `spec in no group: <file>` |
| Each spec file is run by projects of exactly one group, and by exactly one project | `spec in more than one group: <file> (<groupA>, <groupB>)` / `spec in more than one project: <file> (<p1>, <p2>)` |
| Each project matches exactly one group filter | `project in no group: <project>` / `project in more than one group: <project>` |
| Each group filter matches at least one project | `group entry matches no project: <group> → <filter>` |
| Each project runs at least one spec | `group entry matches no spec: <group> → <project>` |
| Dependencies stay inside the group | `cross-group dependency: <project> (<group>) → <dep> (<other group>)` |
| Every file in the config's read-only list (`GALLERY_READ_ONLY`) exists | `read-only list names a missing spec: <file>` |

**Exit**: `0` and one line `browser groups: <n> groups, <p> projects, <s> specs, all assigned once`
when clean; `1` after printing every failure line otherwise.

## Union check (SC-004, FR-006)

The same script, with `--union`, also asserts the test-level invariant: the multiset of test IDs
(`project-independent file › title path`) from `--list` per group, concatenated over groups, equals
the set from one `--list` of the whole suite, with no ID twice. Prints the per-group test counts.
Used by the quickstart and by the final validation task, not on every pull request (it is the same
data, so it is cheap, but the per-file check above is what C-06 requires).
