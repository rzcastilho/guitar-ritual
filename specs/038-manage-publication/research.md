# Research: Update and Withdraw a Publication (038)

Phase 0 of the plan. Every Technical Context item is resolved below. The feature builds on 037
(`Fretmonk.Publications`, `publications` table, `Plans.Ledger`, `PublishPlanLive`,
`Gallery.get_publication/2`, `Plans.copy_publication/4`); decisions here are the smallest change
to that code that meets the spec.

## R-01 Publication state: a column, not a second table

- **Decision**: add `status text NOT NULL DEFAULT 'published'` to `publications`, checked against
  `('published','withdrawn_by_author','withdrawn_by_team')`, mapped as `Ecto.Enum` with values
  `[:published, :withdrawn_by_author, :withdrawn_by_team]`, plus `withdrawn_at timestamptz(6)`
  (NULL while published, set on every withdrawal). A check ties them:
  `(status = 'published') = (withdrawn_at IS NULL)`.
- **Rationale**: FR-001 is three exclusive states of one row; "a plan has at most one publication
  record in any state" is already enforced by the 037 unique index on `source_plan_id`, which
  does not filter by state, so republishing must reuse the row. One column keeps every gallery
  read a single `WHERE status = 'published'`.
- **Alternatives**: deleting the row on withdrawal (rejected: the spec keeps the content for
  prefill and the "already copied" match needs the same id); a `withdrawn_publications` archive
  table (rejected: two tables for one entity and a move on every transition); a boolean
  `withdrawn` (rejected: cannot express "withdrawn by team", which 006/004 needs).

## R-02 Gallery visibility of non-published rows

- **Decision**: every read in `Fretmonk.Gallery` that touches `publications` gains
  `p.status == :published`: `community_cards/2` (list, count, search, filters), `any_plans?/1`,
  and `publication_query/1` (used by `get_publication/2`, `get_publication_exercise/3` and
  `fetch_publication_for_copy/1`). A withdrawn id therefore yields `{:error, :not_found}`, which
  the existing `unavailable/1` state renders ("plan not available") and the existing copy path
  answers with `outcome: "refused"` and the same state (FR-012, SC-002).
- **Rationale**: one predicate in the four existing entry points; no cache to invalidate, so
  the change is visible on the next request (0 s, SC-002).
- **Alternatives**: a database view `live_publications` (rejected: one more object to migrate
  for one predicate); row-level security (rejected: the app does not use it anywhere).

## R-03 Withdrawal racing a copy by another user

- **Decision**: the withdrawal takes `FOR UPDATE` on the publication row; the copy already takes
  `FOR SHARE OF p0` with `WHERE p.id = ? AND p.status = 'published'`. Under READ COMMITTED,
  a copy that waits on the withdrawal's lock re-checks the row after commit and finds no row →
  `{:error, :not_found}` → "no longer available", nothing created. A copy that took its share
  lock first completes, and the withdrawal waits for it ("a copy already completed is
  unaffected").
- **Rationale**: uses the lock the copy path already holds; no new mechanism.
- **Alternatives**: advisory locks (rejected: redundant with row locks); `SERIALIZABLE`
  (rejected: retries for no benefit at this scale).

## R-04 "Unpublished changes" detection

- **Decision**: computed on read, never stored. Build the document exactly as `publish/4` would
  now (`Snapshot.build/2` on the plan's blocks and its exercises localized to the author's
  content language), normalize it through a JSON round trip (`Jason.encode!/1 |> Jason.decode!/1`)
  and compare it with the stored `content` (JSONB, decoded by Postgrex to the same plain
  string-keyed map). Different → `changed?: true`. A build error (`:no_blocks`,
  `{:invalid_media, _}`) also means the plan no longer matches the snapshot → `changed?: true`.
  Only computed while `status == :published` (FR-003).
- **Rationale**: the comparison uses the snapshot "as publishing would build it now", which is
  what the spec requires, including team-exercise edits and content-language changes (EC). The
  snapshot already excludes notes, tempo log, sessions, recordings, plan name and active flag,
  so those edits cannot trigger the indication (SC-004), and title/description/level/topics are
  not in `content`. The JSON round trip removes the only representational differences between
  a fresh build and a stored document (atoms in embedded maps, e.g. fretboard or tab technique
  values, become strings). No backfill is needed for rows published by 037.
- **Alternatives**: a stored content-only hash compared with a hash of the fresh build
  (rejected: needs a backfill computed in Elixir for 037 rows, and the hash input must be
  normalized the same way anyway); `updated_at` comparisons on plans/blocks/exercises (rejected:
  notes edits bump the same rows, and team exercises and language changes have no timestamp on
  the plan); a dirty flag set by every writer (rejected: every block, exercise, clip, audio and
  template writer would have to know about publications).

## R-05 Cost of the indication in the list of plans

- **Decision**: `Publications.marks/1` answers the whole `/plans` list in a fixed number of
  queries: one for the user's publications joined to their plans (`status`, `content`,
  `source_plan_id`), one for all blocks of the published plans, one for the exercises they use
  (with `:clips` and `:audio_items` preloaded), one `Templates.localize/2`; documents are then
  built and compared in memory, grouped by plan. The Plan screen uses the single-plan form in
  `publish_state/2`, recomputed after each successful `change` event (already wired in 037).
