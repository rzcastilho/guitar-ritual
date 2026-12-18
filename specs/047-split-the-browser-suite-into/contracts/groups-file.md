# Contract: browser test groups file (`e2e/groups.json`)

The single definition of the browser suite's groups (C-03). Read by:

- `e2e/playwright.config.ts` — to decide the run mode (research.md R-04) and to fail fast at load if a
  project it defines is named by no group or by two;
- `scripts/check.sh browser [group]` — which projects (and worker cap) a group runs; read with `node`;
- `.github/workflows/tests.yml` — the `browser-groups` job emits the group names as the matrix; read
  with `jq` (preinstalled on `ubuntu-24.04`);
- `e2e/support/check-groups.ts` — the coverage check (`coverage-check.md`).

No other file may hold a copy of the group list or of a group's project list.

## Planned content

```json
{
  "groups": [
    { "name": "bulk", "projects": ["chromium"] },
    { "name": "templates", "projects": ["templates"] },
    { "name": "gallery", "projects": ["gallery-read", "gallery-write"] },
    { "name": "community", "projects": ["community-write"] },
    { "name": "audits", "projects": ["conformance-audit", "i18n-pseudo", "audit-045"], "workers": 1 },
    { "name": "quiet", "projects": ["load-faults", "timing"], "workers": 1 }
  ]
}
```

Order of `groups` is the order of the local sequential run (`scripts/check.sh browser`) and of the
legacy chained mode (research.md R-04). Which spec files each project runs is defined in
`e2e/playwright.config.ts` (data-model.md, "Project").

## Rules

| Field | Rule |
|---|---|
| `groups` | Non-empty array. |
| `name` | `^[a-z][a-z0-9-]*$`, unique. Used as CI job label, artifact suffix (`playwright-results-<name>`), `E2E_GROUP` value and CLI argument. |
| `projects` | Non-empty array of exact Playwright project names. |
| `workers` | Optional positive integer; passed as `--workers=<n>` for that group. Absent → Playwright default. |
| Membership | Every Playwright project is named by exactly one group. |
| Closure | In split mode (`E2E_GROUP` set) every `dependencies` entry of a project names a project of the **same** group. |
| Non-empty | Every named project exists and runs at least one spec file. |

Violations are reported by the coverage check, each naming the offending group, project or spec.
