# Data Model: Copy Plan to My Account

**Feature**: `012-copy-plan` | **Date**: 2026-12-09 | **Research**: [research.md](./research.md)

One migration, `add_plan_copy_origin` (generated with `mix ecto.gen.migration
add_plan_copy_origin`), alters three existing tables. No new table. Gallery tables
(`gallery_plans`, `gallery_plan_texts`, `gallery_plan_blocks`, `gallery_plan_changes`) and template
rows are **read only** by this feature.

## 1. `plans` (changed)

| Column | Type | Null | Notes |
|---|---|---|---|
| `origin` | `varchar(20)` | no | existing; values now `own` \| `gallery` (was `own` only) |
| `source_key` | `text` | yes | **new**: team key of the ready-made plan copied |
| `source_title` | `text` | yes | **new**: that plan's Portuguese title at copy time |
| `source_author` | `text` | yes | **new**: author code; `team` in this wave |

Constraints:

- `plans_origin_valid` replaced: `origin IN ('own','gallery')`.
- **new** `plans_source_consistent`:
  `(origin = 'own' AND source_key IS NULL AND source_title IS NULL AND source_author IS NULL)
   OR (origin = 'gallery' AND source_key IS NOT NULL AND source_title IS NOT NULL AND source_author = 'team')`.
- **new** `plans_source_title_length`: `source_title IS NULL OR char_length(source_title) BETWEEN 1 AND 100`.

Index: **new** `plans_user_id_source_key_index ON plans (user_id, source_key) WHERE source_key IS NOT NULL`
(the copy-again check, R-11).

Schema `GuitarRitual.Plans.Plan`: `origin` `Ecto.Enum, values: [:own, :gallery]`; fields
`source_key`, `source_title`, `source_author` (`:string`). They are **never cast** by
`name_changeset/2`; a new `copy_changeset(user_id, name, source)` sets them programmatically
(origin `:gallery`, `active: false`). `create_changeset/3` and `duplicate_plan/3` keep producing
`origin: :own` with no source (a duplicate of a copy is the user's own plan, not a gallery copy —
010 defines duplicates as `origin: :own`).

## 2. `exercises` (changed)

| Column | Type | Null | Notes |
|---|---|---|---|
| `source_key` | `text` | yes | **new**: team key of the ready-made plan it was copied with |
| `source_title` | `text` | yes | **new**: that plan's Portuguese title at copy time |
| `source_author` | `text` | yes | **new**: `team` in this wave |

Constraints:

- **new** `exercises_source_consistent`:
  `(source_key IS NULL AND source_title IS NULL AND source_author IS NULL)
   OR (user_id IS NOT NULL AND source_key IS NOT NULL AND source_title IS NOT NULL AND source_author = 'team')`
  — only user-owned exercises carry an origin; templates never do.

Schema `GuitarRitual.Exercises.Exercise`: three `:string` fields, never cast by `changeset/2` or
`template_changeset/2` (so editing/renaming keeps them, R-10). Helper
`Exercise.from_team?/1` → `source_author == "team"`.

All existing exercise constraints apply unchanged to copied rows (name 1–100 code points, category
enum, duration 5–120 step 5, tempos 40–240, instructions ≤ 10,000; `exercises_owner_xor_team_key`
holds because `user_id` is set and `team_key` is `NULL`).

## 3. `plan_changes` (changed — idempotency ledger, 010)

| Column | Type | Notes |
|---|---|---|
| `action` | `text` | values now include `copy` |
| `result` | `jsonb` | for `copy`: `{"plan_id": "<uuid>"}` |

- `plan_changes_action_valid` replaced:
  `action IS NULL OR action IN ('create','duplicate','rename','delete','activate','copy')`.
- **new** index `plan_changes_user_id_action_inserted_at_index ON plan_changes (user_id, action, inserted_at)`
  (rate-limit count, R-05).

Retention: the existing daily `PruneChanges` job deletes rows older than 7 days — longer than the
60-minute window.

## 4. `video_clips` (unchanged, conditionally written)

