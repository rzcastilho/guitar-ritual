---

description: "Task list for 057-account-tiers (account tiers and one source for limits)"
---

# Tasks: Account tiers and one source for limits

**Input**: Design documents from `/specs/057-account-tiers/`

**Prerequisites**: plan.md, spec.md, research.md (R-01..R-12), data-model.md, contracts/ (`entitlements-api.md`, `client-entitlements.md`, `export-account.md`), quickstart.md

**Tests**: Included. plan.md and quickstart.md require ExUnit, Vitest and targeted Playwright runs (`test:only`) for every moved limit site; the final gate is `scripts/check.sh fast`. The full browser suite is NOT run in the session (CI merge gate with the `e2e` label).

**Organization**: Tasks are grouped by user story. Story priorities: US1 P1, US2 P1, US4 P1, US3 P2, US5 P2.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1..US5 from spec.md
- Constrained fields are cited as `data-model.md` + `Entity.field`: `users.tier` for the stored column (§ 1) and `Entitlements.<key>` for entries of the tier table (§ 2) or the safety table (§ 3). Values are not repeated here; the canonical definitions win.

## Path Conventions

Phoenix monolith: `lib/fretmonk/` (contexts), `lib/fretmonk_web/` (web), `priv/repo/migrations/`, `assets/js/` + `assets/test/` (device TypeScript, Vitest), `test/` (ExUnit), `e2e/tests/` (Playwright). All artifacts in en-US; UI strings stay in the PT/EN catalogs.

---

## Phase 1: Setup

**Purpose**: Confirm the working environment; no new dependency, route or screen is added.

- [X] T001 Bring up the database and baseline: run `docker compose up --wait db`, `mix deps.get`, `npm --prefix assets ci`, then `mix test test/fretmonk/plans_test.exs test/fretmonk/exercises_test.exs test/fretmonk/data_export_test.exs` to confirm a green baseline before any edit (record failures, if any, as pre-existing in the PR notes)
- [X] T002 Re-read the current code at every site in research R-01 (`lib/fretmonk/plans.ex`, `lib/fretmonk/gallery/plan_input.ex`, `lib/fretmonk/exercises/exercise.ex`, `lib/fretmonk/exercises/tablature.ex`, `lib/fretmonk/templates/material_input.ex`, `lib/fretmonk/publications.ex`, `lib/fretmonk_web/live/exercise_editor_live.ex`, `lib/fretmonk_web/controllers/test_support_controller.ex`, `assets/js/tablature/variations.ts`) and note any limit site missing from R-01 in the PR description; add a task to this file for each one found

---

## Phase 2: Foundational (blocking prerequisites)

**Purpose**: The stored tier and the one place. Every story reads these.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T003 Generate the migration with `mix ecto.gen.migration add_tier_to_users` and fill `priv/repo/migrations/<timestamp>_add_tier_to_users.exs`: `alter table(:users)` adds `tier` per `data-model.md` `users.tier` (type, NOT NULL, default as defined there), then `create constraint(:users, :users_tier_check, ...)` for the two stable names; `down` drops the constraint and the column; no backfill script. Run `mix ecto.migrate` and `MIX_ENV=test mix ecto.migrate`
- [X] T004 Add `field :tier, Ecto.Enum, values: [:free, :pro], default: :pro` to `lib/fretmonk/accounts/user.ex` per `data-model.md` `users.tier`; do NOT add `:tier` to any `cast/3` list (identity, preference, profile changesets)
- [X] T005 Keep `:tier` out of the `on_conflict: {:replace, [...]}` list of `Accounts.upsert_user/5` in `lib/fretmonk/accounts.ex` (new row takes the struct default; returning sign-in leaves the stored tier untouched) per `data-model.md` `users.tier`
- [X] T006 Create `lib/fretmonk/entitlements.ex` (`Fretmonk.Entitlements`) per `contracts/entitlements-api.md`: types; compile-time tables for both tiers with every key of `data-model.md` `Entitlements.exercises`, `Entitlements.plans`, `Entitlements.active_plans`, `Entitlements.clips_per_exercise`, `Entitlements.audio_links_per_exercise`, `Entitlements.tablatures_per_exercise`, `Entitlements.kept_takes_per_exercise`, `Entitlements.history_weeks` (`:unlimited` as an explicit value, never a big number); the capability sets of `data-model.md` § 2 (`MapSet` per tier); `safety/1` for `Entitlements.blocks_per_day`, `Entitlements.measures_per_tablature`, `Entitlements.take_ms`, `Entitlements.publications_per_window`, `Entitlements.publication_window_s` (same for every account, never `:unlimited`); functions `tiers/0`, `for_tier/1` (unknown/nil/string → Pro + `Logger.warning` with the user id only), `for_user/1`, `for_scope/1`, `for_user_id/1` (one `SELECT tier FROM users WHERE id = $1`, missing row → Pro), `team_content/0` (the Pro entry), `limit/2` (subject may be `t()`, `Scope`, or `User`), `within?/2` (`count < limit`, always true for `:unlimited`), `at_limit?/2`, `capability?/2`. No function reads params/session/client data or writes the tier

