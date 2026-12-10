# Research: Ready-made Plans Gallery

**Feature**: `011-ready-made-plans-gallery` (backlog item `002-ready-made-plans/002-ready-made-plans-gallery`)
**Date**: 2026-12-09 | **Spec**: [spec.md](./spec.md) | **Plan**: [plan.md](./plan.md)

Every decision below is final for this feature. The session is headless, so where the spec left a
technical choice open, the most defensible option was taken and the rejected alternative is
recorded. No open clarification remains.

Code this feature builds on (read before writing these decisions): `GuitarRitual.Templates`
(`apply_batch/2`, `authenticate/1`, append-only `template_changes`), `GuitarRitual.Templates.Input`
(team input validation, error shape `%{key, index, field, code, message}`),
`GuitarRitualWeb.TeamAuth`, `TeamTemplateController`, `mix templates.push`,
`priv/content/templates.json` (5 templates), `GuitarRitual.Plans.totals/1`,
`GuitarRitual.Exercises.NameKey.normalize/1`, `GuitarRitualWeb.Navigation`,
`GuitarRitualWeb.ExerciseComponents.template_view/1`, `PlanComponents.empty_state/1`.

---

## R-01 — Storage: separate `gallery_plans` tables, not rows of `plans`

**Decision**: Ready-made plans live in three new tables owned by a new `Gallery` context:
`gallery_plans` (one row per team key, with the Portuguese display copy and derived totals),
`gallery_plan_texts` (per-language title/description) and `gallery_plan_blocks` (the week).
Blocks reference `exercises(id)` of **template** rows (`user_id IS NULL`) with
`ON DELETE RESTRICT`.

**Rationale**: User plans (`plans`) carry an owner, an `active` flag with a partial unique index,
the 005 change ledger, practice links (completed sessions, day states) and the 100-plan limit;
none of that applies to a team publication and every one of those code paths would need a
"not a gallery plan" guard (FR-011, FR-019). Separate tables make "loading a ready-made plan never
touches a user's plans, blocks or active plan" structural: the team operation does not write to
`plans`/`plan_blocks` at all. Block columns copy the `plan_blocks` shape (day, position, duration,
tempos, tools; no notes), so the next feature (copy into an account) is an `INSERT … SELECT`.

**Alternatives considered**: (a) `plans.user_id` nullable + `team_key`, as 009 did for exercises —
rejected: unlike exercises, plans have per-user invariants (active, limit, ledger, practice) that
would all need exclusions; (b) a single JSONB document per plan — rejected: blocks must join the
live template text (R-05) and be filterable/countable; JSONB blocks would need re-parsing on every
read and give no FK protection against a dangling template reference.

## R-02 — Visibility and the Portuguese display copy

**Decision**: Mirror 009 R-02. `gallery_plans.title`/`description` hold the Portuguese display
copy; `listed` is `true` only while a `pt` title exists. Every user-facing read filters
`WHERE listed`. A plan loaded with only `en` text is stored, `listed = false`, and absent from
every list, search, count and address (an address to it renders the "no longer available"
state, FR-023). If an update removes `pt`, the plan becomes unlisted at once (unlike 009 templates,
no user block depends on a gallery plan yet, so there is no reason to keep a stale copy visible).

**Rationale**: Same rule users already experience for templates (FR-013), one partial index,
no language computation at read time.

**Alternatives considered**: fall back to English — withdrawn by the clarify session for this
wave; compute the display language per request — rejected (only `pt` is shown in this wave).

## R-03 — The team operation: one combined endpoint, the old one kept

