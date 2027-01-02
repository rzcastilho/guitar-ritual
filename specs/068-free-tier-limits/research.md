# Research: Free limits that never delete anything (068)

Every decision below follows the constitution 1.9.0 stack table and builds on the delivered
`Fretmonk.Entitlements` (feature 057, `lib/fretmonk/entitlements.ex`). Every technical context item is resolved;
the items here record how each spec rule maps onto the existing code.

## R-01 Starting point: what 057 already enforces and what is missing

Decision: build on the existing call sites; add only the missing rules.

| Limit (key) | Today | This feature |
|---|---|---|
| Plans (`:plans`) | `Plans.create_plan/3`, `duplicate_plan/3`, `check_plan_limit/1` (copy) count under the ledger's user-row lock | unchanged rule; message gains "delete N" when over the limit (R-12) |
| Active plans (`:active_plans`) | `Plans.activate_plan/3` counts stored `active` | count becomes the *effective* active set (R-05) |
| Clips (`:clips_per_exercise`), tablatures (`:tablatures_per_exercise`), audio (`:audio_links_per_exercise`) | `Exercise.changeset/3` `validate_length(max: limit)` on the whole list | replaced by the growth-only rule (R-04) |
| Own exercises (`:exercises`) | not enforced | count of own exercises under the user-row lock in `create_exercise/3` (R-02, R-03) |
| Kept takes (`:kept_takes_per_exercise`) | not enforced | device check before recording, value delivered with the screen (R-08) |
| Weeks of history (`:history_weeks`) | not enforced | `Progress` floor on the requested week (R-09) |
| Read-only set | does not exist | derived per request (R-06, R-07) |

Rationale: FR-004 forbids a second copy of any number; every check reads `Entitlements.limit/2`
with the subject `Entitlements.for_user_id/1` inside writes and `for_scope/1` on screens (057 R-06).

Alternatives considered: a new "limits" service wrapping Entitlements. Rejected: it adds a layer
without a rule of its own; the contexts already own their writes.

## R-02 What is an "own exercise"

Decision: an own exercise is `exercises.user_id = $user AND exercises.source_key IS NULL`. A copied
exercise is `source_key IS NOT NULL`. No new column.

Rationale: `Plans.insert_copy/3` (`lib/fretmonk/plans.ex:767`) is the only writer that sets
`source_key`/`source_title`/`source_author` on an exercise (both gallery and community copies), and
`Exercise.changeset/3` never casts them; `create_exercise/3` (new and customize-from-template with
`template_id:`) leaves them nil. So the marker is set at arrival and never changes afterwards, which
is FR-007 ("stays outside the count afterwards, whatever the user does with it"). Team templates have
`user_id IS NULL` and are excluded by the owner filter. There is no exercise-duplicate function in
the code today; if one is added it goes through `create_exercise/3` (no `source_key`) and so counts,
as FR-008 requires. A test pins that `source_key` is not castable.

Alternatives considered: a new `exercises.origin` enum (`own | copied`) with a backfill. Rejected: it
duplicates an existing invariant and needs a backfill rule for rows written before it.

## R-03 Concurrency for the exercise count (FR-021)

Decision: `Exercises.create_exercise/3` runs in `Repo.transaction` that first takes
`SELECT 1 FROM users WHERE id = $1 FOR UPDATE` (the same lock `Plans.Ledger.run/5` uses,
`lib/fretmonk/plans/ledger.ex:33`), then counts own exercises, reads `Entitlements.for_user_id/1`, and
inserts or returns `{:limit, :exercises, max, count}`.

Rationale: two tabs creating the 30th exercise serialize on the row; the second sees 30 and is
refused. Same pattern as plans and publications, no new mechanism.

Alternatives considered: advisory lock keyed on the user (only used for email sign-in today); a
unique counter row. Rejected: both add a mechanism the user-row lock already provides.

## R-04 Clips, tablatures and audio above the limit: growth-only rule (FR-014)

Decision: the per-exercise list rule becomes "a saved list may exceed the limit only if it adds
nothing": for each list (clips, audio items, tablatures), the save is refused with the existing
`clip.error.limit` / `tablature.error.limit` / `audio.error.limit` key when
`new_count > limit and new_count > stored_count`. Implemented as one pure function in the single
source, `Entitlements.growth_allowed?(stored_count, new_count, limit)`, used by
`Exercise.changeset/3` (stored count from `changeset.data`), and by the editor's add guards
(`exercise_components.ex` add buttons, `exercise_editor_live.ex` add handlers) through the same
function. The `Enum.take(limit)` on load in `exercise_editor_live.ex` is removed: every existing item
is loaded, shown and editable on an editable exercise.

Rationale: a Free exercise holding 6 clips must still save an edit of its name (today's
`validate_length(max: 3)` would refuse every save), and removing one must work; "remove one, add one
back" in one save keeps the count equal, so the user-visible rule of the spec (no addition while at
or above the limit) is enforced at the add control, and the server rule guarantees the count never
grows past the limit. Audio is included only so that kept audio links never block a save; whether
Free may add audio at all is feature 002's rule and its value (0) already lives in Entitlements.

