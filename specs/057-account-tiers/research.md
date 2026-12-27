# Research: Account tiers and one source for limits (057-account-tiers)

Phase 0 of the plan. Every item that the Technical Context could have marked NEEDS CLARIFICATION is
resolved here. The inventory in R-01 was taken from the code on this branch (2026-12-27).

## R-01 Inventory of today's limit sites

Decision: the following sites hold a limit value today and are the complete list the feature moves.

| Limit | Kind | Where it lives today |
|---|---|---|
| Plans (100) | tier | `lib/fretmonk/plans.ex` `@max_plans`, `max_plans/0`, `check_plan_limit/1`, create and duplicate (`{:limit, @max_plans}`) |
| Active plans (3) | tier | `lib/fretmonk/plans.ex` `@max_active_plans`, `max_active_plans/0`, `activate_plan/3`; messages in `plans_live.ex`, `plan_live.ex`, `gallery_plan_live.ex` (`plans.error.active_limit`, `count:`); seeding in `test_support_controller.ex` `seed_active_limit/2`; docstrings that interpolate the attribute |
| Video clips per exercise (20) | tier | `lib/fretmonk/exercises/exercise.ex` `validate_length(:clips, max: 20)`; `lib/fretmonk_web/live/exercise_editor_live.ex` `@max_clips` (add guard and `Enum.take` on load); `lib/fretmonk/templates/material_input.ex` `@max_entries` and its fixed "at most 20 clips" text |
| Audio links per exercise (20) | tier | `exercise.ex` `validate_length(:audio_items, max: 20)`; `exercise_editor_live.ex` `@max_audio` (add guard, alert `audio.error.limit` `count:`, `Enum.take`); `material_input.ex` |
| Tablature variations per exercise (8) | tier | `lib/fretmonk/exercises/tablature.ex` `@max_variations`, `max_variations/0`, `check_count/1` (used by own exercises and, through `decode_list_at/1`, by team templates); device: `assets/js/tablature/variations.ts` `MAX_TABLATURES`, `canAdd/1`; client catalog `tablature.variations.limit` states "8" literally in both locales |
| Own exercises, kept takes, weeks of history | tier | not enforced anywhere today (Pro = unlimited) |
| Blocks a day (30) | safety | `plans.ex` `@max_blocks_per_day`, `gallery/plan_input.ex` `@max_blocks_per_day` (a duplicate), device `assets/js/plan/model.ts` `MAX_BLOCKS_PER_DAY` |
| Measures per tablature (16) | safety | `tablature.ex` `@max_measures`; device `assets/js/tablature/model.ts` `MAX_MEASURES` |
| Take length (2 min) | safety | device only: `assets/js/practice/recorder_model.ts` `MAX_TAKE_MS = 120_000` |
| Publications (5 in 24 h) | safety | `lib/fretmonk/publications.ex` `@publish_rate_max`, `@publish_rate_window_s` |

Rationale: FR-003 / SC-004 require that no tier-dependent number remains outside the one place; the
list makes the "every check reads it" requirement checkable task by task.

Alternatives considered: deriving the list by search during implementation only. Rejected: the
`tasks` step needs a fixed list to give each site its own task.

## R-02 Where the "one place" lives

Decision: a new context module `Fretmonk.Entitlements` (`lib/fretmonk/entitlements.ex`) holding,
as compile-time module data, the table of both tiers (limits and capabilities) and the safety limits,
and exposing read functions (see `contracts/entitlements-api.md`). No database table, no runtime
configuration.

Rationale: the values change only with a code release (the spec's "change in one place" is a code
edit reviewed in a PR); a plain module is the simplest thing that meets the scale (Principle VI) and
keeps the whole Free/Pro split on one screen of text (SC-007). A context of its own matches "contexts
by component" in the stack: it is read by Plans, Exercises, Templates, Publications and the web layer
without a dependency cycle (it depends only on `Accounts.User`/`Scope`).

Alternatives considered:
- A `tiers` table with limit columns: rejected, adds a migration, a seed and a cache for values no
  person edits at runtime; nothing in scope needs runtime edits.
- Application config (`config/*.exs`): rejected, splits values across environments and makes the
  one place depend on `Application.get_env` at every check; test overrides would leak between async
  tests.
- Keeping limits in each context and adding a tier argument: rejected, violates FR-003.

## R-03 Representing "unlimited"

Decision: a limit is `pos_integer() | non_neg_integer() | :unlimited`. A single predicate
`Entitlements.within?(count, limit)` (`count < limit`, always `true` for `:unlimited`) and
`Entitlements.at_limit?/2` are the only comparisons used by checks. Messages only receive integer
limits; a check whose limit is `:unlimited` never produces a refusal, so it never reaches a message.

