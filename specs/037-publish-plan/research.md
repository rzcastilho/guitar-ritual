# Research: Publish a Plan to the Gallery (037)

Phase 0 decisions. Every "NEEDS CLARIFICATION" of the Technical Context is resolved here. The
existing code that each decision builds on is named so that `tasks` and `implement` can find it.

## R-01 Where the write path lives

- **Decision**: A new context `Fretmonk.Publications` (`lib/fretmonk/publications.ex`) owns every
  user write of a publication (`preview/3`, `publish/4`) and the account-deletion erase.
  `Fretmonk.Gallery` stays read-only for users and gains only the reads that merge publications into
  the list and open one publication. Copying a publication lives in `Fretmonk.Plans` next to
  `copy_ready_plan/4`, because it writes the copier's plans and shares their ledger, rate limit and
  plan limit.
- **Rationale**: `Fretmonk.Gallery`'s module doc states that no function in it lets a user write a
  gallery plan (011 FR-011); keeping that invariant keeps the team write path auditable. Plans
  already owns the copy rules (rate limit, plan limit, already-copied, names, positions).
- **Alternatives considered**: putting `publish` in `Fretmonk.Gallery` (breaks the stated
  invariant); putting it in `Fretmonk.Plans` (a 1,300-line module that would also gain snapshot
  building and address re-validation).

## R-02 Snapshot storage: one JSONB document per publication

- **Decision**: The frozen content is one `jsonb` column `content` on `publications`, with a
  versioned shape (`"v": 1`): `blocks` (day, position, duration, tempos, tools, exercise `ref`) and
  `exercises` (ref, name, category, durations/tempos defaults, instructions, tuning, tablature
  signature/measures/notes, fretboard map, clips, audio items). Card fields (`title`,
  `description`, `level`, `topics`, `study_days`, `weekly_minutes`, `published_at`) are real
  columns so list, filters, search and ordering stay indexed.
- **Rationale**: the snapshot is written once and read whole; it must not reference the author's
  live exercises (DR-4: later edits or deletes change nothing). A document needs no foreign keys
  to `exercises`, so the `on_delete: :restrict` trap documented in
  `Accounts.delete_own_account/1` (team blocks point at template rows) cannot arise. Size is bounded
  by existing limits (7 days × 30 blocks, 2,000-character instructions, tablature limits).
- **Alternatives considered**: relational tables `publication_blocks`, `publication_exercises`,
  `publication_clips`, `publication_audio` (four tables and four inserts per publish for content
  that is never queried by column); pointing at the author's exercise rows (violates DR-4).

## R-03 Building and fingerprinting the snapshot

- **Decision**: `Fretmonk.Publications.Snapshot` is a pure module that turns the loaded plan
  (blocks with notes dropped at the query, not filtered afterwards) and its exercises (owned rows
  and team templates, templates localized to the author's language with `Templates.localize/2`,
  clips and audio in position order) into the document of R-02, plus `digest/1` = SHA-256 of
  `:erlang.term_to_binary(canonical, [:deterministic])`, the same technique as
  `Gallery.digest/1`. The digest covers the content *and* the form values (title, description,
  level, topics).
- **Rationale**: the preview and the confirmation compute the digest with the same function. The
  confirm event carries the preview's digest; inside the transaction the plan row is locked
  `FOR UPDATE`, its exercises `FOR SHARE`, the snapshot is rebuilt and the digests compared. A
  mismatch returns `{:changed, fresh_preview}` and nothing is written, so what is published always
  equals the last preview (spec "Preview and confirm consistency").
- **Alternatives considered**: comparing `updated_at` of plan and exercises (misses clip and audio
  rows, and team template edits); storing the preview server-side and publishing it blindly
  (publishes stale content).

## R-04 Privacy filter by construction

- **Decision**: the snapshot query selects an explicit allow-list of columns. `plan_blocks.notes`,
  tempo entries, sessions, day states, recordings (device only) and `users.email` are never
  selected. A unit test builds a plan with notes, tempo log entries and sessions and asserts the
  encoded document contains none of their values (SC-002).
- **Rationale**: Principle IV; an allow-list cannot leak a column added later.
- **Alternatives considered**: loading `Block` structs and dropping `notes` (a future field would
  leak by default).

