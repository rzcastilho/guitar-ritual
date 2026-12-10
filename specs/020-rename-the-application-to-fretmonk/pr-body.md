## Summary

Renames the application from Guitar Ritual to Fretmonk (closes #43): brand symbol and lockup, UI copy, code and project names (modules, OTP app, release, database names for dev/test/e2e, Docker image), docs, and an enforced old-name check. Existing users keep their data and sessions' local state; no new migration, dependency, manifest or logo animation.

## Decision record

| Decision | Recorded choice |
|---|---|
| Database | Production via unchanged `DATABASE_URL`; dev/test/e2e renamed; developer `ALTER DATABASE` command (see `docs/operations/production-config.md`) |
| Migrations | Module names only; versions unchanged; nothing re-runs |
| Cookie / salts | `_fretmonk_key`; salts unchanged; one-time sign-out |
| Browser storage | localStorage migrated on read; IndexedDB `guitar-ritual` kept; transient names renamed |
| Caches | `fm-offline-v1`; old caches deleted on activate |
| OAuth | Consent screen name updated by operator; URIs unchanged |
| Env vars / secrets / images | `FRETMONK_TEAM_TOKEN` (no fallback); `grt_` kept; `fretmonk:<tag>` image |
| Oban | Old-named pending pruner jobs fail once, accepted |
| Constitution | PATCH 1.4.1: title and `--fm-*` prefix |
| Logo animation | Not adopted in this change |
| One-time sign-out | Every user is signed out once after deploy (cookie name change), accepted |

## Operator actions

See "Fretmonk rename (feature 020): actions outside the repository" in `docs/operations/production-config.md`: consent screen name, `FRETMONK_TEAM_TOKEN`, `fretmonk:<tag>` image and deploy names.

## Pre-merge manual verification

To be performed by the operator before merging; record results here.

- [ ] Screen comparison (FR-007, SC-005): compare top bar, landing page (closing panel and footer), sign-in, offline and error screens and the browser tab with `docs/system-design/screens/` at 1440 and 320 wide, dark and light, pt-BR and en-US; report differences caused by this change.
- [ ] Device upgrade (US2 scenarios 2–3, SC-003): in a browser profile used with the old build, open the new build and check in DevTools the items in `quickstart.md` § 6 (only new localStorage keys with the old values; IndexedDB `guitar-ritual` still holds queued facts, delivered once after reconnect; only the `fm-offline-v1` cache).
- [ ] PR description (SC-006): every row of the decision table above is present.