Alternatives considered: identity-based rule (no new clip id while above the limit). Rejected: clip
rows are replaced as a list on save, so identities are not stable across saves; the count rule is
simpler and gives the same bound.

## R-05 Effective activation on Free, read through the tier (FR-013, operator option B)

Decision: stored `plans.active` is never rewritten by a tier change. One function decides what is
active: `Plans.list_active_plans/1` returns the stored-active plans in practice order
(`plan_sort_key/2`) and then `Enum.take(limit)` when `Entitlements.limit(scope, :active_plans)` is an
integer below the stored count. `active_count/1`, `plan_ranks/1`, `effectively_active?/2` and the
practice "today" sources derive from it; every direct reader of `p.active` (`plans_live.ex`
`active_note/2`, `plan_components.ex`, `plan_live.ex`, `progress.ex:427`, practice sources and the
kept week of 065) is moved to it. Inside writes (`activate_plan/3`, `deactivate_plan/3`), the
same function runs with `Entitlements.for_user_id/1`. On Free (stored active count above the limit),
the first activation or deactivation first writes `active = false, order_position = nil` for the
stored-active plans outside the effective set, then applies the change, all in the same ledger
transaction. Data export keeps writing the stored `active` value (FR-018: export is tier-independent
and "contains everything").

Rationale: no tier-change hook exists, so 003/004/005 need not call anything; return to Pro
restores the stored set unless activation was changed on Free (spec clarification, SC-006).

Alternatives considered: options A and C of the clarification (write at the move, or write and
restore). Rejected by the operator.

## R-06 Editable set: derived, ordered by `updated_at` (FR-009, FR-012)

Decision: the editable set is computed, never stored:
`SELECT id FROM plans WHERE user_id = $1 ORDER BY updated_at DESC, inserted_at DESC, id DESC LIMIT $limit`
and the same on exercises with `source_key IS NULL`. When the limit is `:unlimited` or the count is
at or under it, everything is editable and no query beyond the count runs. Functions:
`Plans.editable_plan_ids/1`, `Plans.read_only?/2`, `Exercises.editable_exercise_ids/1`,
`Exercises.read_only?/2` (scope or user id + entitlements). Ties resolve by `inserted_at` then `id`
(UUID byte order), fixed for the same data.

Rationale: `updated_at` already means "content change" in this code: `rename_plan/4` and every
block operation (`dispatch/2`) touch the plan's `updated_at`; `activate_plan/3`, `deactivate_plan/3`
and moves use `update_all` that do not; practice facts, tempo entries and sessions write their own
tables and never touch `plans` or `exercises`; exercise content changes go through
`update_exercise/4`, which bumps `lock_version` and so always updates the row. A test pins each
non-change (activate, deactivate, move, log tempo, complete block, record, open) as not touching
`updated_at`. Tens of items per account (spec assumption) make the query immediate with the existing
`user_id` indexes.

Alternatives considered: a new `content_changed_at` column with a backfill. Rejected: duplicates
`updated_at` with the same writers; would be needed only if a non-content writer touched
`updated_at`, which the pinning test forbids. Storing a read-only flag: rejected by the spec (the set
is derived and follows deletions, FR-012).

## R-07 Where read-only is enforced

Decision: every content write checks `read_only?` inside its transaction (user-row lock) and returns
`{:read_only, kind, limit}`:
- Plans: `rename_plan/4`, every block op through `dispatch/2` (add, update, move, remove block) and
  any other content op routed through `with_request/4`. Not checked: `activate_plan/3`,
  `deactivate_plan/3`, `move_plan/4` (practice order is not content), `delete_plan/3`, publish and
  withdraw (`Publications`), duplicate (governed by the plan count).
- Exercises: `update_exercise/4` and the "update own version from team template" path
  (`templates.ex:281`). Not checked: `delete_exercise/2`, tempo log, practice facts, takes.
- Adding or removing a read-only exercise as a block in an editable plan is a plan op and follows
  the plan's status only.
The screens use the same functions to mark items and to render the editor read-only (R-11).

Rationale: FR-010, FR-022: the server decides from the stored tier, whatever the screen shows.

## R-08 Kept takes on the device (FR-002, FR-015, FR-017)

Decision: the limit is delivered with the screen as `data-max-kept-takes` on the `PracticeEngine`
hook element (omitted when `:unlimited`, same convention as `data-max-tablatures`, 057
client-entitlements contract). The kept week of 065 (`assets/js/practice/kept_week.ts`) stores the
value with the week, so offline starts use the tier the server last gave. The recorder
(`assets/js/practice/recorder.ts`) reads it once at mount; before starting a take it calls
`recorder_store.list(ownerId, exerciseId)` (`recorder_store.ts:75`, per account and exercise on this
device) and, when `length >= max`, does not start and shows the limit notice with the list of kept
takes and their delete buttons. A take already started is always kept (`keep()` unchanged). Missing
or invalid attribute → no limit (never refuse sooner than the server; Pro by default, 057).

Rationale: recordings never leave the device (Principle IV), so the server cannot count them; the
value is server-given (PR-4). Reading once at mount is what makes a mid-session tier change harmless
(FR-017): the new value arrives with the next mount.

