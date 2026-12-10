# Research: Copy Plan to My Account

**Feature**: `012-copy-plan` (backlog `002-ready-made-plans/003-copy-plan`) | **Date**: 2026-12-09

Every open technical point of the plan is resolved below. Each entry gives the decision, why, and
the alternatives rejected. The session is headless: where the spec left a technical choice open,
the most defensible option was taken and the rejected one is recorded.

Existing code this feature builds on (read in this worktree):

- `GuitarRitual.Plans` (010): `with_request/4` — one transaction that locks the user row
  (`SELECT … FOR UPDATE`), records the request id in `plan_changes` (`action`, `result`), runs the
  action and rolls back on any refusal; `replay/3` returns the first outcome for a repeated id;
  `@max_plans 100`; `Plan.create_changeset/3`; `activate_plan/3`; `default_plan/1`.
- `plans.origin` column (005) with check `origin IN ('own')`, and schema field
  `Ecto.Enum, values: [:own]`.
- `plan_blocks.position` is `0..29`, unique per `(plan_id, day)` (deferrable); `day` `1..7`;
  `tools ⊆ {metronome, tuner, fretboard_scales, recorder}`.
- `GuitarRitual.Gallery` (011): `gallery_plans` (`team_key`, `listed`, `title` = Portuguese
  display copy), `gallery_plan_blocks` (`position` `1..30`, gaps allowed, FK to template
  `exercises`), no user write function.
- Template exercises (009) are rows of `exercises` with `user_id IS NULL` and a `team_key`; their
  `name`/`instructions` columns hold the Portuguese display copy (`Templates.display_attrs/2`).
- `Exercises.NameKey.normalize/1` — trim, strip accents, downcase: exactly the spec's clash rule.
- `Exercises.FaultInjection` — test-only seam keyed by atom, armed with `fail_next!/1`.
- `GuitarRitualWeb.ExerciseComponents.confirm_dialog/1` (native `<dialog>`, `gr:open-dialog`
  / `gr:close-dialog` events from `assets/js/dialog.ts`), `origin_badge/1`.

---

## R-01 — Where the copy operation lives

**Decision**: A new public function `Plans.copy_ready_plan(scope, request_id, key, opts)` in the
existing `GuitarRitual.Plans` context, running inside the existing `with_request/4` ledger
transaction with a new action `"copy"`. The pure, side-effect-free parts (choosing exercise names,
renumbering positions, building rows) live in a new module `GuitarRitual.Plans.ReadyCopy`. The
read of the gallery source goes through a new `Gallery.fetch_for_copy/1` (read-only, locking).

**Rationale**: The copy creates a user plan, so it must share the plan limit, the active-plan
rule, the request-id ledger and the user-row lock already in `Plans`; `with_request/4` is private
there and exactly matches FR-006/FR-015. `Gallery` keeps its 011 guarantee that it has no user
write function. Splitting the pure name/position logic into `ReadyCopy` keeps `plans.ex` from
growing further and makes the clash rule unit-testable without the database.