**Checkpoint**: Column, schema field and the one place exist; stories can start.

---

## Phase 3: User Story 1 — Every account has a tier and keeps today's limits (Priority: P1) 🎯 MVP

**Goal**: Every account is on Pro; every existing limit check reads `Entitlements` and refuses at exactly today's counts with today's messages; nothing visible changes.

**Independent Test**: With a pre-existing and a new account, both are Pro; create plans up to 100, add 20 clips, 20 audio links, 8 variations: allowed up to the limit, refused beyond with the same messages; >30 exercises is allowed.

### Tests for User Story 1

- [X] T007 [P] [US1] Create `test/fretmonk/entitlements_test.exs`: Pro table equals today's values and all capabilities included (`data-model.md` `Entitlements.plans`, `Entitlements.active_plans`, `Entitlements.clips_per_exercise`, `Entitlements.audio_links_per_exercise`, `Entitlements.tablatures_per_exercise`); `:unlimited` for `Entitlements.exercises`, `Entitlements.kept_takes_per_exercise`, `Entitlements.history_weeks` on Pro; `within?/2` incl. `:unlimited` and `within?(0, 0) == false`; `for_tier/1` with `nil`, `:gold`, `"gold"` → Pro and a captured warning without personal data; `for_user_id/1` reads the stored tier (set Free with `Repo.update_all` in the test only) and a missing id → Pro; `team_content/0` is the Pro entry
- [X] T008 [P] [US1] Extend `test/fretmonk/accounts_test.exs`: a user created by `upsert_user/5` is `:pro`; a pre-existing row (inserted by SQL without the column) reads `:pro`; the database refuses `tier = 'gold'` and NULL (`users_tier_check`, NOT NULL; `data-model.md` `users.tier`)
- [X] T009 [P] [US1] Extend `test/fretmonk/plans_test.exs` (and `test/fretmonk/plans/` where the limits are tested): replace every `Plans.max_plans/0` / `Plans.max_active_plans/0` use with `Entitlements` reads; assert create, duplicate and gallery/ready copy succeed at one below `Entitlements.plans` for Pro and are refused with `{:limit, max}` at the limit; a Free user (set by `Repo.update_all`) is refused at the Free value read from `Entitlements`, proving the check reads the stored tier
- [X] T010 [P] [US1] Extend `test/fretmonk/exercises_test.exs` and `test/fretmonk/exercises/` for `Exercise.changeset/3`: clips and audio items accepted up to the limit passed in and refused beyond with `clip.error.limit` / `audio.error.limit` keeping `count:`; `:unlimited` skips the length validation; more than 30 exercises can be created on Pro
- [X] T011 [P] [US1] Extend the tablature tests under `test/fretmonk/exercises/` for `Tablature.decode_list_at/2`: accepts up to the passed max, returns `{:limit, max, nil}` beyond; arity-1 version no longer exists; `Tablature.max_measures/0` equals `Entitlements.safety(:measures_per_tablature)`
- [X] T012 [P] [US1] Extend `test/fretmonk/templates_test.exs` and `test/fretmonk/templates/`: a team template with the Pro maximum of tablature variations (8) is accepted and one more is refused; the clips/audio problem text is built from `Entitlements.team_content()`