Alternatives considered: re-reading the tier on each recording through `pushEvent`. Rejected: a
round trip per event and a change mid-session (FR-017).

## R-09 Progress history floor (FR-003)

Decision: `Progress.history_floor(scope, base)` returns `nil` for `:unlimited`, else
`Date.add(base.monday, -7 * (limit - 1))` (limit 4 → current Monday minus 21 days).
`ProgressLive.select_week/2` and `step_week/2` compare the requested Monday with the floor: below it,
the week summary is **not queried**, the screen renders the limit notice in place of the week (title
of the week kept, numbers absent), and the "previous week" control stays enabled once more so the
user can reach the message by stepping (spec US 5 independent test) but no further. `?week=` older
than the floor gives the same notice (direct address). `streak/2`, `exercise_rows/1` (all-time tempo
progress) and this week's totals are untouched. Under 4 weeks of history nothing changes because
`earliest_monday` already clamps above the floor.

Rationale: FR-003 / SC-009 ("no data of that week is shown"), constitution IX (streak and this week
free).

## R-10 Limit message (FR-005, FR-020)

Decision: one function component `<.limit_notice>` in a new module
`FretmonkWeb.LimitComponents` (`lib/fretmonk_web/components/limit_components.ex`), attrs `id`,
`kind` (`:exercises | :plans | :active_plans | :clips | :tablatures | :read_only_plan |
:read_only_exercise | :history`), `limit`, `count`. It renders the Neutral notice of
`02-components.md` §8 (weight-600 lead naming the limit, then what to do now, then "Pro raises it"),
`role="alert"`, `tabindex="-1"`, focused on render by the existing focus pattern of the in-place
notices, with an icon and text, never color alone. Texts come from `dngettext("limits", ...)` with
`count:`; a new Gettext domain `limits` (`priv/gettext/{en,pt_BR}/LC_MESSAGES/limits.po`). The device
texts (takes) are in `assets/js/i18n/locales/{en-US,pt-BR}.json` with `tn()` plurals. No price, no
link to buy; the number is always interpolated from `Entitlements.limit/2`.

Rationale: one component and one catalog domain make SC-002 checkable by one test over every kind;
the existing flash-based plan refusals (`plans_live.ex:230`) move to the component so the message
sits next to the refused action.

Alternatives considered: keep `put_flash(:error)`. Rejected: a flash cannot carry "what to do now"
next to the form and does not move focus.

## R-11 Read-only marking in lists and editors (FR-011)

Decision: My plans, Plan, Exercise list and Exercise editor get a "Read-only" Tag (`02-components.md`
§8 Tag) on each read-only item, and the opened item shows the read-only `limit_notice` at the top.
The exercise editor renders inputs `disabled` with the Save button absent and Delete present; the
Plan screen hides block editing controls and rename, keeping Practice, Activate, Publish and Delete.
LiveViews compute the editable ids once per mount/handle_params (`for_scope`), and re-derive after a
delete (FR-012).

## R-12 Form preservation and the "delete N" text (FR-006, clarification on over-limit creation)

Decision: on `{:limit, ...}` the LiveViews keep the submitted params in the form assign
(`to_form(params)`) instead of resetting; the exercise editor already keeps its in-memory state on
refused saves. The message for an account over a limit states how many to delete:
`count - limit + 1`, plural-aware.

## R-13 Test tooling to place an account on Free

Decision: add `POST /__test__/tier` (test-only scope already at `router.ex:391/428`, handled by
`TestSupportController`, compiled only when the test-support routes are enabled) that sets the
signed-in test user's tier, plus seeders for N plans/N exercises/N clips that read the limits from
Entitlements. ExUnit uses the existing `set_tier` helpers. No user-facing route can change a tier
(FR-023, PR-6).

## R-14 Browser tests and groups

Decision: new specs are named so that existing project patterns of `e2e/playwright.config.ts`
select them, with no new project and no change to `e2e/groups.json`:
`plans-free-limits.spec.ts` (plan count, active plan, gallery copy), `plans-free-read-only.spec.ts`
(move to Free, read-only plans, return to Pro) and `progress-free-history.spec.ts` go to `plans`
(pattern `plan-.*|plans-.*|progress.*`); `exercises-free-limits.spec.ts` (31st exercise, clips,
tablatures, read-only exercise, form kept) goes to `exercises`; `practice-free-takes.spec.ts`
(kept-take limit, mid-session tier change) goes to `practice`. `check:groups -- --union` verifies
each lands in exactly one group under 400 tests; a group that passes it is split by feature area.
Targeted runs only, e.g. `npm --prefix e2e run test:only -- plans-free-`.

## R-15 Pro is unchanged (FR-019, SC-011)

Decision: every new branch is guarded by an integer limit; with Pro values (`:unlimited` exercises,
takes, weeks; 100 plans, 3 active, 20 clips, 8 tablatures) the derived set is "everything", the
effective active set equals the stored set (Pro can store at most 3), and no notice renders. The
existing Pro tests stay green unchanged; one ExUnit test per rule runs the same scenario on Pro and
asserts no refusal and no marking.
