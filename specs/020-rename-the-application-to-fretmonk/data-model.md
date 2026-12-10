# Data Model: Rename the Application to Fretmonk

**Feature**: 020-rename-the-application-to-fretmonk | **Date**: 2026-12-10

This feature adds **no** tables, columns, schemas or migrations. Its "data model" is the set of persisted identifiers that carry the old name, where each one lives, and what happens to the data behind it. The governing rule is the spec's User Story 2: nothing a user stored may be lost or duplicated.

## 1. Server-side persisted state

| Entity | Identifier today | After | Data effect | Requirement |
|---|---|---|---|---|
| Production database | from `DATABASE_URL` (no name in repo) | unchanged | Same database, same rows | FR-011 |
| Dev / test / e2e database | `guitar_ritual_dev`, `guitar_ritual_test<N>`, `guitar_ritual_e2e` | `fretmonk_dev`, `fretmonk_test<N>`, `fretmonk_e2e` | Dev keeps data only after the developer runs `ALTER DATABASE guitar_ritual_dev RENAME TO fretmonk_dev`; test/e2e are recreated | FR-011 |
| `schema_migrations` | 13 versions, `20261207170715` … `20261209205634` | identical versions | No migration re-runs; modules renamed only | FR-015 |
| Migration modules | `GuitarRitual.Repo.Migrations.*` | `Fretmonk.Repo.Migrations.*` | None (Ecto keys by version) | FR-015 |
| `oban_jobs.worker` (pending rows) | `GuitarRitual.{Accounts,Plans,Practice}.Workers.Prune*` | new cron rows name `Fretmonk.*.Workers.Prune*` | Old pending rows fail once (`unknown worker`) and are pruned; pruners are idempotent | Clarification |
| User session rows (`user_sessions`) | unchanged | unchanged | Unreachable until re-sign-in because the cookie key changes; pruned by `PruneSessions` | FR-012 |
| Accounts, plans, exercises, tempo entries, gallery | unchanged | unchanged | None | SC-003 |
| Team tokens | prefix `grt_` | unchanged | Issued tokens keep working | FR-016 |

### Validation rules

- The set of migration file names under `priv/repo/migrations/` MUST be identical before and after (only file contents change).
- `Ecto.Migrator.migrations(Fretmonk.Repo)` on a database migrated by the old code MUST report every version `:up`.

## 2. HTTP state

| Entity | Before | After | Effect |
|---|---|---|---|
| Session cookie key | `_guitar_ritual_key` | `_fretmonk_key` | One-time sign-out (FR-012) |
| Session signing salt | `3KEeGTjI` | unchanged | — |
| LiveView signing salt | `DNDCATnE` | unchanged | — |
| Theme visit cookie | `_gr_theme_visit` | `_fm_theme_visit` | At most one forgotten pre-sign-in theme choice |

## 3. Device-side persisted state

| Entity | Store | Before | After | Policy |
|---|---|---|---|---|
| Device owner | localStorage | `guitar-ritual-owner` | `fretmonk-owner` | Migrate on read |
| Mute-video preference | localStorage | `guitar-ritual:metronome:mute-video:<ownerId\|anonymous>` | `fretmonk:metronome:mute-video:<ownerId\|anonymous>` | Migrate on read, per owner suffix |
| Pending facts outbox + day states | IndexedDB | DB `guitar-ritual` v1, stores `outbox`, `day_states` | **unchanged** (keeper, commented) | Kept |
| Offline shell cache | Cache Storage | `gr-offline-v1` | `fm-offline-v1` | Old deleted on SW activate |

### localStorage key migration — state transitions

For a pair `(old, new)` read through `migrateKey(storage, old, new)`:

| State before read | Action | State after | Returned |
|---|---|---|---|
| neither | none | neither | `null` |
| new only | none | new only | new value |
| old only | `setItem(new, oldValue)`, then `removeItem(old)` | new only | old value |
| both | `removeItem(old)` | new only | new value |
| storage throws | none | unchanged | `null` (callers fall back as today) |

Invariants: idempotent (a second read from any "after" state is a no-op); the old value is removed only after the new key holds a value; a value under the new key is never overwritten by migration.

## 4. Transient (non-persisted) identifiers — renamed without migration

| Identifier | Before | After |
|---|---|---|
| BroadcastChannel (sign-in) | `guitar-ritual-auth` | `fretmonk-auth` |
| Popup window name | `guitar-ritual-google` | `fretmonk-google` |
| Web Lock (outbox flush) | `guitar-ritual-outbox` | `fretmonk-outbox` |
| Logger handler id | `guitar-ritual-error-reporter` | `fretmonk-error-reporter` |
| PubSub server | `GuitarRitual.PubSub` | `Fretmonk.PubSub` |
| Telemetry prefix | `[:guitar_ritual, …]` | `[:fretmonk, …]` |

An old tab and a new tab may briefly hold different lock names; server fact ingestion is idempotent, so no duplicates result.

## 5. Brand assets

| Asset | Source of truth | Shape |
|---|---|---|
| Hood, reduced (≤ 24) | `docs/system-design/brand/symbol-small-{dark,light}.svg` | outline path with `matrix(1 0 0 -1 0 64)`, stroke 5; dot cx 32 cy 39 r 7 |
| Hood, full (> 24) | `docs/system-design/brand/symbol-{dark,light}.svg` | same outline, stroke 4; arch `M21 49v-9a11 11 0 0 1 22 0v9`; dot cx 32 cy 41 r 4 |
| Wordmark | `05-brand.md` § 1 | text "Fretmonk", display 700, 18 in top bar |
| Lockup | `05-brand.md` § 2.2 | symbol 24 + gap 9 + wordmark 18 |
| `icon.svg` | reduced hood + `prefers-color-scheme` switch | outline #ececf4 / #14151c, dot #a5a8ff / #4f52c9 |
| `favicon.ico` | `icon.svg` rendered light at 16 and 32 | PNG-in-ICO, 2 images |
| `logo.svg` (Phoenix default) | — | deleted |