- **Rationale**: up to 100 plans per user (`@max_plans`), few of them published (5 per 24 h);
  four queries per page load is well inside the existing list budget, no N+1.
- **Alternatives**: computing per row (rejected: N+1); caching (rejected: Principle VI, nothing
  to scale).

## R-06 Update transaction, idempotency and consistency

- **Decision**: `Publications.update_publication(scope, request_id, plan_id, %{form, digest})`
  runs under `Plans.Ledger.run/5` with the new action `"update_publication"`: the ledger locks
  the user row and records the request id; inside, the plan is locked `FOR UPDATE`, the
  publication `FOR UPDATE`; refuse unless `status == :published` (`{:not_published, status}`);
  validate the form with the publish rules; build the document with exercises `FOR SHARE`;
  compare `Snapshot.digest(document, form)` with the previewed digest (`{:changed, preview}` on
  mismatch); then update `title`, `description`, `level`, `topics`, derived `title_key`,
  `search_text`, `study_days`, `weekly_minutes`, `content`, `content_digest` and `updated_at`,
  leaving `published_at` untouched (gallery position kept, FR-007). A replayed request id answers
  with the stored outcome (`duplicate: true`). The result carries `unchanged?: true` when the
  normalized content and the four form values equal the stored ones, so the UI can say nothing
  had changed (EC "update when no unpublished changes").
- **Rationale**: identical to the publish path proven in 037; the user-row lock serializes
  update vs. withdraw across tabs, so "update in one tab, withdraw in another" ends with the
  update refused with `{:not_published, :withdrawn_by_author}`.
- **Rate limit**: no `check_publish_rate` call on update; the publish rate query counts only
  `action = 'publish'` rows, so `update_publication` rows never count (FR-009).