### Implementation for User Story 1

- [X] T013 [US1] `lib/fretmonk/plans.ex`: remove `@max_plans`, `@max_active_plans`, `max_plans/0`; `check_plan_limit/1`, create and duplicate (`{:limit, ...}`) and the docstrings read `Entitlements.limit(Entitlements.for_user_id(user_id), :plans)` via `within?/2`, with the tier read inside the transaction/`with_request/4` that counts (R-06); keep the refusal shapes from `contracts/entitlements-api.md`
- [X] T014 [US1] `lib/fretmonk/exercises/exercise.ex`: `changeset/3` takes entitlements and validates `:clips` / `:audio_items` with `max:` the account's limit only when it is an integer (R-07); `template_changeset/2` uses `Entitlements.team_content()`; no default argument for the entitlements
- [X] T015 [US1] `lib/fretmonk/exercises.ex`: `create_exercise/3`, `update_exercise/4` and `change_exercise` pass the account's entitlements (`for_user_id/1` in writes, `for_scope/1` for form changes) to `Exercise.changeset/3`; update every caller and test call of the changed arities
- [X] T016 [P] [US1] `lib/fretmonk/exercises/tablature.ex`: replace `decode_list_at/1` with `decode_list_at/2` taking the max variations, remove `@max_variations` and `max_variations/0`, make `@max_measures` / `max_measures/0` delegate to `Entitlements.safety(:measures_per_tablature)`; `check_count` uses the argument
- [X] T017 [US1] `lib/fretmonk/templates/material_input.ex`: remove `@max_entries`; read clips/audio/tablature maxima from `Entitlements.team_content()` and build the fixed English problem text ("send a list of at most N clips") from it; pass the tablature max to `Tablature.decode_list_at/2` (depends on T016)
- [X] T018 [US1] `lib/fretmonk_web/live/exercise_editor_live.ex`: remove `@max_clips` / `@max_audio`; the add guards, the `audio.error.limit` alert `count:` and the `Enum.take` on load use `Entitlements.for_scope(scope)` limits (`:unlimited` never taken/never refused); own-exercise tablature decoding passes `:tablatures_per_exercise`; assign `max_tablatures` from `Entitlements.for_scope/1` for T020 (depends on T014, T016)
- [X] T019 [P] [US1] `lib/fretmonk_web/controllers/test_support_controller.ex`: seeding that reaches plan/active-plan limits (`seed_active_limit/2`, plan seeding) reads `Entitlements.limit(scope, :active_plans)` / `:plans`; remove any literal number
- [X] T020 [US1] `lib/fretmonk_web/components/exercise_components.ex`: render `data-max-tablatures={@max_tablatures}` on the existing `#tablature-editor` element, integer ≥ 1, per `contracts/client-entitlements.md` (omit the attribute for `:unlimited`); no other markup change (depends on T018)
- [X] T021 [P] [US1] `assets/js/tablature/variations.ts`: delete `MAX_TABLATURES`; add `max: number` to `VariationsState`; `canAdd(state)` is `state.items.length < state.max`; a missing/invalid max allows adding (device never refuses sooner than the server)
- [X] T022 [US1] `assets/js/tablature/editor.ts`: in `mounted()` parse `data-max-tablatures` once with `Number.parseInt(..., 10)` into the variations state; show the limit message with `tn("tablature.variations.limit", state.max)` (depends on T021)
- [X] T023 [P] [US1] `assets/js/i18n/locales/en-US.json` and `assets/js/i18n/locales/pt-BR.json`: turn `tablature.variations.limit` into a plural entry bound to `{count}` per `contracts/client-entitlements.md` (en: one "tablature", other "tablatures"; pt: one "tablatura", other "tablaturas"); the text for 8 stays word for word today's
- [X] T024 [P] [US1] Add/extend the Vitest tests in `assets/test/` (tablature variations): `canAdd` follows `state.max`, a changed max changes the cut-off with no other edit, invalid/missing max allows adding, the message renders today's exact text for 8 in both locales; run `npm --prefix assets test -- tablature`
- [X] T024a [P] [US1] (found by T002, missing from R-01) `priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po`, `lib/fretmonk_web/components/exercise_components.ex` (lines ~1248 and ~1488): `clip.limit_reached` and `audio.limit_reached` state "20" literally in both locales; make them plural entries bound to `%{count}` (text for 20 stays word for word today's) and pass the account's limit from the editor assigns (T018); skipped when the limit is `:unlimited`; regenerate `.pot`/`.po` with `mix gettext.extract --merge`
- [X] T024b [P] [US1] (found by T002, missing from R-01) `lib/fretmonk/templates/material_input.ex` line ~120: the fixed problem text "send 1 to 8 tablatures" holds the tablature maximum as a literal; build it from the `Entitlements.team_content()` tablature max like the clips/audio text in T017 (depends on T017)
- [X] T025 [P] [US1] Extend `test/fretmonk_web/live/exercise_editor_live_test.exs`: `#tablature-editor` carries `data-max-tablatures` equal to `Entitlements.limit(scope, :tablatures_per_exercise)`; clip and audio add guards refuse at the limits with today's messages; assert via `has_element?` / `element/2`
- [X] T026 [US1] Run `mix test` for the files in the quickstart rows "Plan limits", "Clip, audio and tablature limits" and `npm --prefix e2e run test:only -- clips-errors audio-errors tablature-variations plans-limits plan-limits`; fix regressions at their site (existing e2e specs are expected unchanged; no new spec)

**Checkpoint**: US1 complete — Pro everywhere, every limit site reads `Entitlements`, no visible change. This is the MVP.

---

## Phase 4: User Story 2 — The active-plan limit message follows the tier (Priority: P1)

**Goal**: Active-plan refusal keeps its message word for word; its number and threshold come from the same tier value on every screen.

**Independent Test**: With 3 active plans on Pro, activating a fourth from the plan list, plan page and gallery plan is refused with the existing message stating 3; the rendered `count` equals `Entitlements.limit(scope, :active_plans)`.

### Tests for User Story 2

- [X] T027 [P] [US2] Extend `test/fretmonk/plans_test.exs`: `activate_plan/3` refuses at `Entitlements.active_plans` using the stored tier read in the same transaction; the existing concurrent-activation test still passes; a modified entitlements entry (`put_in(Entitlements.for_tier(:pro).limits.active_plans, 2)`) passed to the pure check moves threshold and number together (R-12)
- [X] T028 [P] [US2] Extend `test/fretmonk_web/live/plans_live_test.exs`, `plan_live_test.exs`, `gallery_plan_live_test.exs`: the refusal message element shows the number `Entitlements.limit(scope, :active_plans)` (not a literal 3) on each screen; Gettext text unchanged in PT and EN

### Implementation for User Story 2

- [X] T029 [US2] `lib/fretmonk/plans.ex`: replace `max_active_plans/0` with `max_active_plans(scope)` returning `Entitlements.limit(scope, :active_plans)`; `activate_plan/3` compares with `Entitlements.within?/2` using `for_user_id/1` inside `with_request/4` / `Plans.Ledger.run/5`'s locked section
- [X] T030 [P] [US2] `lib/fretmonk_web/live/plans_live.ex`, `lib/fretmonk_web/live/plan_live.ex`, `lib/fretmonk_web/live/gallery_plan_live.ex`: bind `count:` of `plans.error.active_limit` to `Plans.max_active_plans(scope)`; `priv/gettext/` keys and texts stay unchanged
- [X] T031 [US2] Run `mix test` for the three LiveView tests plus `npm --prefix e2e run test:only -- plans-limits plan-limits plans-multi-active gallery-plan`

**Checkpoint**: US2 complete; the message number follows the tier on all three screens.

---

## Phase 5: User Story 4 — A request cannot claim another tier or limit (Priority: P1)

**Goal**: Only the stored tier decides; tampered requests change no result and no stored tier.

**Independent Test**: Each tier-affecting action called with extra `tier`/`limit` params gives the same result as without them; profile/preference updates and sign-in cannot change the stored tier.

### Tests for User Story 4

- [X] T032 [P] [US4] Extend `test/fretmonk/accounts_test.exs`: profile and preference changesets/updates with `"tier" => "free"` (string and atom keys) leave `users.tier` unchanged; a returning sign-in through `upsert_user/5` after the stored tier is changed with `Repo.update_all` (test only) keeps the stored value (`data-model.md` `users.tier`)
- [X] T033 [P] [US4] Add tamper tests in `test/fretmonk_web/live/plans_live_test.exs`, `plan_live_test.exs`, `exercise_editor_live_test.exs` and a controller test for export (`test/fretmonk_web/controllers/`): create plan, activate plan, add clip, add audio link, add variation and export called with extra `tier`/`limit` fields (and a forged `tier` query/header/cookie) give exactly the result without them; the stored tier is unchanged afterwards
- [X] T034 [US4] Review that no code path reads a tier or limit from params, session, headers or cookies: `grep -rn "\"tier\"\|\"limit\"\|max_" lib/fretmonk_web` and confirm; fix any hit (expected: none)

**Checkpoint**: US4 complete.

---

## Phase 6: User Story 3 — The data export states the account's tier (Priority: P2)

**Goal**: Export account section gains `"tier"`; everything else identical.

**Independent Test**: Export from any account; `account.tier == "pro"`, `format_version == 1`, everything else as before.

### Tests for User Story 3

- [X] T035 [P] [US3] Extend `test/fretmonk/data_export_test.exs`: `account.tier` is `"pro"` for a default account and `"free"` for an account set Free by `Repo.update_all`; key order places `"tier"` after `"sign_in_provider"` and before `"created_at"`; `format_version` is still 1; the rest of the document is unchanged for the same data and clock (compare against a map built without the tier key)

### Implementation for User Story 3

- [X] T036 [US3] `lib/fretmonk/data_export.ex`: `account/1` adds `"tier"` = `Atom.to_string(user.tier)` after `"sign_in_provider"` per `contracts/export-account.md` and `data-model.md` `users.tier`; `@format_version` unchanged; value taken from the user struct loaded for the request
- [X] T037 [US3] Run `mix test test/fretmonk/data_export_test.exs` and `npm --prefix e2e run test:only -- data-export`; update the export spec's expected account object only if it compares the whole object

**Checkpoint**: US3 complete.

---

## Phase 7: User Story 5 — Free values recorded, applying to nobody (Priority: P2)

**Goal**: The whole Free/Pro split is readable in one place; safety limits are the same for every account and every safety site reads them; nothing applies Free.

**Independent Test**: `Fretmonk.Entitlements.tiers()` shows both tiers side by side; `safety/1` is tier-independent; no real account is Free.

### Tests for User Story 5

- [X] T038 [P] [US5] Extend `test/fretmonk/entitlements_test.exs`: Free table values and the not-included capability groups per `data-model.md` `Entitlements.exercises`, `Entitlements.plans`, `Entitlements.active_plans`, `Entitlements.clips_per_exercise`, `Entitlements.audio_links_per_exercise`, `Entitlements.tablatures_per_exercise`, `Entitlements.kept_takes_per_exercise`, `Entitlements.history_weeks`; viewing regions/CAGED/drawings stay included in both tiers; `safety/1` returns the same value for every key regardless of subject and never `:unlimited`; no function in the module writes the tier
- [X] T039 [P] [US5] Device-constants test in `test/fretmonk/entitlements_test.exs`: read `assets/js/plan/model.ts` (`MAX_BLOCKS_PER_DAY`), `assets/js/tablature/model.ts` (`MAX_MEASURES`), `assets/js/practice/recorder_model.ts` (`MAX_TAKE_MS`) and assert each equals `Entitlements.safety/1` (`Entitlements.blocks_per_day`, `Entitlements.measures_per_tablature`, `Entitlements.take_ms`) (R-08)
- [X] T040 [P] [US5] Create `test/fretmonk/entitlements_single_source_test.exs` (R-11): read `lib/**/*.ex` and `assets/js/**/*.ts`, fail if any removed identifier reappears (`@max_plans`, `@max_active_plans`, `@max_clips`, `@max_audio`, `@max_variations`, `@max_entries` in `material_input.ex`, `MAX_TABLATURES`, `validate_length(:clips, max: 2`, `validate_length(:audio_items, max: 2`, the duplicate `@max_blocks_per_day` in `gallery/plan_input.ex`, `@publish_rate_max`); the file excludes itself and `entitlements.ex`

### Implementation for User Story 5

- [X] T041 [P] [US5] `lib/fretmonk/plans.ex` and `lib/fretmonk/gallery/plan_input.ex`: remove both `@max_blocks_per_day` attributes; read `Entitlements.safety(:blocks_per_day)` (`data-model.md` `Entitlements.blocks_per_day`)
- [X] T042 [P] [US5] `lib/fretmonk/publications.ex`: remove `@publish_rate_max` and `@publish_rate_window_s`; read `Entitlements.safety(:publications_per_window)` and `Entitlements.safety(:publication_window_s)` (`data-model.md` `Entitlements.publications_per_window`, `Entitlements.publication_window_s`); keep the existing publication tests green
- [X] T043 [US5] Run `mix test test/fretmonk/entitlements_test.exs test/fretmonk/entitlements_single_source_test.exs test/fretmonk/publications_test.exs` and fix remaining hits reported by the single-source guard

**Checkpoint**: All stories complete.

---

## Phase 8: Polish & Cross-Cutting

- [X] T044 [P] Search the repo for leftover callers of removed functions (`Plans.max_plans`, `Plans.max_active_plans()`, `Tablature.max_variations`, `decode_list_at(` arity 1) in `lib/`, `test/`, `priv/repo/seeds.exs` and any `mix` task, and update them; update module docs in `lib/fretmonk/plans.ex` that interpolated the old attributes
- [X] T045 [P] Confirm `priv/gettext/` has no changed keys or texts (`git diff --stat priv/gettext`) and `e2e/groups.json` needs no change (no new spec)
- [X] T046 Run the automatable quickstart commands against the dev database: `mix ecto.migrate`, the psql tier count and `\d users` of quickstart §1, and `mix run -e 'IO.inspect(Fretmonk.Entitlements.tiers(), pretty: true)'` of §2; note the output in the PR
- [X] T047 Run `mix precommit` and fix every pending issue
- [X] T048 Run the final gate `scripts/check.sh fast`; then the targeted browser runs from quickstart (`npm --prefix e2e run test:only -- plans-limits plan-limits plans-multi-active gallery-plan clips-errors audio-errors tablature-variations data-export`). Do NOT run the full suite

---

## Dependencies & Execution Order

- Phase 1 → Phase 2 (T003 → T004 → T005; T006 needs T004) → stories.
- **US1** first (MVP): T013 needs T006; T014 → T015; T016 → T017; T014+T016 → T018 → T020; T021 → T022; T023 and T021 touch different files.
- **US2** depends on T013 (same file `plans.ex`, sequence T013 → T029).
- **US4** depends on US1 and US3's export being in place for the export tamper test (T033 export part after T036); the rest is independent.
- **US3** needs only Phase 2 (T004, T006); can run in parallel with US1/US2 by another worker (different file).
- **US5** tests need T006; T041 edits `plans.ex` (after T013 and T029) and `plan_input.ex`; T042 is independent; T040 passes only when US1 and T041/T042 are done.
- Polish last.

## Parallel opportunities

- After T006: T007–T012 (tests, different files), T016/T019/T021/T023 (different files), T036 (US3).
- US5: T038, T039, T040, T042 in parallel; T041 after the `plans.ex` edits.
- Same-file sequences to respect: `plans.ex` (T013 → T029 → T041), `exercise_editor_live.ex` (T018 once), `entitlements_test.exs` (T007 → T038 → T039; do in one worker or sequentially).

Example, US1 batch after Phase 2:

```text
T007 entitlements_test.exs     T016 tablature.ex     T021 variations.ts
T008 accounts_test.exs         T019 test_support_controller.ex   T023 locale JSON files
```

## Implementation Strategy

1. **MVP = Phase 1 + 2 + US1** (T001–T026): stored tier, the one place, every tier-dependent site moved, device cut-off delivered by the server. Stop and validate with quickstart §1–3.
2. Add US2 (message binding, T027–T031), US4 (tamper tests, T032–T034), then US3 (export) and US5 (safety sites, guard test).
3. Finish with Polish and the gates (`mix precommit`, `scripts/check.sh fast`, targeted `test:only`).
4. Zero visible change is the acceptance bar (FR-015, SC-008): any task that alters a message, wording or a refusal count is a defect.

## Spec coverage

| Requirement | Tasks |
|---|---|
| FR-001, FR-002, FR-018 | T003–T005, T008, T032 |
| FR-003, FR-008, SC-004 | T006, T013–T019, T040–T042 |
| FR-004, FR-005, FR-007, SC-007 | T006, T007, T038, T039, T041, T042 |
| FR-006, FR-013 | T006 (`capability?/2` has no caller), T038 |
| FR-009, FR-010, SC-003 | T023, T024, T028–T030 |
| FR-011, SC-005 | T035–T037 |
| FR-012, SC-006 | T006, T032–T034 |
| FR-014 | T006 (unknown → Pro; no practice path reads the tier), T007 |
| FR-015, SC-002, SC-008 | T026, T031, T048, manual verification |
| FR-016 | T020–T022, T024, T025 |
| FR-017 | T014, T017, T012 |

---

### Pre-merge manual verification

Operator steps, not tasks: they need a person in the running app, so they gate merging the pull request and are deliberately not checkboxes (constitution, Development Workflow). Do not re-add them as tasks, do not record a "pending" result, and do not raise `## NEEDS HUMAN` for them. The ExUnit and Playwright tasks already automate the same checks.

- Quickstart §1 (`specs/057-account-tiers/quickstart.md`): sign in with the local fake Google provider as a new and as a returning person, re-run the tier query; the new row is `pro`, the returning row unchanged. Record the result as a comment on the feature's pull request.
- Quickstart §3 on the dev server (`mix phx.server`): activate 3 plans and try a fourth from the plan list, plan page and a gallery plan; add 20 clips and 20 audio links and try a 21st; add 8 tablatures. Messages and refusals match today's (EN and PT). Record the result as a comment on the feature's pull request.
- Quickstart §4: export data from the account menu; the `account` object holds `"tier": "pro"` after `"sign_in_provider"` and `format_version` is `1`. Record the result as a comment on the feature's pull request.
- Visual comparison of the plan list, plan page, gallery plan and exercise editor before/after at 1440 and 320 points: no visible change (SC-008). Record browser, width and any deviation as a comment on the feature's pull request.
- Add the `e2e` label to the pull request so CI runs the full browser suite; its result is recorded in the pull request's checks.
