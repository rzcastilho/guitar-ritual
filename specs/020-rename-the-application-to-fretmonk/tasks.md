# Tasks: Rename the Application to Fretmonk

**Input**: Design documents from `/specs/020-rename-the-application-to-fretmonk/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/ (rename-map, brand-symbol, client-storage, operator-notes), quickstart.md

**Tests**: Requested by the plan (Constitution "Quality gates"): ExUnit for server changes, Vitest for client changes, Playwright `brand.spec.ts` for the changed screens. Test tasks sit inside the story they cover.

**Organization**: Tasks are grouped by user story. The rename is mechanical and the app does not compile half-renamed, so the code rename is Foundational (Phase 2). Stories then layer on top of it.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies)
- **[Story]**: US1 brand visible, US2 existing users keep data, US3 code and project name, US4 operator notes
- Paths are repository-relative. `data-model.md` is `specs/020-rename-the-application-to-fretmonk/data-model.md`; `contracts/*` are in the same feature directory.

## Path Conventions

Single Phoenix project: `lib/`, `test/`, `assets/` (TS client + Vitest in `assets/test/`), `e2e/` (Playwright), `priv/`, `scripts/`, `rel/`, `docs/`.

---

## Phase 1: Setup

**Purpose**: Capture the baseline so the rename can be checked against it.

- [X] T001 Record the baseline in a scratch file outside the repo (not committed): sorted list of file names in `priv/repo/migrations/`, output of `git grep -inE "guitar.?ritual" | wc -l`, and the list of `--gr-*` names in `docs/system-design/tokens.css`. Used by T031 and T046.
- [X] T002 Confirm the baseline is green before touching anything: run `mix compile --warnings-as-errors`, `mix test` and `npm --prefix assets test` from the repo root and note any pre-existing failures.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Mechanical code rename (R-01, R-02, R-11, R-12). Nothing else can start until the project compiles under the new name.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T003 `git mv` `lib/guitar_ritual.ex` → `lib/fretmonk.ex`, `lib/guitar_ritual_web.ex` → `lib/fretmonk_web.ex`, `lib/guitar_ritual/` → `lib/fretmonk/`, `lib/guitar_ritual_web/` → `lib/fretmonk_web/`, `test/guitar_ritual/` → `test/fretmonk/`, `test/guitar_ritual_web/` → `test/fretmonk_web/` (rename-map § 1)
- [X] T004 Apply the longest-token-first replacements over every tracked file except the allow-list in `contracts/rename-map.md` § 4: `GuitarRitualWeb`→`FretmonkWeb`, `GuitarRitual`→`Fretmonk`, `guitar_ritual_web`→`fretmonk_web`, `guitar_ritual`→`fretmonk`, `guitar-ritual`→`fretmonk`, `GUITAR_RITUAL`→`FRETMONK`, `Guitar Ritual`→`Fretmonk`. Skip `specs/autonomous/guitar-ritual/**`, never rewrite the path string `specs/autonomous/guitar-ritual/` in any other file (constitution, breakdown prompts, earlier specs; rename-map § 4 entry 2, kept for T042 and T045), this feature's directory and seed, `docs/system-design/README.md` and `05-brand.md` history sentences, the `DB_NAME` line in `assets/js/practice/store.ts`, and the two legacy localStorage key literals (restored by hand in T033 and T034).
- [X] T005 Update `mix.exs` (app `:fretmonk`, `Fretmonk.MixProject`, esbuild/tailwind profile names, `rel/fretmonk`) and `config/{config,dev,test,e2e,prod,runtime}.exs` (`:fretmonk`, DB names `fretmonk_dev`, `fretmonk_test<N>`, `fretmonk_e2e`, live-reload paths `lib/fretmonk_web/...`). `DATABASE_URL` handling in `config/runtime.exs` MUST stay unchanged (FR-011; data-model § 1).
- [X] T006 [P] Update release and container files: `rel/overlays/bin/server` and `rel/overlays/bin/migrate` (`./fretmonk`, `Fretmonk.Release.migrate`), `Dockerfile` (`rel/fretmonk`), `scripts/release/build_image.sh` (image `fretmonk:<tag>`, check container `fretmonk-sim-check-<pid>`), `scripts/e2e/start_prod.sh`, `scripts/db/*.sh` (default `BACKUP_DATABASE` = `fretmonk_dev`)
- [X] T007 [P] Update `assets/package.json` and `assets/package-lock.json` (name `fretmonk-assets`), `e2e/package.json`, `e2e/package-lock.json`, `e2e/playwright.config.ts`, `e2e/support/*.ts`, `e2e/tests/*.spec.ts` for the new name (rename-map § 1)
- [X] T008 Rename the team-token env var in `lib/mix/tasks/content.push.ex` and `lib/mix/tasks/templates.push.ex`: read `FRETMONK_TEAM_TOKEN` only, no fallback; unset fails with `set FRETMONK_TEAM_TOKEN`; keep the `grt_` prefix (FR-016)
- [X] T009 Rename module names inside the 13 files in `priv/repo/migrations/*.exs` (`Fretmonk.Repo.Migrations.*`). File names and versions MUST NOT change (FR-015; data-model § 1)
- [X] T010 Run `mix deps.get` if needed, then `mix compile --warnings-as-errors`; fix every remaining reference until it passes. Then `mix gettext.extract --merge` to refresh `priv/gettext/{default,errors}.pot` and `priv/gettext/{en,pt_BR}/LC_MESSAGES/*.po` source references.
- [X] T011 Recreate the dev and test databases under the new names (`mix ecto.reset` for dev, `MIX_ENV=test mix ecto.drop && mix ecto.create`), then run `mix test` and fix failures caused only by the rename (CSS prefix and symbol assertions are fixed in later phases).

**Checkpoint**: The project compiles with 0 warnings under the new name; later phases can begin.

---

## Phase 3: User Story 1 - See the new brand everywhere (Priority: P1) 🎯 MVP

**Goal**: "Fretmonk" and the hood symbol on every surface, with the `--fm-` styling prefix; the pick and old name are gone from the UI.

**Independent Test**: Render each screen in both locales and themes; compare with `docs/system-design/screens/`; `git grep -inE "pick-symbol|pick_symbol"` is empty; the new ExUnit and Playwright tests pass.

### Tests for User Story 1

- [X] T012 [P] [US1] ExUnit test for `hood_symbol/1` in `test/fretmonk_web/components/shell_components_test.exs`: size 24 and 12 give `data-drawing="reduced"` (stroke 5, circle cx 32 cy 39 r 7), size 56 gives `full` (stroke 4, arch path, circle cx 32 cy 41 r 4); `aria-hidden`, class `brand-symbol` (contracts/brand-symbol.md § 1)
- [X] T013 [P] [US1] ExUnit test for static icons in `test/fretmonk_web/static_icons_test.exs`: `priv/static/images/icon.svg` has the outline matrix transform, `stroke-width="5"`, the dot circle, a `prefers-color-scheme: light` block with #ececf4→#14151c and #a5a8ff→#4f52c9, no `<text>`, no external `href`/`src`; `priv/static/favicon.ico` has exactly 2 images (16, 32); `priv/static/images/logo.svg` does not exist
- [X] T014 [P] [US1] ExUnit test for catalog brand strings in `test/fretmonk_web/catalog_brand_test.exs`: no `msgstr` in either `default.po` matches `/guitar.?ritual/i`, none contains `FretMonk`, `Fret Monk` or `FRETMONK`; `app.name` is `Fretmonk` in en-US and pt-BR (brand-symbol § 4)
- [X] T015 [P] [US1] Playwright spec `e2e/tests/brand.spec.ts`: top bar lockup (reduced hood 24, wordmark "Fretmonk"), landing closing panel full hood 56 and footer reduced hood, sign-in, offline and error pages show the lockup, `<title>` contains "Fretmonk", no visible "Guitar Ritual" on those pages in either locale; plus layout checks (Principle VIII) for `/offline` and the 500 page (`/__test__/boom`) at 1440 and 320 with the shared helpers from `e2e/support/` used by `design-conformance-layout.spec.ts`: `expectNoPageHScroll`, `expectTargetsLargeEnough` (44-point targets), and at 1440 the lockup aligned to the page container (`brandX` within 2 of `expectedBrandX`)

### Implementation for User Story 1

- [X] T016 [US1] Rewrite `assets/css` prefix: `--gr-*`→`--fm-*`, `gr-` classes→`fm-` (`gr-numeral`→`fm-numeral`, `gr-media`→`fm-media`), `.pick-symbol`→`.brand-symbol` in `assets/css/{app,offline,media-scope}.css`, `lib/fretmonk_web/**` templates and components, `assets/js/**`, `test/**`, `e2e/**` (rename-map § 3)
- [X] T017 [US1] Rewrite `docs/system-design/tokens.css` with the `--fm-` prefix and header `/* Fretmonk: tokens as custom properties.`, then copy it byte-for-byte to `assets/css/tokens.css`; verify with `cmp docs/system-design/tokens.css assets/css/tokens.css`
- [X] T018 [US1] Replace `pick_symbol/1` with `hood_symbol/1` in `lib/fretmonk_web/components/shell_components.ex` per contracts/brand-symbol.md § 1 (default size 24; reduced ≤ 24, full > 24; outline `currentColor`; dot `var(--fm-color-accent-default)`); no alias kept. Update every caller in `lib/fretmonk_web/components/{layouts,landing_components}.ex` and `lib/fretmonk_web/controllers/page_html/*.heex`, `error_html/{404,500}.html.heex`
- [X] T019 [US1] Set the lockup gap in `assets/css/app.css` and `assets/css/offline.css` to `calc(var(--fm-font-size-h3) / 2)` on `.brand-lockup` (replacing `--fm-space-5`); wordmark display 700 at `--fm-font-size-h3`
- [X] T020 [US1] Use `<.hood_symbol size={56} />` in the landing closing panel (`lib/fretmonk_web/controllers/page_html/landing.html.heex`) and the reduced hood in the landing footer and in `offline.html.heex`
- [X] T021 [P] [US1] Rebuild `priv/static/images/icon.svg` from the reduced hood (contracts/brand-symbol.md § 3); delete `priv/static/images/logo.svg` (`git rm`) and any reference to it
- [X] T022 [US1] Regenerate `priv/static/favicon.ico` with `node scripts/favicon.mjs` from the light render of `icon.svg` (16 and 32)
- [X] T023 [US1] Change the product-name `msgstr` values in `priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po` to "Fretmonk" (app name, sign-in explanation, free-plan FAQ answer, and any other entry naming the product; 8 per locale). Add no entries for unbuilt screens (plan Assumptions). Run `mix gettext.extract --merge` and check `catalog_coverage_test.exs` still passes
- [X] T024 [US1] Update existing tests that assert old class names or the pick (`test/fretmonk_web/**`, `e2e/tests/*.spec.ts`, `assets/test/*.test.ts`) to `brand-symbol`, `fm-*` and the new geometry; run T012–T015 and the affected suites until green

**Checkpoint**: User Story 1 is complete: the brand is visible, the symbol and prefix are consistent, and the catalogs read Fretmonk.

---

## Phase 4: User Story 2 - Existing users keep everything (Priority: P1)

**Goal**: No stored data is lost or duplicated by the upgrade; stale caches are removed.

**Independent Test**: Run the Vitest suites below, then `quickstart.md` upgrade scenario (old DB + old browser profile): plans, exercises, tempos, queued facts and preferences are present.

### Tests for User Story 2

- [X] T026 [P] [US2] Vitest `assets/test/storage_migration.test.ts`: neither, new-only, old-only, both, second call idempotent, throwing `getItem`, throwing `setItem` (old key remains), `undefined` storage (contracts/client-storage.md § 4; transitions in `data-model.md` § 3 "localStorage key migration")
- [X] T027 [P] [US2] Extend `assets/test/session_owner.test.ts`: an old-only device returns the old owner and ends with only `fretmonk-owner`; fakes gain `removeItem`
- [X] T028 [P] [US2] Extend `assets/test/practice_mute.test.ts`: old-only per-owner key is read as on and moved; another owner's old key is untouched
- [X] T029 [P] [US2] Extend `assets/test/sw.test.ts`: with caches `gr-offline-v1` and `fm-offline-v1`, `activate` leaves only `fm-offline-v1` (this file is the only allowed `gr-offline-v1` literal)
- [X] T030 [P] [US2] Add keeper guards: `DB_NAME === "guitar-ritual"` in the outbox/store test under `assets/test/` (e.g. `practice_outbox.test.ts`); a Vitest assertion that `LOCK_NAME`, `CHANNEL_NAME` and `POPUP_NAME` use the new names; an ExUnit assertion in `test/fretmonk_web/user_auth_test.exs` for the `_fm_theme_visit` literal and one in the `theme.ts` test for the same literal
- [X] T031 [P] [US2] ExUnit `test/fretmonk/migrations_test.exs`: the migration file names/versions match the baseline from T001 (13 versions, `20261207170715` … `20261209205634`) and `Ecto.Migrator.migrations(Fretmonk.Repo)` reports every version `:up` (data-model § 1 validation rules)

### Implementation for User Story 2

- [X] T032 [US2] Create `assets/js/storage_migration.ts` exporting `migrateKey(storage, oldKey, newKey)` exactly per contracts/client-storage.md § 1; never throws; the new value is never overwritten; the old key is removed only after the new key holds a value
- [X] T033 [US2] Use `migrateKey` in `assets/js/session_owner.ts` `storedOwnerId` (old `guitar-ritual-owner` kept as one `LEGACY_KEY` constant with the comment "pre-Fretmonk key, migrated on read (feature 020)"; new `fretmonk-owner`); add `removeItem` to `StorageLike`; writers write only the new key
- [X] T034 [US2] Use `migrateKey` in `assets/js/practice/mute_preference.ts` `readMuteVideo` (single `LEGACY_KEY` prefix constant with the same comment; new key `fretmonk:metronome:mute-video:<ownerId|anonymous>`); `writeMuteVideo` writes only the new key
- [X] T035 [P] [US2] Keep the IndexedDB name in `assets/js/practice/store.ts`: `DB_NAME = "guitar-ritual"` with the comment from contracts/client-storage.md § 3 (kept so queued facts and day states written before the rename stay readable; constitution Principle I)
- [X] T036 [P] [US2] Rename transient identifiers: `CHANNEL_NAME = "fretmonk-auth"` and `POPUP_NAME = "fretmonk-google"` in `assets/js/sign_in.ts`; `LOCK_NAME = "fretmonk-outbox"` in `assets/js/practice/outbox.ts`; Logger handler id `fretmonk-error-reporter` (data-model § 4)
- [X] T037 [P] [US2] Rename cookies: session key `_fretmonk_key` in `lib/fretmonk_web/endpoint.ex` (salts `3KEeGTjI` and `DNDCATnE` unchanged) and `_fm_theme_visit` in `lib/fretmonk_web/user_auth.ex` and `assets/js/theme.ts` (data-model § 2)
- [X] T038 [US2] Update `assets/js/sw.ts`: `CACHE_PREFIX = "fm-offline-"`, `CACHE_NAME = "fm-offline-v1"`; the activate handler deletes every cache whose name is not `CACHE_NAME` (FR-014); check `assets/js/app.ts` registration and `assets/css/offline.css` for old names
- [X] T039 [US2] Run `npm --prefix assets test` and `mix test` and fix every failure (the browser-profile upgrade walk is under Pre-merge manual verification)

**Checkpoint**: Upgrade safety is verified by tests; the browser-profile walk is a pre-merge manual check.

---

## Phase 5: User Story 3 - Code and project name Fretmonk (Priority: P2)

**Goal**: One name across code, docs, specs and governance, enforced by a repeatable check.

**Independent Test**: `scripts/check_old_name.sh` passes; `scripts/check.sh` passes with 0 warnings.

- [X] T040 [US3] Create `scripts/check_old_name.sh`: run `git grep -inE "guitar.?ritual"` and fail on any match outside the seven allow-list entries in `contracts/rename-map.md` § 4 (including entry 6 and entry 7, the script itself); also run the `--gr-` check `git grep -nE -- "--gr-|(^|[^a-z_])gr-[a-z]" -- assets lib test e2e docs/system-design`, allowing only `gr-offline-v1` in `assets/test/sw.test.ts`. Make it executable
- [X] T041 [US3] Wire `scripts/check_old_name.sh` into `scripts/check.sh` before the test steps
- [X] T042 [P] [US3] Update `.specify/memory/constitution.md` to 1.4.1: title says Fretmonk, `--gr-*` reference becomes `--fm-*`, Sync Impact Report records PATCH 1.4.0 → 1.4.1 (title and prefix wording only; R-13); keep references to `specs/autonomous/guitar-ritual/`
- [X] T043 [P] [US3] Update `docs/system-design/{README,01..06-*.md}` and `docs/system-design/05-brand.md` to the `--fm-` prefix and Fretmonk, keeping only the historical "designed under the name Guitar Ritual" sentences (allow-list entry 1)
- [X] T044 [P] [US3] Update `README.md`, `AGENTS.md`/`CLAUDE.md` if they name the product, and all `docs/operations/*.md` runbooks and logs: module names, release paths (`bin/fretmonk`), DB names, image names
- [X] T045 [P] [US3] Update earlier specs `specs/0[0-1][0-9]-*/**` and `specs/autonomous/breakdown/**` and `specs/autonomous/ad-hoc/*` (except the 020 seed) to the new name and `--fm-` prefix; leave references to the path `specs/autonomous/guitar-ritual/` unchanged (FR-017)
- [X] T046 [US3] Run `scripts/check_old_name.sh`; resolve every match by renaming it or by adding a commented keeper that is on the allow-list; confirm the counts against T001

**Checkpoint**: The old name only remains in the allowed exceptions, each explained.

---

## Phase 6: User Story 4 - Operators know what to change (Priority: P3)

**Goal**: Operators and reviewers have every external action and decision in writing.

**Independent Test**: Read `docs/operations/production-config.md` and the PR body; each decision in `contracts/operator-notes.md` § 2 has a recorded choice.

- [X] T047 [US4] Add the section "Fretmonk rename (feature 020): actions outside the repository" to `docs/operations/production-config.md` with the seven bullets from contracts/operator-notes.md § 1 (OAuth consent screen name, origins and redirect URI, `FRETMONK_TEAM_TOKEN` replacing the old variable, `fretmonk:<tag>` image and deploy names, unchanged `DATABASE_URL`, the developer `ALTER DATABASE guitar_ritual_dev RENAME TO fretmonk_dev` line (allow-list entry 5), one-time sign-out and pruned Oban jobs)
- [X] T048 [US4] Draft the PR description with the decision table from contracts/operator-notes.md § 2 (database, migrations, cookie/salts, browser storage, caches, OAuth, env vars/secrets/images, Oban, constitution 1.4.1, logo animation not adopted, one-time sign-out) and the bullets from the `### Pre-merge manual verification` section at the end of this file. Save it as `specs/020-rename-the-application-to-fretmonk/pr-body.md` for the orchestrator

---

## Phase 7: Polish & Cross-Cutting Concerns

- [X] T049 Run the full gate `scripts/check.sh` (the `mix precommit` equivalent): compile with warnings as errors, format, ExUnit, Vitest, Playwright e2e against the release build, and the old-name check; fix every failure
- [X] T050 Run the automatable `quickstart.md` sections (§ 1–5) and fix every failure; § 6 and § 7 are under Pre-merge manual verification
- [X] T051 Run `mix precommit` and fix any pending issues

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: none
- **Foundational (Phase 2)**: after Setup; blocks all stories
- **US1 (Phase 3)** and **US2 (Phase 4)**: both after Foundational; independent of each other, except that T016 (prefix) and T024 touch files that T033–T038 also edit (`assets/js/*.ts`), so do those edits in the order T016 → T033
- **US3 (Phase 5)**: after US1 and US2, because the old-name check needs all renames and the keepers in place
- **US4 (Phase 6)**: after Foundational; T048 should wait for US1–US3 results
- **Polish (Phase 7)**: after all stories

### Within Each Story

- Tests first, and see them fail, then implementation
- US1: T016 → T017 → T018 → T019/T020 → T023 → T024; T021 → T022
- US2: T032 before T033 and T034

### Parallel Opportunities

- Foundational: T006 and T007 in parallel after T004
- US1: T012–T015 together; T021 alongside T018–T020
- US2: T026–T031 together; T035, T036, T037 together
- US3: T042–T045 together
- US1 and US2 can proceed in parallel by two developers

## Parallel Example: User Story 2

```text
Task: "Vitest storage_migration.test.ts in assets/test/storage_migration.test.ts"
Task: "Extend session_owner.test.ts in assets/test/session_owner.test.ts"
Task: "Extend sw.test.ts in assets/test/sw.test.ts"
Task: "ExUnit migrations_test.exs in test/fretmonk/migrations_test.exs"
```

## Implementation Strategy

### MVP First (US1 + US2, both P1)

1. Phase 1 and Phase 2 (the app compiles as Fretmonk)
2. Phase 3 (brand) and Phase 4 (data safety). Both are P1 and must ship together: the cookie, cache and storage keys change in Phase 2/4, so shipping the rename without US2 would lose data
3. Validate with the automated suites; the operator walks the upgrade scenario before merge (Pre-merge manual verification)

### Incremental Delivery

1. Foundation → US1 + US2 (MVP) → US3 (enforced check, docs) → US4 (operator notes) → Polish
2. Each phase ends with `mix compile --warnings-as-errors` and the affected suites

## Notes

- [P] tasks touch different files
- Commit after each task or logical group
- The old-name allow-list lives in `contracts/rename-map.md` § 4; anything not on it must be renamed
- Do not add manifest, description or sharing metadata, a logo animation, a new migration or a new dependency (spec, plan)
- T025 was removed (manual screen comparison moved below); IDs are not renumbered

### Pre-merge manual verification

Performed by the operator before merging; results are recorded in the PR description (`pr-body.md`).

- Screen comparison (FR-007, SC-005): compare top bar, landing page (closing panel and footer), sign-in, offline and error screens and the browser tab with `docs/system-design/screens/` at 1440 and 320 wide, dark and light, pt-BR and en-US; report differences caused by this change.
- Device upgrade (US2 scenarios 2–3, SC-003): in a browser profile used with the old build, open the new build and check in DevTools the items in `quickstart.md` § 6 (only new localStorage keys with the old values; IndexedDB `guitar-ritual` still holds queued facts, delivered once after reconnect; only the `fm-offline-v1` cache).
- PR description (SC-006): every row of `contracts/operator-notes.md` § 2 is present.