Rationale: spec Q "no limit" → explicit unlimited value, never a big number; makes the edge case
"never appears in a message as a number" structural. Free's audio-link limit `0` is valid
(`within?(0, 0)` is false: any add is refused once Free applies).

Alternatives considered: `nil` for unlimited (ambiguous with "missing"), `:infinity` (reads as a
timeout value in Elixir code), a large integer (forbidden by the spec).

## R-04 Storing the tier

Decision: column `users.tier`, `varchar(8) NOT NULL DEFAULT 'pro'`, with a check constraint
`tier IN ('free','pro')`. Schema field `field :tier, Ecto.Enum, values: [:free, :pro], default: :pro`.
The field is not in the `cast` list of any changeset (`identity_changeset`, preference and profile
changesets), and it is not in the `on_conflict: {:replace, [...]}` list of `Accounts.upsert_user/5`,
so sign-in (new or returning) can neither set nor change it. One migration adds the column; adding a
column with a constant default fills every existing row with `pro` in the same statement (PostgreSQL
11+ stores a constant default without a table rewrite), so no data backfill step is needed.

Rationale: FR-001, FR-002, FR-018. The database guarantees "never empty" and "only two names" even
against a defect in application code; the default covers both existing and new rows.

Alternatives considered: PostgreSQL enum type (harder to extend in 013 and to drop), a separate
`account_tiers` table (one row per user forever: no history needed in scope), nullable column with
"nil means Pro" (violates FR-018 "no account may be left without a tier").

## R-05 Read-side safety net

Decision: `Entitlements.for_tier/1` maps `:pro` and `:free` to their tables and anything else
(`nil`, an unknown atom or string) to Pro, logging a warning (`Logger.warning`, no personal data:
only the user id) — a defect to report, never a lock or an unlock. The same function answers when the
tier read fails at practice time (FR-014): the practice paths do not read the tier at all (no
practice-time limit is tier-dependent), so no practice call can be delayed by it.

Rationale: spec edge cases "unknown value → Pro" and FR-014. With the NOT NULL + CHECK constraint the
branch is unreachable from stored data; it exists for in-memory structs built in tests or by future
code.

## R-06 Freshness: which tier does a check use

Decision: two read points, both from the stored account:
1. **Writes that enforce a limit** (create/duplicate/copy plan, activate plan, save exercise with
   clips/audio/tablatures) read the tier inside the transaction that counts, with
   `Entitlements.for_user_id/1` (one `SELECT tier FROM users WHERE id = $1`; the plan writes already
   run inside `with_request/4` → `Plans.Ledger.run/5`, which locks the user row with
   `SELECT 1 FROM users WHERE id = $1 FOR UPDATE` and so serializes the user's requests, so the count and the tier are
   read under the same serialization and two concurrent activations still end within the limit).
2. **Screens** (LiveView mount, the editor's add guards and `Enum.take` on load, values delivered to
   the device) use `Entitlements.for_scope(scope)`, i.e. the user row loaded for this request or
   LiveView mount by `UserAuth` — never a value from params, session cookie or the client.

Rationale: FR-012 and FR-018 ("the stored value at the time of that check"). A tier cannot change in
this feature, so the screen value equals the stored value; the write path still re-reads it so the
rule stays true when 013 makes tiers change while a LiveView is open.

Alternatives considered: tier in the session cookie or token (forbidden by FR-012, stale after a
change); re-reading the user on every LiveView event (extra query per keystroke for no gain; the write
re-read already protects every refusal).

## R-07 Passing limits into changesets and decoders

Decision: functions that validate counts take the limits explicitly instead of reading a module
attribute:
- `Exercise.changeset(exercise, attrs, entitlements)` validates `:clips` and `:audio_items` with
  `max: limit` only when the limit is an integer (`:unlimited` skips the length validation); the
  existing message keys `clip.error.limit` / `audio.error.limit` keep their `count:` binding, now the
  tier value. `Exercises.create_exercise/3`, `update_exercise/4` and `change_exercise` pass the
  account's entitlements; `Exercise.template_changeset/2` passes `Entitlements.team_content()`.
- `Tablature.decode_list_at(raw, max_variations)` replaces the arity-1 version; own exercises pass the
  account value; `Templates.MaterialInput` passes the team-content value. `Tablature.max_variations/0`
  is removed; `Tablature.max_measures/0` delegates to `Entitlements.safety(:measures_per_tablature)`.
