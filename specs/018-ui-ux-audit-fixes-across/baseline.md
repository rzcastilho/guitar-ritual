# Baseline gate (T001)

`scripts/check.sh` run on the unchanged tree (container: no `priv/static` build, template exercises not seeded). Pre-existing failures, for the PR notes:

- `mix format --check-formatted`, `mix compile --warnings-as-errors`, `gettext.extract --check-up-to-date`: pass.
- `MIX_ENV=test mix test`: 1076/1077 tests pass. Fails: `OfflineTest` "GET /sw.js is served revalidated, not cached" (404; `priv/static/sw.js` is a build output not present in this tree).
- `npm --prefix assets run typecheck` and `npm --prefix assets test` (676 tests): pass.
- `npm --prefix e2e test`: 721 passed, 10 failed, 8 did not run, 3 skipped. All failures are in the `[templates]` project (`templates-a11y`, `templates-customize`, `templates-plan`, `templates-readonly`, `templates-update`); `#template-customize` is never found, i.e. the template exercises are not seeded in this environment.