## R-05 Address re-validation at snapshot time

- **Decision**: every clip `video_id` goes through
  `YoutubeLink.video_id(YoutubeLink.watch_url(id))`, and every audio `url` through
  `AudioLink.validate/1` (`https` only), the same functions the exercise editor uses. The first
  failure aborts with `{:invalid_media, exercise_name}`; the message names the exercise.
- **Rationale**: FR-012; reuses the entry rules so entry and publication can never disagree.
- **Alternatives considered**: trusting stored values (rows predating 032 media parity may not
  satisfy today's rules).

## R-06 Idempotency and the publication rate limit share the plan ledger

- **Decision**: the ledger transaction of `Fretmonk.Plans` (`with_request/4`, `record_request/3`)
  is extracted into `Fretmonk.Plans.Ledger` (public `run/4` taking a replay function) without
  behavior change, and `Publications.publish/4` runs under action `"publish"`. `request_id` is a
  UUID generated when the publish page mounts. A repeated or concurrent confirm with the same id
  blocks on the user-row lock, then replays the stored `%{"publication_id" => id}`. The rate limit
  counts committed `"publish"` ledger rows of the user in the last 24 hours (excluding the current
  id); refusals roll back, so they never count.
- **Rationale**: the copy flow already proves this pattern (R-05 of 012: `check_copy_rate/2`).
  The ledger retention is seven days (`PruneChanges`), longer than the 24-hour window. Counting
  ledger rows rather than `publications` rows keeps the limit correct once 006/002 lets authors
  withdraw.
- **Message**: wait time = `free_at − now` where `free_at` = oldest counted row + 24 h; shown in
  whole minutes (ceil, min 1) under 60 minutes, else whole hours (ceil), with `ngettext` plurals.
  The limit (5) and window (86,400 s) are module attributes of `Fretmonk.Publications`.
- **Alternatives considered**: a separate `publish_requests` table (duplicates the ledger); an
  Oban unique job (no synchronous answer); counting `publications` (wrong after withdrawal).

## R-07 One live publication per plan

- **Decision**: `publications.source_plan_id` references `plans` with `on_delete: :nilify_all`
  and a partial unique index `WHERE source_plan_id IS NOT NULL`. `publish/4` checks first
  (`{:already_published, publication_id}`) and maps the unique-violation to the same answer for the
  race where two different request ids confirm concurrently (both serialized by the user-row lock
  anyway).
- **Rationale**: FR-014; deleting the source plan keeps the publication (spec assumption) and
  frees nothing to republish because the plan no longer exists. 006/002 will add a state column
  for withdrawal; until then every row is live.
- **Alternatives considered**: a `state` column now (no transition exists in this feature, so it
  would be dead code).

## R-08 Gallery list: one query over two sources

- **Decision**: `Gallery.list_plans/3` and `count_plans/2` build a `UNION ALL` of two subqueries
  projected to the same card shape: team (`gallery_plans`, listed, localized text row as today)
  and community (`publications` joined to `users` for `name` only). The outer query orders by
  `published_at DESC, title_key, kind, id`, applies limit/offset, and the source filter selects
  one branch or both. Search uses `to_tsquery('simple', Gallery.search_terms(q))` against each
  branch's `search_document` (`publications.search_document` is a generated `tsvector` over
  `NameKey.normalize(title <> " " <> description)`, GIN-indexed, identical to `gallery_plans`).
  Level and topic filters apply to both branches.
- **Rationale**: FR-007/FR-008 ask for one list, newest first, with the existing filters and
  search semantics (case/accent-insensitive via `NameKey.normalize/1`, prefix `:*`). At the
  target scale (≤ 1,000 users × ≤ 5/day) a union with both branches indexed on
  `published_at DESC` stays well under the gallery performance budget already measured by
  `e2e/tests/gallery-performance.spec.ts`.
- **Alternatives considered**: a database view (harder to localize the team branch per request);
  copying publications into `gallery_plans` (mixes team-owned rows with user writes, breaks R-01).

## R-09 Source filter in the address

- **Decision**: `parse_filters/1` gains `source` with values `"team"`, `"community"`, anything
  else → `nil` ("All", default and omitted from the address by `filters_to_params/1`). The control
  is the rectangular segmented control (02 §2.3) with three items, above the search field, as
  03 §20 places it.