- `Templates.MaterialInput` builds its fixed English API problem text ("send a list of at most N
  clips") from `Entitlements.team_content()`, so the number is not written twice.

Rationale: the schema module stays pure (no Repo/Scope lookups inside a changeset), the call site
decides whose tier applies (account vs. team content, FR-017), and a forgotten argument is a compile
error, not a silent default.

Alternatives considered: a default argument `entitlements \\ Entitlements.pro()` — rejected, it hides
the call sites that should pass the account's tier and would make a Free account silently get Pro.

## R-08 Values on the device

Decision: the only tier-dependent value the device enforces is the tablature editor's variation
cut-off. The server delivers it with the screen as `data-max-tablatures` on `#tablature-editor`
(`exercise_components.ex`), read once in the `TablatureEditor` hook's `mounted()` and stored in the
variations state (`VariationsState.max`); `canAdd(state)` compares against it, and `MAX_TABLATURES`
is deleted. The client message `tablature.variations.limit` becomes a plural catalog entry bound to
`{count}` (`tn("tablature.variations.limit", max)`), whose text for 8 is word for word today's in
both locales ("You've reached the limit of 8 tablatures." / "Você atingiu o limite de 8
tablaturas."), with a singular form for a future 1. Safety limits on the device (`MAX_MEASURES`,
`MAX_BLOCKS_PER_DAY`, `MAX_TAKE_MS`) stay as device constants (spec clarification allows it) and an
ExUnit test asserts they equal `Entitlements.safety/1`, so the one place stays authoritative.

Rationale: FR-016; the editor runs with `phx-update="ignore"`, so a data attribute read at mount is
the existing channel (`data-initial` already works this way) and needs no round trip (Principle II).

Alternatives considered: a push_event with entitlements on mount (extra message and race with first
render); a global JSON blob in the layout for every page (exposes values to screens that do not need
them and grows every page).

## R-09 Data export

Decision: `DataExport.account/1` adds `{"tier", Atom.to_string(user.tier)}` after
`"sign_in_provider"`; `@format_version` stays `1`. The user struct used by the export is the one
loaded for the request (`Scope`), which is the stored account.

Rationale: spec clarification (one added field is backward compatible; stable English name in both
languages, like `theme` and `sign_in_provider`).

## R-10 Capabilities

Decision: capabilities are a list of atoms per tier (`:clip_speed`, `:audio_speed`,
`:add_backing_audio`, `:speed_trainer`, `:note_reader`, `:edit_fretboard_regions`, `:edit_caged`,
`:edit_drawings`, `:view_fretboard_regions`, `:view_caged`, `:view_drawings`), answered by
`Entitlements.capability?(subject, capability)`. Nothing in the web layer or the device calls it in
this feature (FR-006, FR-013); its tests are the only callers.

Rationale: records the split in the one place without any visible effect; the names are internal
identifiers, never shown to people (no catalog text needed, Principle V unaffected).

## R-11 Guard against numbers reappearing elsewhere

Decision: an ExUnit test (`test/fretmonk/entitlements_single_source_test.exs`) reads the source files
of `lib/` and `assets/js/` and fails if any of the removed identifiers reappears (`@max_plans`,
`@max_active_plans`, `@max_clips`, `@max_audio`, `@max_variations`, `@max_entries` in
`material_input.ex`, `MAX_TABLATURES`, `validate_length(:clips, max: 2`, `validate_length(:audio_items,
max: 2`, the duplicate `@max_blocks_per_day` and `@publish_rate_max`), plus a test that changing the
values through a test-only override (`Entitlements.for_tier/2` with an explicit table, see contract)
moves both a check and its message. Existing tests that used `Plans.max_plans()` /
`Plans.max_active_plans()` switch to `Entitlements` reads.

Rationale: SC-004 must be verifiable automatically (Principle VII: rules verifiable from artifacts).

Alternatives considered: a Credo custom check (no Credo custom checks exist in the repo; heavier).

## R-12 Proving "change the value in one place" (US 2 scenario 2, US 5 independent test)

Decision: `Entitlements` exposes the tables as data (`tiers/0`) and every read function has a pure
core that takes the table (`limit(table_entry, key)`); tests build a modified table and exercise the
pure checks (`Plans` limit decision and message binding go through `Entitlements.limit/2` and
`Entitlements.within?/2`). The web-level test for the active-plan message asserts that the `count`
in the rendered message is `Entitlements.limit(scope, :active_plans)`, not the literal 3.

Rationale: module attributes cannot be changed at test time; the spec only requires a test that
proves the threshold and the number move together, which the pure core makes possible without a
process-global override (safe under `async: true`).

Alternatives considered: `Application.put_env` override (global, breaks async tests), Mox for a
behaviour with one implementation (ceremony for no runtime need).