**Decision**:
- New `PUT /team/content` accepting `{"templates": [...], "plans": [...]}` (either list may be
  omitted, at least one non-empty). Templates are validated and applied first, then plans, in
  **one** database transaction: all or nothing across both lists (spec: "one request may include
  both templates and plans").
- `PUT /team/templates` keeps its 009 contract byte for byte (templates only) so existing scripts,
  tests and `mix templates.push` keep working; it now delegates to the same orchestration with no
  plans.
- New `GET /team/plans/changes?key=` returns the plan records of one plan key, same shape as
  `GET /team/templates/changes`.
- Same `:team_api` pipeline (`TeamAuth`, Bearer token only, never the session, `log: false`,
  `cache-control: no-store`), same identities (`team_identities`), same refusals (401, no change,
  no record).
- New `mix content.push [FILE] [--url URL]` (Req) sends a file in the combined format to
  `/team/content`. The starter file `priv/content/plans.json` is in that format (plans only; its
  templates already ship in `priv/content/templates.json`).

**Rationale**: FR-015 requires *the same* operation, identities and record; a combined body is the
only way to satisfy "templates applied first so plans can reference them" within one
all-or-nothing request. Keeping the old route avoids breaking 009's contract.

**Alternatives considered**: (a) add a `plans` key to `PUT /team/templates` — rejected: the path
name would lie about its content and its 009 response shape `{"results": [...]}` has no room to
tell template keys from plan keys; (b) a separate `PUT /team/plans` — rejected: cannot reference a
template loaded in the same request atomically; (c) release `eval` console — rejected in 009 R-03
(no per-person identity).

## R-04 — Orchestration and transaction boundary

**Decision**: A new module `GuitarRitual.TeamContent` owns the combined operation:

1. `Templates.Input.validate_batch/1` on `templates` (unchanged rules, batch ≤ 200).
2. `Gallery.PlanInput.validate_batch/2` on `plans` (batch ≤ 100), given the set of template keys
   that will be **visible** after step 1: keys of request templates that carry a `pt` text, plus
   keys of stored listed templates not overridden by the request (a request template without
   `pt` hides that key).
3. If any error exists in either list → `{:error, errors}`; nothing is written.
4. Otherwise one `Repo.transaction`: `Templates` applies its items (refactored to expose
   `apply_items/2`, which runs inside the caller's transaction), then `Gallery` locks and applies
   plan items, resolving template keys to ids **inside** the transaction (`SELECT … FOR SHARE` on
   the referenced template rows). A key that is not visible at that moment (a concurrent request
   hid it) rolls back the whole request with the same refusal error.
5. The existing unique-key retry (first concurrent load of the same key) is kept for both
   namespaces: one retry of the whole transaction.

**Rationale**: validation outside the transaction gives every error at once without holding locks
(009 behavior); the in-transaction re-resolution closes the race with a concurrent template
update. `TeamContent` keeps `Templates` and `Gallery` independent of each other.

**Alternatives considered**: putting the orchestration in `Templates` — rejected: makes the
templates context depend on the gallery; validating inside the transaction — rejected: longer
locks, and validation errors are the common case for authors.

## R-05 — Live template reference vs snapshot

**Decision** (from the clarify session): a block stores `exercise_id` of the template and its own
day, position, duration, tempos and tools. Name, category and instructions are joined from
`exercises` at read time, so a template update reaches every gallery plan with no plan record and
no change to block values. Templates are never deleted (009) and the FK is `RESTRICT`. A template
that later loses its Portuguese text keeps rendering its last Portuguese display copy inside
gallery plans (same as user blocks, 009 R-02); the plan stays listed.

**Alternatives considered**: copy template text into blocks (DM-12 snapshot) — rejected by the
clarify session for team content; hide plans referencing a hidden template — rejected: a template
edit must never silently withdraw a publication, and the team can update the plan itself.

## R-06 — "Identical data" detection: canonical content digest

**Decision**: Each validated plan is turned into a canonical, ordered JSON document — texts by
language, level, topics in the fixed list order, blocks sorted by `(day, position)` with
`template_key`, duration, tempos and tools sorted — and its SHA-256 is stored in
`gallery_plans.content_digest`. Equal digest → `unchanged`, no write, no record. Different → full
replacement (texts and blocks deleted and re-inserted, display columns rewritten,
`updated_at = now()`, `published_at` kept), one `update` record.

**Rationale**: comparing a 200-block week field by field against joined rows is error-prone; a
digest over a canonical encoding is exact and cheap. Topic order and tool order are not meaningful
(sets), so they are canonicalized before hashing: re-sending the same set in another order is
"identical data".

**Alternatives considered**: `:erlang.term_to_binary` of the struct — rejected: map encoding is not
guaranteed stable across OTP versions; field-by-field comparison as in 009 — rejected for size.

## R-07 — Plan change records: a new append-only table

**Decision**: `gallery_plan_changes` (`team_identity_id`, `identity_label`, `action` in
`load`/`update`, `plan_key`, `inserted_at`), append-only by a `BEFORE UPDATE OR DELETE` trigger
(own trigger function), indexed by `(plan_key, inserted_at DESC)`. Reading is limited to 500 rows,
newest first, like templates. Records contain no user data and no plan text.

**Rationale**: plan keys are a separate namespace (spec); reusing `template_changes` would need a
discriminator column and a change to its existing query and column name `template_key`.

**Alternatives considered**: a generic `team_changes` table replacing `template_changes` — rejected:
migrating an append-only table means disabling its trigger; out of proportion for this feature.

## R-08 — Plan team keys and validation rules

**Decision**: Plan keys use the template key format `^[a-z0-9][a-z0-9-]{0,63}$` in their own
unique index (the same string may name a template and a plan). Input rules (full table in
[data-model.md § 6](./data-model.md)):

- Fields: `key`, `level`, `topics`, `texts`, `blocks`; any other field → `field_unknown`.
- `level` ∈ `beginner|intermediate|advanced`; `topics` non-empty list of distinct values of the
  fixed list (`technique, scales, chords, rhythm, improvisation, music-theory, ear-training,
  repertoire`).
- `texts`: object keyed by `pt`/`en`, at least one; `title` required, trimmed, 1–100 code points;
  `description` optional (stored `""`), ≤ 10,000 code points, stored as written.
- `blocks`: non-empty list, each `{template, day, position, duration_minutes, start_bpm,
  target_bpm, tools}`; `day` 1–7 (Monday = 1, as `Plans.Day`); `position` integer 1–30, unique per
  day; duration ∈ {5, 10, …, 120}; tempos integers 40–240 each (no ordering rule between them, as
  in 005); `tools` list ⊆ `["metronome"]` (omitted = `[]`); ≤ 30 blocks per day; `template` must be
  a visible template key (R-04).
- Errors name the plan key (or index when the key itself is invalid) and the field path, e.g.
  `blocks[3].duration_minutes`, and never echo titles or descriptions.

**Rationale**: identical limits to the Plan screen (005 FR-007/009/022) so the next feature can
copy without re-validation; the same error shape as 009 so `mix content.push` prints both lists
the same way.

## R-09 — Gallery search: PostgreSQL full-text search with prefix matching

**Decision**: The constitution requires native full-text search for the gallery.
- At write time the `Gallery` context computes `search_text` = `NameKey.normalize(pt title <> " " <>
  pt description)` (accent-free, lower-case); a generated column
  `search_document tsvector GENERATED ALWAYS AS (to_tsvector('simple', search_text)) STORED` is
  indexed with GIN.
- At read time the typed text is normalized with the same `NameKey.normalize/1`, split on
  `[^\p{L}\p{N}]+`, blank words dropped, at most 10 words kept, each turned into `word:*`, joined
  with `&`, and passed as **one bound parameter** to `to_tsquery('simple', $1)`. Because every word
  is only letters/digits, no tsquery operator can be injected.
- Matching is therefore word-prefix, order-free, case- and accent-insensitive: "penta" matches
  "Pentatônica", "pentatonica escala" needs both words, "tonica" does not match "pentatônica"
  (FR-006). Whitespace-only search → no words → no search condition.

**Rationale**: `'simple'` configuration avoids language stemming (which would make "escalas" match
unrelated stems and differ between `pt` and `en`); normalizing accents in Elixir avoids the
`unaccent` extension, which needs `CREATE EXTENSION` privileges a managed PostgreSQL may not grant
to the app role, and keeps one normalization function for both sides.

**Alternatives considered**: `ILIKE '%term%'` on `name_key` as in 003 — rejected: substring, not
word-prefix ("tonica" would match), and not the constitution's full-text requirement; `unaccent`
extension + `pt` dictionary — rejected (privileges, stemming).

## R-10 — List query, ordering, filters, paging and performance (5,000 plans)

**Decision**:
- One page query: `WHERE listed [AND level = $] [AND topics @> ARRAY[$]] [AND search_document @@
  to_tsquery(...)] ORDER BY published_at DESC, title_key ASC, id ASC LIMIT 20 OFFSET $n`, plus one
  `count(*)` with the same conditions.
- `title_key` = `NameKey.normalize(pt title)` gives "ties by title ignoring case and accents".
- Card totals (`study_days`, `weekly_minutes`) are **stored** on `gallery_plans` at write time from
  the validated blocks (FR-004 "computed from the blocks"), using the same arithmetic as
  `Plans.totals/1`; the list never aggregates blocks.
- Indexes: partial btree `(published_at DESC, title_key, id) WHERE listed`, GIN on
  `search_document`, GIN on `topics`.
- "Show more" appends the next 20 to the stream (offset = items shown); the page size is not part
  of the address (spec requires only search and filters there).
- Verified by an ExUnit performance test (5,000 seeded plans; search, level, topic and combined
  queries each < 200 ms server-side) and a Playwright performance spec (< 2 s visible update,
  FR-021/SC-002) using a test-only bulk seed route.

**Rationale**: at 5,000 rows every combination stays an index or small-heap scan; stored totals
remove the only aggregate.

**Alternatives considered**: keyset pagination — unnecessary at 5,000 rows; computing totals per
request with a `GROUP BY` over blocks — rejected (5,000 × up to 210 blocks).

## R-11 — Screens: two LiveViews in the `:frame` session

**Decision**:
- `/gallery` → `GalleryLive` (`:index`). Address params `q`, `level`, `topic` drive
  `handle_params`; the filter form uses `phx-change` with `phx-debounce="300"` on the search input
  and `push_patch` to the new address (FR-006, FR-012). Unknown/invalid `level`/`topic` values in
  the address are treated as "All".
- `/gallery/plans/:key` → `GalleryPlanLive` (`:show`) and
  `/gallery/plans/:key/exercises/:template_key` → same LiveView (`:exercise`), switched with
  `<.link patch>`. The exercise view is addressed by the **template key** (stable across plan
  updates, which replace block rows) and is shown only when the plan references that template;
  otherwise the "no longer available" state.
- The gallery list query (`q`, `level`, `topic`) is carried on plan links and on the
  "Back to gallery" link, so both the browser Back button and the in-page link restore search,
  filters and results (scroll restoration not required).
- Both LiveViews sit in the existing `live_session :frame` behind `:require_authenticated`
  (signed-out → sign in, no content; FR-001). `Navigation` gains a `:gallery` destination after
  Exercises, highlighted for both LiveViews.
- No `handle_event` changes data: the only events are `filter`, `clear_filters`, `show_more`; a
  catch-all clause ignores anything else and the `Gallery` context exposes **no** user write
  function, so FR-011 holds "by any path". No HTTP route writes gallery plans except `/team`.
- No new TypeScript: the screens are server-rendered; the existing offline indicator and LiveView
  reconnect cover connection loss.

**Alternatives considered**: one LiveView for list and plan (patch between them) — rejected: the
list stream would be kept in memory while viewing a plan and returning would need to rebuild it
anyway; reusing `/exercises/:id` for the block's exercise — rejected: that view offers
"Customize" and "Back to list", which FR-010 forbids here.

## R-12 — Read-only exercise view inside a plan

**Decision**: A new `GalleryComponents.exercise_view/1` renders the template's name, category
badge, default duration, starting/target tempos, the 004 material summary text
("Instructions only" via `ExerciseComponents.material_text(0)`) and instructions as escaped plain
text (`white-space: pre-line`), plus "Back to plan". It reuses `ExerciseComponents.category_badge/1`
and the 009 catalog keys for labels; it does not reuse `template_view/1` because that component
hard-wires the Customize link. No clip list or player is rendered (templates have no material).

## R-13 — Totals and labels formatting

**Decision**: Cards always use minutes: `gallery.card.days_per_week` (plural on days) and
`gallery.card.minutes_per_week` (plural on minutes) joined by `gallery.card.totals`
("{days} · {minutes}"). The plan view uses `Plans.totals/1` on the loaded blocks and a new
server-side `GuitarRitualWeb.Duration.format_minutes/1` that mirrors `assets/js/plan/model.ts`
`formatMinutes` using Gettext keys `plan.minutes`, `plan.hours`, `plan.hours_minutes` (added to
the server catalogs if missing, same texts as the client catalog), so "Y min" below 60 and
"X h Y min" from 60 match the Plan screen. Rest days use `plan.rest_day`.

## R-14 — Empty Plan screen: two paths

**Decision**: `PlanComponents.empty_state/1` gains a primary link "Pick a ready-made plan"
(`#plan-empty-gallery`, `href="/gallery#gallery-team"`, full navigation because the Plan screen
has its own live session) before the existing "Create empty plan" button (`#create-plan`, label
and behavior unchanged; its text key may be relabeled "Criar plano vazio" via the catalog only).
Only rendered when the user has no plan, exactly as today.

## R-15 — Starter content

**Decision**: `priv/content/plans.json` (combined format, `plans` only) with 6 plans — 2 per level —
covering technique, scales, rhythm, improvisation and music-theory (≥ 4 topics), each with `pt` and
`en` title and description, blocks referencing only the five shipped template keys
(`chromatic-1-2-3-4`, `major-scale-caged-shapes`, `pentatonic-minor-box-1`,
`alternate-picking-single-string`, `legato-hammer-pull`). A test validates the file with
`Gallery.PlanInput` against `priv/content/templates.json` (FR-022, SC-009). It is applied only by
`mix content.push` or the test-only starter route; never by seeds, migrations or per user.

## R-16 — Privacy and logging

**Decision**: All gallery `Repo` calls pass `log: false` (search terms and titles are bound
parameters); `/team/*` routes stay `log: false`; `q` is already in `:filter_parameters`; plan text
is rendered with HEEx escaping only (no `raw`, no auto-linking) and marked `data-user-data` like
other untrusted text; team API errors never echo titles/descriptions. A logging test captures logs
during list/search/show/team load and asserts no plan or template text appears (FR-020).

## R-17 — Test strategy and e2e isolation

**Decision**: ExUnit for `Gallery.PlanInput`, `Gallery` reads (filters, search examples from the
spec, ordering, hiding), `TeamContent` (all-or-nothing, same-request template reference,
unchanged/updated/loaded, records, user data untouched), the controller (401 cases, response
shapes), LiveViewTest for every screen state by DOM id, catalog coverage, the starter file, and a
5,000-plan performance test. Playwright: gallery specs run in a new `gallery` project after the
`templates` project, because gallery plans are global like templates; `globalSetup` also clears
gallery plans (new test-only `DELETE /__test__/team/plans`, which must run **before** the template
reset because blocks restrict template deletion). Test-only routes: apply starter plans, bulk-seed
N plans.

## R-18 — Dependencies

**Decision**: No new Hex or npm package. PostgreSQL features used (generated columns, GIN, tsvector,
arrays, triggers) are core in PostgreSQL 18; no extension is created.