- **Rationale**: spec clarification "source filter … kept in the page address like the other
  filters"; unknown values fall back to the default like `level` and `topic` do.

## R-10 Publication detail and exercise addresses

- **Decision**: new routes `/gallery/publications/:id` and
  `/gallery/publications/:id/exercises/:ref` served by `GalleryPlanLive` with new live actions
  `:publication` and `:publication_exercise`. They render the existing `week/1` and
  `exercise_view/1` components from `GalleryComponents`, fed by a map of the same shape that
  `Gallery.get_plan/2` returns, plus `author_name` and `own?`. `ref` is the exercise's position in
  first-use order inside the snapshot ("1", "2", …). A malformed UUID, a missing row or a deleted
  account all render the existing `unavailable/1` state.
- **Rationale**: FR-015 ("existing read-only detail view"). A separate path keeps the team key
  namespace (`[a-z0-9][a-z0-9-]{0,63}`, which a UUID also matches) unambiguous.
- **Alternatives considered**: prefixing publication ids into `/gallery/plans/:key` (`pub-…`);
  rejected because a team key could legally take the same form.

## R-11 Copying a publication

- **Decision**: `Plans.copy_publication(scope, request_id, publication_id, opts)` reuses the ledger
  action `"copy"` (so the existing copy rate limit of 10/hour counts both kinds), the plan limit,
  `ReadyCopy.assign_names/3` with a new mark `plan.copy.community_mark` (" (from the gallery)"),
  `ReadyCopy.positions/1`, and the all-or-nothing transaction. Exercises are inserted from the
  snapshot (tablature notes loaded back with `Ecto.embedded_load/3`, clips and audio from the
  document) with `template_id = nil`. The new plan has `origin: :community`,
  `source_key = publication id`, `source_title = publication title`,
  `source_author = author's current display name` (recorded at copy time, EC-8.7). "Already
  copied" checks `origin = 'community' AND source_key = id`. `GalleryPlanLive` dispatches to the
  right copy function by live action; the dialog, warning and activate offer are unchanged.
- **Schema change**: `plans_origin_valid` and `plans_source_consistent` accept
  `origin = 'community'` with a non-empty `source_author` (≤ 200, the `users.name` limit);
  `exercises_source_consistent` accepts a non-`'team'` author for community copies.
  `plan_header/1` shows `source_author` for community copies instead of the team label
  (`PlansLive.author/1` and `DataExport` already pass non-`"team"` values through).
- **Alternatives considered**: a separate ledger action `"copy_publication"` (would split the
  copy rate limit that the spec says is shared).

## R-12 Account deletion

- **Decision**: `Accounts.delete_own_account/1` calls `Publications.erase_for_user!(user_id)` inside
  its transaction, before the `users` delete (the place its comment reserves for wave 006). The
  `publications.user_id` FK is `on_delete: :delete_all` as a backstop. Copies are separate rows
  owned by other users with their own exercises and the recorded author name, so they are
  untouched (FR-016, SC-005).
- **Rationale**: one all-or-nothing transaction; the fault seam `:account_delete` already runs
  after the delete and proves rollback restores publications too.

## R-13 Author name and "Yours"

- **Decision**: the author shown is `Accounts.display_name/1` of the joined `users` row at read
  time (refreshed at each sign-in by `sign_in_with_identity/2`); `users.email` is never selected
  by any gallery query. `own?` = `publication.user_id == scope.user.id`, rendered as an outline tag
  "Yours" (new key `gallery.tag.yours`, text, not color) on the card and in the detail header.
- **Rationale**: spec clarification on the current name; FR-009/FR-010; Principle IV.

## R-14 Plain-text rendering

- **Decision**: all publication text goes through HEEx `{…}` interpolation (HTML-escaped); no
  `raw/1`, no markdown. Video links are built from the validated `video_id` with
  `YoutubeLink.watch_url/1`; audio links use the validated `https` URL as `href` with
  `rel="noopener noreferrer nofollow"` and `target="_blank"`, text shown with `AudioLink.domain/1`
  as today. Elements carrying user text keep `data-user-data` (existing convention).
- **Test**: an ExUnit LiveView test and a Playwright spec publish a description and an exercise
  instruction containing `<script>window.__pwned=1</script><img src=x onerror=…>` and assert the
  literal text is visible and `window.__pwned` is undefined (SC-004).