- **Alternatives**: optimistic `lock_version` on publications (rejected: the digest already
  detects a changed plan and the user lock serializes the author's own requests).

## R-07 Withdrawal

- **Decision**: `Publications.withdraw(scope, request_id, plan_id)` under the ledger with action
  `"withdraw_publication"`; locks the owned plan and its publication `FOR UPDATE`; `published` →
  `withdrawn_by_author` with `withdrawn_at = now`, content kept; already `withdrawn_by_author` →
  `{:ok, %{already_withdrawn: true}}` and nothing written (harmless repeat, EC two tabs);
  `withdrawn_by_team` → `:not_found` (the action is not offered, 006/004 owns it); no publication
  → `:not_found`. Replay of the same request id → the stored outcome.
- **Rationale**: FR-010, FR-015; the second tab of a double withdrawal gets a fresh request id,
  so it reaches the "already withdrawn" branch instead of the replay.
- **Alternatives**: withdrawing by publication id from the gallery detail (rejected: the spec
  puts management on the Plan screen only).

## R-08 Republishing reuses the row

- **Decision**: `preview/3` and `publish/4` accept a plan whose publication is
  `withdrawn_by_author` (they still refuse `published` with `{:already_published, id}` and
  refuse `withdrawn_by_team` with `{:error, :withdrawn_by_team}`). `publish_locked` runs the
  same steps including `check_publish_rate`, then, instead of inserting, updates the existing
  row (`Publication.republish_changeset/2`): status `published`, `withdrawn_at` NULL,
  `published_at = now`, all form, derived and content fields replaced. Same id → the "already
  copied" warning still matches (`plans.source_key`), FR-011, EC.
- **Prefill**: `change_form/3` prefills title, description, level and topics from the existing
  publication when there is one (any state the action is offered for), else the plan name as
  title (037 behavior).
- **Alternatives**: delete and insert a new row (rejected: changes the id, breaking the
  "already copied" match and the clarified "same publication" answer).

## R-09 Deleting a published plan

- **Decision**: `Plans.delete_plan/3`, inside its existing ledger transaction and before
  `Repo.delete!/2`, calls `Publications.withdraw_for_plan_deletion!(plan_id)`, which updates
  the plan's publication only if it is `published` to `withdrawn_by_author` (`withdrawn_at =
  now`). The FK `ON DELETE SET NULL` then detaches it. Already-withdrawn rows are untouched.
  All-or-nothing by construction (same transaction).
- **Safety net**: a new check `publications_published_has_source` —
  `status <> 'published' OR source_plan_id IS NOT NULL` — makes any future deletion path that
  forgets to withdraw fail instead of leaving a public orphan (FR-019's invariant).
- **Confirmation text**: `/plans` rows (the only place a plan is deleted) know their publication
  status from `Publications.marks/1`; a published row's two-press hint and armed label append
  "Its publication will be withdrawn from the gallery as well." (FR-014).
- **Alternatives**: a database trigger on plan delete (rejected: the app keeps domain rules in
  contexts; triggers are invisible to ExUnit fixtures); `ON DELETE CASCADE` (rejected: the
  spec keeps withdrawn content until account deletion).

## R-10 Migration and backfill of 037 orphans

- **Decision**: one migration (`mix ecto.gen.migration add_publication_status`): add `status`
  and `withdrawn_at`; `UPDATE publications SET status = 'withdrawn_by_author', withdrawn_at =
  now() WHERE source_plan_id IS NULL`; then add the three checks (status valid, status/withdrawn
  coherent, published has source) and widen `plan_changes_action_valid` with
  `'update_publication','withdraw_publication'`. Replace the list-order index with a partial
  one `WHERE status = 'published'` (same columns). `down` deletes non-published rows (they would
  otherwise reappear in the gallery), drops the checks, columns and restores the 037 index and
  action check.
- **Rationale**: FR-019; the backfill precedes the check so the migration cannot fail on
  existing data.

## R-11 Update flow screen

- **Decision**: reuse `PublishPlanLive` and `PublishComponents` with a second live action
  `:update` on `/plan/:id/publish/update` in the `:plan` live session. Mount requires
  `status == :published` (else redirect to `/plan/:id`; foreign plan → `/plan` with
  "plan not found"). Heading "Update the publication of “name”" (03 §24 already names this
  variant); the preview's "not published" line keeps its statement and adds "The gallery keeps
  showing the current version until you confirm."; the confirm button reads "Update
  publication". Same events (`validate`, `preview`, `back`, `confirm`); `confirm` calls
  `update_publication/4` and redirects to `/plan/:id` with `publish_status` flash ("Your
  publication is updated." or "Nothing had changed; the publication is up to date.").
- **Rationale**: FR-006 requires "the same preview used when publishing"; one LiveView and one
  set of components guarantee it. The empty-plan case is still reachable (plan emptied after
  publishing): mount allows it and the preview answers with the publish `no_blocks` error.
- **Alternatives**: a separate `UpdatePublicationLive` (rejected: duplicate code paths that
  could drift); reusing `/plan/:id/publish` for both (rejected: the address must say which flow
  it is, and the registry needs a row per state-bearing route).

## R-12 Withdraw confirmation UI

- **Decision**: server-driven inline confirmation on the Plan screen. "Withdraw from gallery"
  (outline button `#plan-withdraw`) sets `withdraw_confirm?: true`; a notice (02 §8,
  informational, `role="region"` labelled by its heading, focus moved to it with `JS.focus/1`)
  states "It leaves the gallery immediately. Copies other people already made are not affected."
  with "Cancel" (outline, `#plan-withdraw-cancel`) and "Withdraw from gallery" in the
  "danger on confirmation" variant (`#plan-withdraw-confirm`, 02 §1.1, the armed second step).
  A request id is generated when the notice opens; `phx-disable-with` covers double clicks; the
  ledger covers resubmits.
