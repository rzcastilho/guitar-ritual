# Implementation Plan: Rename the Application to Fretmonk

**Branch**: `feature/020-rename-the-application-to-fretmonk` | **Date**: 2026-12-10 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/020-rename-the-application-to-fretmonk/spec.md` (GitHub issue #43)

## Summary

Rename the product from Guitar Ritual to Fretmonk across the user-visible surface, the code and the documentation, and replace the pick symbol with the hood, without breaking existing installs.

Technical approach (details in [research.md](./research.md)):

1. **Mechanical code rename** (R-01, R-12): `git mv` `lib/guitar_ritual*` and `test/guitar_ritual*` to `fretmonk*`, then longest-token-first replacements (`GuitarRitualWeb`→`FretmonkWeb`, `GuitarRitual`→`Fretmonk`, `guitar_ritual_web`→`fretmonk_web`, `guitar_ritual`→`fretmonk`, `guitar-ritual`→`fretmonk`, `GUITAR_RITUAL`→`FRETMONK`, `Guitar Ritual`→`Fretmonk`) over every tracked file outside the allowed exceptions, then `mix gettext.extract --merge`. The compiler with `--warnings-as-errors` is the safety net.
2. **Data safety** (R-02 to R-06): production keeps `DATABASE_URL`; dev/test/e2e databases are renamed; migration files and versions unchanged. Cookie key `_fretmonk_key`, salts kept. A new `assets/js/storage_migration.ts` moves the two localStorage keys on read (the mute key is per owner); IndexedDB `guitar-ritual` is a commented keeper; the service worker cache becomes `fm-offline-v1` and the existing activate handler deletes `gr-offline-v1`.
3. **Brand** (R-08 to R-10): `pick_symbol/1` becomes `hood_symbol/1`, which picks the reduced (≤ 24) or full (> 24) drawing from `docs/system-design/brand/`, draws the outline in `currentColor` and the dot in the accent token. Lockup gap becomes 9 (`calc(var(--fm-font-size-h3) / 2)`). `icon.svg` is rebuilt from the reduced hood; `favicon.ico` is regenerated with `scripts/favicon.mjs`; Phoenix's unused `logo.svg` is deleted. The catalog `msgstr` values that name the product say Fretmonk.
4. **Prefix** (R-07): `--gr-*`→`--fm-*`, `gr-` classes→`fm-`, `pick-symbol`→`brand-symbol`; `docs/system-design/tokens.css` is rewritten with the new prefix and copied byte-for-byte to `assets/css/tokens.css`.
5. **Ops, docs, governance** (R-11, R-13, R-14, R-16): `FRETMONK_TEAM_TOKEN` (no fallback, `grt_` kept), release `fretmonk`, image `fretmonk:<tag>`. Constitution PATCH 1.4.1. Operator section in `docs/operations/production-config.md`. Earlier specs and breakdown prompts updated. A new `scripts/check_old_name.sh` in `scripts/check.sh` enforces SC-001 against the allow-list in [contracts/rename-map.md § 4](./contracts/rename-map.md). Logo animation not adopted.

**Assumptions recorded here** (no human could be asked; headless plan):

- The spec's six product-name catalog strings include three (publish intro, team author label, report intro) whose screens are not built yet. Today's catalogs have no entries for them (the gallery shows "From the team"), so the plan changes the strings that exist and adds none. Rejected alternative: adding catalog entries for screens that do not exist, which would be unused strings and would fail `catalog_coverage_test.exs`.
- The spec's lockup gap is 9, but no space token equals 9, and Principle VIII forbids raw values. The plan uses `calc(var(--fm-font-size-h3) / 2)`, which is the brand rule ("half the wordmark size") written with tokens. Rejected alternative: a new `space.lockup` token, which would grow the token set for one use that the brand rule already defines.
- The two old localStorage key literals are allow-list entry 6 (spec SC-001 Clarification). FR-013 needs them, because the code cannot read the old keys without naming them. Each is a single commented constant (see Complexity Tracking). Rejected alternative: building the string at runtime to hide it from the search, which would defeat the purpose of the search.

## Technical Context

**Language/Version**: Elixir 1.20.5 / Erlang OTP 28.5 (pinned in `mise.toml`); TypeScript on Node 24.23.0 (from `mise.toml`)

**Primary Dependencies**: Phoenix 1.8 + Phoenix LiveView (versions in `mix.lock`), Ecto/Postgrex, Oban, Gettext, esbuild + Tailwind v4 profiles, Vitest (client), @playwright/test 1.65.2 (e2e). No dependency is added or removed.

**Storage**: PostgreSQL 18 via Docker Compose service `db` (port 5432, `pg_isready` healthcheck, `docker compose up --wait`); psql/pg_dump/pg_restore via `docker compose exec db`. Browser: localStorage (2 keys migrated), IndexedDB `guitar-ritual` (kept), Cache Storage (`fm-offline-v1`). No schema change and no new migration.

**Testing**: ExUnit (`mix test`, the DataCase/ConnCase suites and LazyHTML assertions), Vitest (`npm --prefix assets test`), Playwright e2e against the release build (`npm --prefix e2e test`), all run by `scripts/check.sh` (the precommit gate), plus the new `scripts/check_old_name.sh`.

**Target Platform**: Linux server (Elixir release in a container image `fretmonk:<tag>`), and evergreen browsers on desktop and mobile.

**Project Type**: Web application. It is a Phoenix monolith with a TypeScript client bundle in `assets/`.

**Performance Goals**: No change. The rename adds no runtime work beyond one localStorage lookup per migrated key on first read.

**Constraints**: Users lose no data: the production database, the migration versions, the queued offline facts and the device preferences must all survive. The build has 0 compile warnings. The practice engine keeps working offline (Principle I). Every rename must be compatible with an old tab still open during the upgrade, which is why server ingestion stays idempotent.

**Scale/Scope**: 458 tracked files mention the old name, and 117 `--gr-*` custom properties need the new prefix. The rename moves 6 paths, edits 13 migration modules and 16 catalog `msgstr` values (8 per locale), and changes the 2 static icons. 1 shell component changes, and 1 client module is new.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Checked against `.specify/memory/constitution.md` v1.4.0 (amended to 1.4.1 by this feature, wording only).

- [x] **I. Practice never stalls**: the IndexedDB outbox `guitar-ritual` keeps its name, so queued facts survive the upgrade, and fact ingestion stays idempotent, so the renamed Web Lock cannot cause duplicates (R-05). The offline service worker keeps working and only changes its cache name (R-06).
- [x] **II. Durable data on the server, timing and audio on the device**: no data moves between server and client. The production database is reached through the unchanged `DATABASE_URL`, and owner checks are untouched (R-02).
- [x] **III. Timing and audio accuracy**: N/A. The feature changes no timing or audio code. The metronome, timer and tuner modules change only their storage key strings (the mute preference), and no scheduling logic changes, so the Principle III limits are not re-measured.
- [x] **IV. Privacy and untrusted content**: no new data is collected or exposed. The storage migration copies device-local values only between keys on the same device (R-04).
- [x] **V. Accessible and bilingual by construction**: the hood is `aria-hidden` and the wordmark text gives the accessible name. Every name change goes through the gettext catalogs in pt-BR and en-US, with no hard-coded text, and the lockup contrast is unchanged ([contracts/brand-symbol.md](./contracts/brand-symbol.md)).
- [x] **VI. Agnostic specs, technical decisions in the plan**: spec.md stays behavioral, and every technical choice is in this plan and research.md. The approach is a mechanical rename with one small helper and no new infrastructure.
- [x] **VII. Autonomous development by default**: built by the autonomous tool through specify → clarify → plan → tasks → analyze → implement → converge. Every decision is verifiable from these artifacts. The screen comparison is listed for the operator as pre-merge manual verification.
- [x] **VIII. Design system conformance**: the symbol, lockup and icons follow `05-brand.md` and `brand/*.svg`. Styles keep using tokens: `--fm-*`, the gap as `calc` of the h3 token, and `currentColor` for the outline. `tokens.css` is regenerated and stays byte-identical in both places. The constitution's `--gr-*` reference is amended to `--fm-*` (PATCH 1.4.1), and the changed screens (top bar, landing, sign-in, offline, error) get Playwright assertions plus the manual 1440/320 comparison; `/offline` and the 500 page also get automated no-overflow, 44-point-target and container-alignment checks in `e2e/tests/brand.spec.ts` (T015), since the existing layout specs do not cover them. The icon geometry test lives in `test/fretmonk_web/static_icons_test.exs` (T013), keeping spec.md free of file names.
- [x] **Technology Stack**: no stack item changes. Elixir/Phoenix, LiveView, PostgreSQL, the TypeScript hook, IndexedDB offline queue, Oban, Google OAuth and Gettext are all kept, and no dependency is added.
- [x] **Repository language (en-US)**: all artifacts, code comments, commit messages and the PR description are in en-US. The Portuguese text lives only in `priv/gettext/pt_BR`.
- [x] **Quality gates**: server changes get ExUnit tests (migration versions, icon geometry, symbol component, catalog strings, team-token env var), and client changes get Vitest tests (storage migration, SW cache cleanup, IDB keeper). `scripts/check.sh` plus the new old-name check form the gate, and the human-only checks stay under pre-merge manual verification.
- [x] **Governance (amendment)**: PATCH 1.4.0 → 1.4.1 covers the title and the `--fm-*` wording only, and no principle changes. The rationale and the impact on planned features (none beyond the prefix wording) go in the PR, as Governance requires (R-13).

**Post-design re-check (after Phase 1)**: all gates still pass. The design adds one client module (`storage_migration.ts`), one shell component change (`hood_symbol/1`) and one check script. There is no new service, table or dependency. Allow-list entries 6 and 7 are in the spec's SC-001 list; entry 6 is justified in Complexity Tracking.

## Project Structure

### Documentation (this feature)

```text
specs/020-rename-the-application-to-fretmonk/
├── spec.md              # Feature specification (specify + clarify)
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01 … R-16
├── data-model.md        # Phase 1: persisted identifiers and their fate
├── quickstart.md        # Phase 1: validation guide
├── contracts/
│   ├── rename-map.md        # Before/after identifiers + SC-001 allow-list
│   ├── brand-symbol.md      # hood_symbol/1, lockup, icon.svg, favicon.ico
│   ├── client-storage.md    # migrateKey contract, keepers, renamed transient ids
│   └── operator-notes.md    # production-config.md section + PR decision record
├── checklists/          # From specify
└── tasks.md             # Phase 2 (/speckit-tasks; not created here)
```

### Source Code (repository root)

These are the paths that exist today and what happens to each. The `fretmonk` paths are the results of `git mv`.

```text
mix.exs                         # app :fretmonk, Fretmonk.MixProject, build aliases
config/{config,dev,test,e2e,prod,runtime}.exs   # :fretmonk, DB names, profiles, live-reload paths
lib/guitar_ritual.ex            → lib/fretmonk.ex
lib/guitar_ritual_web.ex        → lib/fretmonk_web.ex
lib/guitar_ritual/              → lib/fretmonk/          # contexts, repo, release, workers, observability
lib/guitar_ritual_web/          → lib/fretmonk_web/
│   ├── endpoint.ex             # session key _fretmonk_key
│   ├── user_auth.ex            # _fm_theme_visit
│   ├── telemetry.ex            # fretmonk.repo.query.*
│   ├── components/shell_components.ex   # hood_symbol/1 replaces pick_symbol/1
│   ├── components/layouts.ex, landing_components.ex
│   └── controllers/page_html/{landing,offline}.html.heex, error_html/{404,500}.html.heex
lib/mix/tasks/{content,templates}.push.ex      # FRETMONK_TEAM_TOKEN
priv/repo/migrations/*.exs      # module names only; file names unchanged
priv/gettext/{default,errors}.pot, {en,pt_BR}/LC_MESSAGES/*.po   # msgstr + source refs
priv/static/images/icon.svg     # reduced hood
priv/static/images/logo.svg     # deleted
priv/static/favicon.ico         # regenerated
assets/css/{tokens,app,offline,media-scope}.css   # --fm-*, .brand-symbol, lockup gap
assets/js/storage_migration.ts  # NEW
assets/js/{session_owner,sign_in,sw,theme,app}.ts, assets/js/plan/model.ts
assets/js/practice/{mute_preference,outbox,store}.ts
assets/test/*.test.ts           # + storage_migration.test.ts (NEW)
assets/package.json, package-lock.json   # name fretmonk-assets
test/guitar_ritual/             → test/fretmonk/          # + migrations_test.exs (NEW)
test/guitar_ritual_web/         → test/fretmonk_web/
test/support/*.ex, test/test_helper.exs
e2e/{package.json,package-lock.json,playwright.config.ts}, e2e/support/*.ts, e2e/tests/*.spec.ts  # + brand.spec.ts (NEW)
rel/overlays/bin/{server,migrate}             # ./fretmonk
Dockerfile                                    # rel/fretmonk
scripts/check.sh                              # + check_old_name.sh
scripts/check_old_name.sh                     # NEW
scripts/db/*.sh, scripts/e2e/start_prod.sh, scripts/release/build_image.sh
docs/system-design/{tokens.css,README.md,05-brand.md,0[1-6]-*.md}
docs/operations/*.md                          # incl. new operator section in production-config.md
.specify/memory/constitution.md               # PATCH 1.4.1
README.md
specs/0NN-*/**, specs/autonomous/breakdown/**, specs/autonomous/ad-hoc/* (except 020 seed)
```

**Structure Decision**: The existing single Phoenix project layout stays as it is: `lib/` holds the server, `assets/` the client bundle and Vitest tests, `test/` the ExUnit suites, `e2e/` the Playwright suites, `priv/` the migrations, gettext and static files, and `scripts/`, `rel/` and `docs/` the operations material. The feature renames `lib/guitar_ritual{,_web}` and `test/guitar_ritual{,_web}` to `fretmonk{,_web}` and moves no other directory. `specs/autonomous/guitar-ritual/` (the macro specification) stays where it is, by spec decision.

### Execution order (input for `/speckit-tasks`)

1. Rename `git mv` paths and the code identifiers (R-01), then compile with warnings as errors. Config, DB names, release, image, scripts and the env var (R-02, R-11) come in the same step, because the app does not compile half-renamed.
2. Cookie key, theme visit cookie, transient client identifiers, SW prefix, IDB keeper comment (R-03, R-05, R-06).
3. `storage_migration.ts` + call sites + Vitest (R-04).
4. Prefix `--gr-`→`--fm-`, classes, tokens.css regeneration (R-07).
5. `hood_symbol/1`, lockup gap, landing 56 full, offline page; `icon.svg`, `favicon.ico`, delete `logo.svg` (R-08, R-09).
6. Catalog `msgstr` values + `mix gettext.extract --merge` (R-10).
7. Tests: migration versions, icon geometry, symbol component, catalog brand strings, team token env var, e2e `brand.spec.ts`; update existing tests for renamed classes and literals.
8. Docs: constitution PATCH, `docs/system-design`, `docs/operations` (operator section), README, earlier specs/breakdown (R-13).
9. `scripts/check_old_name.sh` wired into `scripts/check.sh` (R-14), then the full `scripts/check.sh` run (`mix precommit` equivalent).
10. PR body with the decision record ([contracts/operator-notes.md § 2](./contracts/operator-notes.md)).

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Old localStorage key literals (`guitar-ritual-owner`, `guitar-ritual:metronome:mute-video`) stay in `session_owner.ts` and `mute_preference.ts` and their tests. This is allow-list entry 6 in the spec's SC-001 list. | FR-013 requires migrating values written under the old keys. Code cannot read a key without naming it. | Dropping the migration would lose the device owner and mute preference (US2). Building the string at runtime would hide the name from the search instead of explaining it. |
| IndexedDB name `guitar-ritual` kept (spec exception 4) | Moving queued facts between databases risks losing or duplicating them (Principle I) | Copying to a `fretmonk` IDB is not atomic across tabs or crashes |
| New script `scripts/check_old_name.sh` | Makes SC-001 a repeatable gate rather than a one-off manual grep | A manual grep in the PR is not repeatable and would let the old name drift back in |