## R-15 Plan screen entry point

- **Decision**: `plan_header/1` gains, in its aside, a secondary button "Publish to gallery"
  linking to `/plan/:id/publish` (full page load, so the leave guard of the `:plan` live session
  still intercepts unsaved edits). The LiveView tracks `block_count` from `Plans.snapshot/2` and
  refreshes it after each acknowledged `change` event. With zero blocks the button is rendered
  `disabled` with `aria-describedby` pointing at a visible sentence "Add at least one block to
  publish this plan." With a live publication the button is replaced by an outline tag
  "Published in the gallery" and a text link "View in the gallery" to
  `/gallery/publications/:id`.
- **Rationale**: FR-001, FR-002, FR-014. The accent fill stays reserved for "Practice today", the
  page's primary action (Principle VIII).

## R-16 Publish page: form, then preview, then confirm

- **Decision**: one LiveView `FretmonkWeb.PublishPlanLive` at `/plan/:id/publish` in the `:plan`
  live session, with steps `:form` → `:preview` → (redirect). The form uses
  `Fretmonk.Publications.PublishForm` (embedded schema; `to_form/2`; `<.input>`): title, description
  (textarea with hint), level (single-choice chips, radio inputs), topics (multi-choice chips,
  checkboxes in `Topic.values/0` order). Validation: trimmed, required, lengths 1–100 / 1–2,000
  (code points, as `Block.values_changeset/2` counts notes), level and topics cast through
  `Level.cast/1` and `Topic.cast/1`, topics deduplicated and stored in display order, 1–8.
  Field-level messages; the form does not advance while invalid. The form shows the two consent
  wells "Becomes public" / "Stays private" (03 §24) and the terms line with a link to `/terms`.
  "Continue to preview" renders the snapshot with the same `week/1` and exercise components used by
  the detail view, the author's display name, and the "not published" statement. "Publish to the
  gallery" (accent, the page's only accent fill) sends the digest; "Back to edit" returns to the
  form with values kept. Success redirects to `/plan/:id` with a status "Your plan is live in the
  gallery." and the link.
- **Rationale**: FR-003–FR-006. A dedicated page (not a panel below the list as in 03 §24) because
  the spec places the entry on the Plan screen and asks for a full preview, which does not fit a
  panel; the deviation is recorded in `06-screens.md`.
- **Alternatives considered**: a modal dialog (the full week and exercises do not fit 320 points
  wide); a panel on `/plans` (spec puts the entry on the Plan screen).

## R-17 Interface text

- **Decision**: every new string is a gettext key in `priv/gettext/default.pot` with `en` and
  `pt_BR` translations (keys under `publish.*`, `gallery.source.*`, `gallery.tag.yours`,
  `gallery.author.by`, `plan.publish.*`, `plan.copy.community_mark`). Plurals (`ngettext`) for the
  rate-limit wait (minutes/hours). Publication text itself is never passed through gettext
  (FR-019). No new client-side strings: no new hook is needed.
- **Rationale**: Principle V; FR-018.

## R-18 Tests and tooling

- **Decision**: ExUnit (`Fretmonk.DataCase`, `FretmonkWeb.ConnCase`, `Phoenix.LiveViewTest`,
  `LazyHTML`) for context and LiveView behavior; Playwright 1.65.2 (`e2e/`, pinned
  `@playwright/test`) for the end-to-end journeys, the XSS check, the 320/1440 layout checks, and
  the new routes in the screen registry and runtime conformance audit
  (`e2e/support/screens.ts`, `e2e/support/conformance.ts`). PostgreSQL 18 from `compose.yaml`
  (`docker compose up --wait db`). No new dependency; Oban is not needed (publishing is
  synchronous, SC-003).
- **Alternatives considered**: an Oban job to build the snapshot (adds latency and a pending
  state the spec does not have).

## R-19 Data export (035) and metrics (029)

- **Decision**: unchanged in this feature. Publications are public content derived from plans
  that the export already contains; adding them to the export file is left to a follow-up. No
  usage event is added (Principle IV forbids content in metrics, and no metric is specified).
- **Alternatives considered**: exporting publications now (changes the 035 file contract without a
  spec requirement).
