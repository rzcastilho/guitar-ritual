# Contract: Operator notes and PR decision record

**Requirements**: FR-008, FR-012, FR-016, User Story 4, SC-006

## 1. `docs/operations/production-config.md` — new section "Fretmonk rename (feature 020): actions outside the repository"

Must list, each as one bullet with the exact value:

1. Google Cloud OAuth consent screen: application name → "Fretmonk" (logo optional, the reduced hood).
2. Authorized JavaScript origins and the redirect URI `https://<PHX_HOST>/auth/google/callback`: unchanged unless the host changes.
3. Where `GUITAR_RITUAL_TEAM_TOKEN` is set (operator shells, CI secrets): set `FRETMONK_TEAM_TOKEN` to the same `grt_…` value; the old variable is no longer read.
4. Container image: build and push `fretmonk:<tag>`; update deploy target / service names that reference `guitar-ritual`.
5. `DATABASE_URL`: unchanged; the app keeps its production database.
6. Developers keeping local data: `docker compose exec db psql -U postgres -c "ALTER DATABASE guitar_ritual_dev RENAME TO fretmonk_dev"` (with the dev server stopped).
7. Expected after deploy: every user is signed out once; pending Oban jobs named after old workers fail once and are pruned.

The rest of `docs/operations/*` (runbooks and logs) uses the new release paths, module names and DB names.

## 2. Pull request description — decision record

The PR body MUST contain one line per decision:

| Decision | Recorded choice |
|---|---|
| Database | Production via unchanged `DATABASE_URL`; dev/test/e2e renamed; developer `ALTER DATABASE` command |
| Migrations | Module names only; versions unchanged; nothing re-runs |
| Cookie / salts | `_fretmonk_key`; salts unchanged; one-time sign-out |
| Browser storage | localStorage migrated on read; IndexedDB `guitar-ritual` kept; transient names renamed |
| Caches | `fm-offline-v1`; old caches deleted on activate |
| OAuth | Consent screen name updated by operator; URIs unchanged |
| Env vars / secrets / images | `FRETMONK_TEAM_TOKEN` (no fallback); `grt_` kept; `fretmonk:<tag>` image |
| Oban | Old-named pending pruner jobs fail once, accepted |
| Constitution | PATCH 1.4.1: title and `--fm-*` prefix |
| Logo animation | Not adopted in this change |