**Alternatives rejected**: a new top-level `PlanCopies` context (would duplicate or expose the
private ledger code); putting the copy in `Gallery` (breaks 011's "no user write path in Gallery");
an Oban job (the user waits for the question anyway, and a job adds a pending state the spec does
not have — "copying is not queued for later").

## R-02 — All-or-nothing (FR-006, EC-8.4, SC-003)

**Decision**: Everything — ledger row, exercises, plan, blocks — is written inside the one
`Repo.transaction` of `with_request/4`. Any raised error (connection, constraint) aborts the
transaction; any refusal is returned through `Repo.rollback/1`. The LiveView wraps the call in the
same `guarded/1` pattern as `PlanLive` (rescue `DBConnection.ConnectionError` and
`Postgrex.Error` → `:failed`). Test seams: `FaultInjection.maybe_fail!/1` is called at three points
— after the exercises are inserted (`:plan_copy_exercises`), after the plan is inserted
(`:plan_copy_plan`) and after the blocks are inserted (`:plan_copy_blocks`) — so SC-003's "forcing a
failure at each step" is automated.

**Rationale**: A single transaction is the simplest exact implementation of "nothing remains";
rolling back also removes the ledger row, so a failed attempt does not consume the hourly allowance
(FR-014) and a retry with the same request id runs again (spec: "Retrying works at once").

**Alternatives rejected**: compensating deletes after a failure (can leave rows if the process
dies between steps); multi-step `Ecto.Multi` without the user lock (no serialisation with the rate
limit and plan limit).

## R-03 — Request id, double click and retry after a dropped connection (FR-015)

**Decision**: The request id is generated on the client by a colocated LiveView hook
`.CopyRequest` on the "Copy to my account" button: on activation it reads
`sessionStorage["gr:copy:<plan key>"]` or creates `crypto.randomUUID()` and stores it there, then
pushes `copy` with `%{"request_id" => id}`. The id is removed from storage when the server replies
with a terminal outcome (`copied`, `refused`, `cancelled`), and kept when no reply arrives (dropped
connection) so the user's retry reuses it. While a push is in flight the button is disabled
(`phx-disable-with` semantics through the hook) so a double click sends one event; if two events
still arrive with the same id, the ledger applies only the first (`replay` returns the copy with
`duplicate: true`). The "Copy again" confirmation reuses the same id (the warning outcome is a
rollback, so the id was never recorded). Server side, the LiveView falls back to a server-generated
id when the param is missing, exactly as `PlanLive` does.

**Rationale**: The spec requires a client-generated id and the edge case "connection drops after
confirm → retry with the same id returns the existing copy". A server-assigned id would be
regenerated on LiveView remount after reconnect and would create a second copy. `sessionStorage`
survives the remount but not a new tab, which matches "two separate deliberate actions are two
copies".

**Alternatives rejected**: server-only id in an assign (lost on remount); hidden form input
(form recovery replays `phx-change`, not submit, and the DOM is re-rendered with a new value);
`localStorage` (would make a copy in another tab look like a retry).

## R-04 — The ledger action and replay

**Decision**: Extend `plan_changes_action_valid` with `'copy'`. On success the row's `result` is
`%{"plan_id" => id}`. `replay(user_id, "copy", %{"plan_id" => id})` returns the user's plan with
`duplicate: true` (or `:gone` if it was deleted since, the 010 behavior for every action). The
LiveView treats a replayed success like a first success: it shows the active-plan question.

**Rationale**: reuses the 010 ledger unchanged; the 7-day prune (`PruneChanges`) is far longer than
the 60-minute rate window and longer than any client keeps an id.

## R-05 — Rate limit: 10 successful copies per 60 minutes (FR-014, NFR-3.7)

**Decision**: Inside the transaction, after the user-row lock and before any write:
`SELECT count(*), min(inserted_at) FROM plan_changes WHERE user_id = $1 AND action = 'copy' AND
inserted_at > now() - interval '60 minutes'`. If `count >= 10`, refuse with
`{:rate_limited, minutes}` where `minutes = max(1, ceil((min_inserted_at + 60 min − now) / 60 s))`.
Only committed rows exist in the ledger, and every refusal or failure rolls back, so only
successful copies count; a replayed id inserts nothing, so it counts once. The user-row lock
serialises a user's copies, so two concurrent requests cannot both see 9. A new index
`plan_changes (user_id, action, inserted_at)` serves the query. Clock reads go through
`GuitarRitual.Clock` so tests can move time. The order of checks is: replay → rate limit → plan
limit → availability → copy-again warning → copy (a refused confirmation while the warning is shown
gets the rate-limit message, per the edge case).

**Rationale**: no new table, no in-memory limiter (state would be lost on restart and is not
transactional with the copy), exact "successes only" semantics for free.

**Alternatives rejected**: a counter table (redundant with the ledger); `Hammer`/ETS limiter (new
dependency, counts attempts rather than commits, not rolled back on failure); counting `plans` with
a gallery origin created in the last hour (a deleted copy would stop counting, which lets a user
exceed the limit by deleting).

## R-06 — Availability and a stable source (FR-013, FR-016, FR-007)

**Decision**: `Gallery.fetch_for_copy(key)` validates the key format, then reads the plan row
`WHERE team_key = $1 AND listed` with `FOR SHARE`, and in a second query its blocks joined to their
template exercises `FOR SHARE OF b, e` (ordered by `day, position`). Unknown, malformed, unlisted
and non-gallery identifiers all return `{:error, :not_found}` → the LiveView shows the existing 011
`unavailable` component with the back link to the list. The share locks make a concurrent team
update (`Gallery.apply_items/2` and `Templates.apply_items/2` lock with `FOR UPDATE`) wait for the
copy to commit, so a copy is never built from half of an old version and half of a new one.

**Rationale**: "listed" is already the 011 rule for "can be shown" (no Portuguese title ⇒
unlisted). Locks are held only for the duration of one copy (milliseconds), compatible with the
team operation's 5 s budget.

**Alternatives rejected**: `REPEATABLE READ` for the whole transaction (would make the user-row
lock pattern of `with_request` raise serialization errors under contention); no locking (a team
update replacing blocks mid-copy could produce a mixed copy).

## R-07 — What gets copied, field by field (FR-002–FR-004, FR-017)

**Decision**:

- **Exercises**: one per distinct template referenced by the plan's blocks, in order of first use
  `(day, position)`. Copied fields: `name` (template `name`, the Portuguese display copy, possibly
  marked — R-08), `name_key` (recomputed from the final name), `category`,
  `default_duration_minutes`, `default_start_bpm`, `default_target_bpm`, `instructions` (Portuguese
  display copy, up to 10,000 chars, verbatim). `user_id` = scope user, `team_key` = `NULL`,
  `listed` = `false`, `lock_version` = 1, origin columns set (data-model § 2). Not copied:
  `exercise_template_texts` (English), tempo-log entries, video clips (templates have none in this
  wave; the copy function copies the template's `video_clips` rows too, so "any material it has" is
  honoured when templates gain clips — today that is zero rows).
- **Plan**: `name` = gallery `title` (Portuguese display copy, ≤ 100 chars by 011 check, so never
  trimmed; it still goes through `Plan.create_changeset/3` validation), `active` = `false`, origin
  columns set. Description not copied.
- **Blocks**: one per gallery block with `day`, `duration_minutes`, `start_bpm`, `target_bpm`,
  `tools` (gallery tools ⊆ metronome ⊆ user tools), `notes` = `""`, `exercise_id` = the user's copy.
  `position` is renumbered densely per day `0..n−1` in gallery order (R-09).
- Nothing is read from or written to sessions, day states, tempo entries or other plans.

**Rationale**: the template row's `name`/`instructions` already hold exactly the text users saw in
the gallery (011 `get_plan_exercise` reads them), including the "last Portuguese copy" kept when a
template lost its `pt` text, so the copy matches what was shown.

**Alternatives rejected**: reading `exercise_template_texts` where `language = 'pt'` (missing for a
template that lost `pt`, which would make an otherwise-shown plan uncopyable).

## R-08 — Name clash rule (FR-009)

**Decision**: Pure function `ReadyCopy.assign_names(templates, taken_keys, mark)`:

1. `taken_keys` = `NameKey.normalize/1` keys of every exercise the user owns (one query:
   `SELECT name_key FROM exercises WHERE user_id = $1`), as a `MapSet`. Templates are not included.
2. For each template in first-use order: if `normalize(name)` ∉ taken → keep `name`. Otherwise try
   `fit(name, mark)`, then `fit(name, mark <> " 2")`, `" 3"`, … until the key is free.
3. Add the chosen key to `taken` (so two templates whose names match ignoring case/accents in the
   same plan get distinct names, and a second copy of a plan marks every exercise).
4. `fit(original, suffix)`: drop whole graphemes from the end of `original` (and trailing
   whitespace) until `codepoints(original') + codepoints(suffix) ≤ 100`; the suffix is never cut.
   Exercise names are limited in code points (`validate_length … count: :codepoints`, DB
   `char_length`), so code points are counted.
5. `mark` = `gettext("plan.copy.team_mark")` resolved in the interface locale at copy time
   (`" (da equipe)"` in pt_BR, `" (from the team)"` in en), stored as part of the name.

**Rationale**: matches every clarified rule; reuses the existing normalisation; grapheme-safe
shortening mirrors `Plans.copy_name/1` (010).

**Known limit**: the exercise table has no unique constraint on `(user_id, name_key)` (003 allows
duplicate names with a warning). An exercise the user creates in another tab during the copy's few
milliseconds could share a name with a copied one; this is the 003 behavior for any duplicate and
is accepted.

## R-09 — Block positions (FR-004)

**Decision**: Gallery positions are `1..30` with gaps allowed (011 R-08); user plan positions are
`0..29` and the 005/010 editor assumes them contiguous (`renumber_day/2`, move up/down). The copy
keeps the order within each day and renumbers to `0..n−1`.

**Rationale**: "position within the day" is the block's order; dense numbering keeps the user's
editor operations correct. Alternative `position − 1` would leave gaps the editor never produces.

## R-10 — Origin record and display (FR-008)

**Decision**: Plans: `origin` gains the value `gallery` (check and `Ecto.Enum`), plus
`source_key`, `source_title`, `source_author` (`'team'`). Exercises: new nullable
`source_key`, `source_title`, `source_author`. Values are written once at copy time and never cast
by user changesets, so rename/edit keeps them; delete removes the row and therefore the origin.
Display: the Plan screen header shows `plan.origin.copied_from` ("Copied from “%{title}” by
%{author}") as plain text with `data-user-data` on the title, only when `origin == :gallery`
(only the owner can ever load a plan). The exercise library rows and the exercise editor show a text
label `exercise.origin.from_team` ("From the team") next to the existing "your exercise" badge when
`source_author == "team"`. The author is stored as a code (`team`) and rendered through the catalog
(`gallery.author.team`), so it is shown in the interface language.

**Rationale**: stored on the copy's own row ⇒ stays when the original changes (FR-007) and needs no
join to gallery tables. Keeping `source_title` satisfies "its title at the time of copying".

**Alternatives rejected**: FK from plans to `gallery_plans` (would couple copies to gallery rows,
and a key is what the spec asks for); one shared `origins` table (two joins for one text line).

## R-11 — "Copy already exists" warning (FR-012, EC-8.5)

**Decision**: `Plans.copy_ready_plan/4` takes `again: boolean`. Without `again: true`, if the user
owns a plan with `origin = 'gallery' AND source_key = key`, the operation returns
`{:already_copied, %{title: …}}` via rollback (nothing written, ledger row removed). The LiveView
then opens the warning dialog; "Copy again" re-sends with `again: true` and the same request id;
"Cancel" (or Esc) closes it, clears the stored id, creates nothing. Because the check runs inside
the locked transaction, a copy made in another tab between the first click and the confirmation
is detected and the confirmation is needed. Renaming keeps `source_key`, so the warning still
appears; deleting the copy removes the row, so it no longer appears. A partial index
`plans (user_id, source_key) WHERE source_key IS NOT NULL` serves the check.

**Rationale**: enforcing the warning server-side covers the race and stale screens; the view never
needs a separate pre-check round trip.

## R-12 — The active-plan question (FR-010, FR-011)

**Decision**: After `{:ok, %{plan: copy}}` the `GalleryPlanLive` opens a `confirm_dialog` titled
`plan.copy.activate_title` naming the plan ("Make “%{name}” your active plan?") with "Yes"
(`gallery-copy-yes`) and "Not now" (`gallery-copy-not-now`). Yes → `Plans.activate_plan/3` with a
fresh request id, then `redirect(to: ~p"/practice")` (Practice is in the `:frame` session, so
`push_navigate` would also work; `redirect` is used uniformly because the Plan screen is in its own
`:plan` live session). Not now, Esc, or closing the dialog → the dialog's `close` event pushes
`not_now` → `redirect(to: ~p"/plan/#{copy.id}")`, which selects the copy on the Plan screen
(`select_plan/2`, 010) and leaves the active plan unchanged. If the user leaves the page without
answering, nothing else happens: the copy already exists and is inactive.

**Rationale**: the copy is committed before the question (FR-011); only "Yes" calls activate. The
rest-day / no-active-plan states of Practice (006/010) cover the other outcomes with no new state.

## R-13 — Plan limit (FR-005)

**Decision**: Same check and refusal as `create_plan`/`duplicate_plan` (`count >= 100 ⇒ {:limit,
100}`), inside the locked transaction, before any write. The LiveView shows the existing 010 limit
message (names the limit, suggests deleting a plan).

## R-14 — Messages and states (FR-006, FR-013, FR-014, FR-019)

**Decision**: All outcomes are rendered in one live region on the gallery plan view:
`#gallery-copy-status` (`role="status"` for success-adjacent info, `role="alert"` for refusals and
failure). Catalog keys (`pt_BR` and `en`): `gallery.copy.button`, `gallery.copy.in_progress`,
`plan.copy.team_mark`, `plan.copy.activate_title`, `plan.copy.activate_body`, `plan.copy.yes`,
`plan.copy.not_now`, `plan.copy.again_title`, `plan.copy.again_body`, `plan.copy.again_confirm`,
`plan.copy.again_cancel`, `plan.copy.rate_limited` (plural on minutes), `plan.copy.failed`,
`plan.origin.copied_from`, `exercise.origin.from_team`; the 010 limit message and the 011
`unavailable` texts are reused. No error codes in any message.

## R-15 — Accessibility (FR-019, Principle V)

**Decision**: The button is a real `<button>` ≥ 44 px with visible focus and an accessible name
from the catalog; while the request runs it shows `gallery.copy.in_progress` and is `aria-disabled`.
Both dialogs are native `<dialog>` via `confirm_dialog/1` (focus moves in, Esc closes, focus returns
to the opener via `dialog.ts`), labelled and described. Status messages go to the live region. The
origin line and "From the team" are text, never colour alone. Layout reuses existing
`confirm-dialog` and `gallery-plan` CSS, verified at 320 and 1920 px by Playwright + axe.

## R-16 — Privacy and logging (Principle IV, FR-018)

**Decision**: All new queries use `log: false` (names, titles and instructions are bound
parameters). LiveView events carry only `request_id` (and the plan key in the URL); no plan or
exercise text is logged or sent to telemetry. Copied names/titles/instructions are rendered as
escaped text with `data-user-data`. Notes are never created; sessions, tempo entries and recordings
are never touched.

## R-17 — Test strategy

**Decision**:

- **ExUnit / DataCase** — `ReadyCopy` pure tests (clash rule incl. accents/case/spaces, numbering,
  100-code-point names with multi-byte graphemes, two templates with equal keys, dense
  positions); `Plans.copy_ready_plan/4` (full copy fidelity SC-002, shared exercise copied once,
  origin columns, inactive copy, plan limit, rate limit 10/11 and failures-don't-count, replay,
  already-copied warning incl. rename/delete, unavailable/unlisted/malformed key, fault injection at
  each of the three seams leaves zero rows and the next attempt succeeds, independence both ways via
  `TeamContent.apply/2` and user edits, other user data untouched SC-004, two users concurrently,
  performance: 7 × 30 blocks under 3 s SC-008).
- **LiveViewTest** — `GalleryPlanLive` copy flow by DOM id (button, question, Yes → `/practice`,
  Not now → `/plan/:id`, warning Copy again / Cancel, unavailable, limit, rate-limit, failure);
  `PlanLive` origin line present only for copies; `ExercisesLive` / `ExerciseEditorLive` "From the
  team" label; catalog coverage test extended with the new keys.
- **Vitest** — none: the only client code is a colocated hook of a few lines whose behavior
  (id reuse after a dropped connection, one copy on double click) is verified end-to-end in
  Playwright.
- **Playwright** — new specs `e2e/tests/gallery-copy-*.spec.ts` (they join the chained `gallery`
  projects automatically by file name, after starter templates/plans are loaded): copy+Yes→Practice
  in ≤ 3 actions (SC-001), Not now, clash, copy again, double click and offline-retry with the same
  id (SC-006), failure seam via a test-only route, rate limit, keyboard + axe at 320/1920 px.
- **Test-only routes** (compiled with `:test_routes`): `POST /__test__/plans/fail-next-copy`
  (arms one `FaultInjection` seam by name) and `POST /__test__/plans/seed-copies` (inserts ledger
  rows to reach the rate limit quickly).

## R-18 — Dependencies

**Decision**: No new Hex or npm package, no new tool. Uses existing Phoenix 1.8, LiveView 1.1
(colocated hooks), Ecto SQL, Gettext, Playwright 1.65.2 + `@axe-core/playwright`. Oban is not used
by this feature (the copy is synchronous; R-01). PostgreSQL 18 via `compose.yaml` service `db`.