If a source template has clip rows, each is copied for the user's exercise copy (new id, same
`video_id`, `start_seconds`, `end_seconds`, `name`, `loop`, `position`). Templates have no clips in
this wave, so this writes zero rows today; it exists so "everything the exercise has" needs no
change when templates gain clips (FR-003).

## 5. Rows created by one successful copy

Given a listed gallery plan `P` with blocks `B₁…Bₙ` referencing distinct templates `T₁…Tₖ`
(k ≤ n ≤ 210):

| Table | Rows | Key values |
|---|---|---|
| `plan_changes` | 1 | `id` = request id, `user_id`, `action = 'copy'`, `result.plan_id` |
| `exercises` | k | `user_id` = requester, `team_key NULL`, `listed false`, name per § 6, copied fields per research R-07, `source_*` = (P.team_key, P.title, `team`) |
| `video_clips` | Σ clips(Tᵢ) (0 today) | copied per § 4 |
| `plans` | 1 | `user_id`, `name = P.title`, `origin = 'gallery'`, `active = false`, `source_*` = (P.team_key, P.title, `team`) |
| `plan_blocks` | n | `plan_id` = new plan, `exercise_id` = copy of `Bᵢ`'s template, `day`, dense `position` per § 7, `duration_minutes`, `start_bpm`, `target_bpm`, `tools`, `notes = ''` |

Nothing else is written. On any refusal or failure, **zero** rows of every table above remain.

## 6. Exercise name assignment (FR-009)

```
taken  := { name_key of every exercise WHERE user_id = requester }   -- templates excluded
for T in templates ordered by first use (day, position):
  if normalize(T.name) ∉ taken:  name := T.name
  else:                          name := first of fit(T.name, mark), fit(T.name, mark ++ " 2"), " 3", …
                                         whose normalize(...) ∉ taken
  taken := taken ∪ { normalize(name) }
fit(original, suffix) := shorten(original) ++ suffix, where shorten drops whole graphemes
                         (then trailing whitespace) until codepoints(result) ≤ 100
mark := gettext("plan.copy.team_mark") in the current locale  -- " (da equipe)" / " (from the team)"
normalize := Exercises.NameKey.normalize/1 (trim, strip accents, downcase)
```

## 7. Block position mapping (FR-004)

For each day `d`, the gallery blocks of `d` ordered by `position` (1–30, gaps allowed) receive user
positions `0, 1, …, m−1`. Order is preserved; `day` is unchanged.

## 8. State and lifecycle

```
           copy(again: false)                         copy(again: true)
 gallery ───────────────┬─► [already copied] ── warning ──┬─ Cancel ─► nothing
 plan view              │                                 └─ Copy again ─┐
                        ├─► [rate limited | at plan limit | unavailable | failed] ─► message, nothing
                        └───────────────────────────────────────────────────────────┴─► COPIED (inactive)
COPIED (inactive) ── question ──┬─ Yes ─► activate_plan ─► ACTIVE ─► /practice
                                └─ Not now / Esc / leave ─► stays inactive ─► /plan/:id
```

Copied plans and exercises then follow the 005/010/003 lifecycles unchanged (edit, rename,
duplicate, activate, delete); origin columns survive every edit and disappear only with the row.

## 9. Validation summary (spec → storage)

| Rule | Enforced by |
|---|---|
| Copy owned by requester only (FR-016) | `user_id` from `%Scope{}`, never from params; all reads filter by scope user |
| ≤ 100 plans (FR-005) | count under user-row lock, refusal before writes |
| ≤ 10 successful copies / 60 min (FR-014) | ledger count under user-row lock (research R-05) |
| At most once per request id (FR-015) | `plan_changes` primary key + `replay/3` |
| All or nothing (FR-006) | single transaction (research R-02) |
| Names ≤ 100 code points, mark never cut (FR-009) | `ReadyCopy.fit/2` + `exercises_name_length` check |
| Plan name = Portuguese title ≤ 100 (FR-005) | `Plan.copy_changeset/3` validation + `plans_name_length` check |
| Origin present iff copied (FR-008) | `plans_source_consistent`, `exercises_source_consistent` |
| No notes/sessions/tempo entries (FR-017) | `notes = ''`; no write to practice tables |