- **Rationale**: one explicit confirmation carrying the statement (FR-010), testable with
  `Phoenix.LiveViewTest` without JS, built only from documented components. Danger appears only
  on the armed control (constitution VIII rule 2).
- **Alternatives**: the two-press delete hook (rejected: its hint is a transient
  `aria-live` line, not a confirmation that states consequences before the action); a modal
  dialog (rejected: no documented modal for this; the copy dialog is a recorded deviation, not a
  component).

## R-13 Plan screen states

- **Decision**: `publish_state/2` returns
  `%{block_count, publication_id, status, changed?}`. The header renders:
  - no publication, or `withdrawn_by_author`: "Publish to gallery" (enabled/disabled as 037);
  - `published`: tag "Published in the gallery" (`#plan-published`), optional tag
    "Unpublished changes" (`#plan-unpublished-changes`), text link "View in the gallery",
    secondary link "Update publication" (`#plan-update-publication`), outline button
    "Withdraw from gallery" (`#plan-withdraw`);
  - `withdrawn_by_team`: none of the above (FR-005).
  Both marks are text in outline tags (02 §8 "Tag", 02 §11), not color (FR-002, FR-018).
- **Rationale**: one assign drives every state; `changed?` is recomputed after each saved
  change, so undoing the edit removes the tag (AS 1.5).

## R-14 List of plans (`/plans`)

- **Decision**: `PlansLive` merges `Publications.marks(scope)` (`%{plan_id => %{status,
  changed?}}`) into its rows; a `published` row shows the outline tags "Published in the gallery"
  (`#plans-published-<id>`) and, when changed, "Unpublished changes"
  (`#plans-unpublished-<id>`). Rows do not get publication actions (spec: actions on the Plan
  screen only); recorded in `06-screens.md` as a deviation from 03 §23, which lists them. The
  "Removed from the gallery by the team" tag stays unbuilt (006/004).
- **Rationale**: FR-002, FR-003 ("in the list of plans"), FR-014.

## R-15 Strings and plurals

- **Decision**: new gettext keys in `default.pot`, `en/default.po`, `pt_BR/default.po`
  (contracts/ui.md § 6 lists them). No new plural is introduced; the reused rate-limit message
  already uses `ngettext`. Author text (title, description) is never translated.

## R-16 Untrusted text

- **Decision**: nothing new is rendered with `raw/1`; titles and descriptions in the update
  preview, tags and messages go through HEEx interpolation (FR-017). The XSS e2e spec from 037
  gains an update step.

## R-17 Tests

- **ExUnit**: `test/fretmonk/publications_test.exs` (update: success, keeps `published_at`,
  digest refusal, no blocks, invalid media, not published, idempotent replay, concurrent
  confirmations → one update, not rate limited; withdraw: success, already withdrawn, foreign
  plan, team-withdrawn; republish: same id, counts in the limit, prefill; marks: private edits
  vs. content edits, undo, team exercise edit, language change); `test/fretmonk/gallery_test.exs`
  (withdrawn hidden from list, count, search, filters, detail, exercise, copy); `plans_test.exs`
  (delete withdraws published, leaves withdrawn untouched, copies intact; check constraint);
  LiveView tests for `plan_live`, `plans_live`, `publish_plan_live` (`:update`),
  `gallery_plan_live` (copy after withdrawal).
- **Playwright** (`e2e/tests/`): `publication-update.spec.ts`, `publication-withdraw.spec.ts`,
  `publication-delete-plan.spec.ts`, `publication-manage-a11y.spec.ts`; registry and conformance
  audit entries for `/plan/:id/publish/update`; `/plan/:id` audited in the published state.
- **Manual**: 1440/320 comparison of the Plan screen published state, `/plans` tags and the
  update page under "Pre-merge manual verification".

## R-18 Out of scope

- Team withdrawal and its notice (006/004), reporting (006/003), notifying people who copied
  (Q-7), data export listing publications (035, as decided in 037 R-19), any "updated" date on
  gallery cards. Oban is not used: every transition is synchronous.
