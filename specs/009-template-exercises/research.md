# Research: Team Template Exercises

**Feature**: `009-template-exercises` | **Date**: 2026-12-08 | **Plan**: [plan.md](./plan.md)

All Technical Context items were resolvable from the spec, the constitution (v1.2.0) and the code
delivered by 001–008; no open clarification remains. Each decision below lists the rejected
alternatives. Decision ids (R-xx) are referenced from `plan.md`, `data-model.md` and `contracts/`.

---

## R-01 — Where templates are stored: the existing `exercises` table

**Decision**: A template is a row of the existing `exercises` table with `user_id IS NULL` and a
non-null `team_key`. A check constraint enforces `(user_id IS NULL) = (team_key IS NOT NULL)`.
Per-language text lives in a new child table `exercise_template_texts` (one row per `pt`/`en`). The
row's own `name`, `name_key` and `instructions` columns hold the **display copy** — the Portuguese
text — written by the team operation in the same transaction, and a new `listed` boolean is `true`
only while a `pt` text exists.

**Rationale**:
- `plan_blocks.exercise_id` and `practice_tempo_entries.exercise_id` already reference
  `exercises(id)`. Keeping templates in the same table makes "a block references the template"
  (FR-008, DR-2) and "a tempo entry is linked to the template" (FR-022) work with **no new foreign
  key, no polymorphic reference and no change** to the joins in `Plans.snapshot/1`,
  `Plans.day_blocks/2` and `Practice.tempo_entries_for/3`, which already read `e.name`,
  `e.category` and `e.instructions` at read time — so team updates reach blocks and the tempo log
  automatically, while block-owned values (`duration_minutes`, `start_bpm`, `target_bpm`, `notes`,
  `tools`) live on `plan_blocks` and are untouched.
- The 003 order, search and filter (`name_key`, `inserted_at`, `category`) run unchanged over one
  query: `user_id = $me OR (user_id IS NULL AND listed)`. One `ORDER BY`, one count — "single
  list, not grouped" (FR-004) is free.
- The display copy is derived, never typed by anyone, so there is one writer (the team operation)
  and no drift. Adding a language later (FR-003) is adding rows to `exercise_template_texts`; the
  display rule is one function in the `Templates` context.
- The existing check constraints (name length, category, duration, tempos, instructions) apply to
  templates for free, as a database-level backstop of FR-002.

**Alternatives considered**:
- *Separate `templates` table + nullable `template_id` on `plan_blocks` and tempo entries*: two
  nullable FKs with an XOR check on each table, every block/session/tempo query becomes a double
  left join with `coalesce`, and the library list becomes a `UNION ALL` with duplicated filtering
  and paging. Rejected: more code everywhere for no behavior gain (Principle VI, simplest
  solution).
- *Templates as JSON content in the repository, no table*: blocks and tempo entries could not
  reference them with integrity, and the team could not update without a deploy. Rejected.
- *Copying the template into a per-user exercise on first use*: violates "a block references the
  template, it does not copy it" (DR-2) and pollutes "your exercise". Rejected.

## R-02 — Visibility of a template (Portuguese text) and the hidden-after-update case

**Decision**: `listed = true` iff the template has a `pt` text row. Every user-facing read (list,
search, count, plan picker, read-only view, customize, add-block, tempo-log linking) requires
`listed`. When a template is loaded with only `en` text, the display columns hold the `en` name so
the `NOT NULL`/length constraints hold; the row is unreachable from any user path, so the English
text is never shown. When an update removes `pt` (full replacement, FR-016), `listed` becomes
`false` and the display columns **keep the last Portuguese values**; blocks that already reference
it keep rendering those last Portuguese values.

**Rationale**: FR-003 says a template without a Portuguese name must not appear in any list,
search, count, plan picker or address. Existing blocks are not in that list, and removing them or
breaking the session would lose user work; "If the team later removes a template, the handling is
decided with that capability" (spec Assumptions). Keeping the last `pt` values is the only choice
that never shows English and never breaks a plan.

**Alternatives considered**: nulling the display name (breaks `NOT NULL` and the session join);
deleting blocks (destroys user data); falling back to English (forbidden in this wave).

## R-03 — Form and owner of the team tool (open question Q-1)

**Decision**: An authenticated **JSON HTTP API** under `/team`, served by the same Phoenix
endpoint, with its own router pipeline (`:team_api`) that does **not** fetch the session, does not
use CSRF and authenticates only by `Authorization: Bearer <team token>`:

- `PUT /team/templates` — load/update one or more templates (all or nothing).
- `GET /team/templates/changes?key=<team key>` — read-only companion that lists change records.

A small Mix task `mix templates.push FILE --url URL` (token from the `GUITAR_RITUAL_TEAM_TOKEN`
environment variable, sent with `Req`) is the team's convenience client; `curl` works equally.
Identity management is a server-side administrator action (see R-04). The tool is owned by the
content team; the server owner grants identities.

**Rationale**:
- "An operation outside the product's screens, restricted to authorized people, with its own
  identity" (FR-012/FR-013) maps directly to a token-authenticated machine endpoint. Every refusal
  case in US4-AS3 (no credentials, user session, wrong/expired token) is a plain HTTP `401` that
  ConnCase tests can assert (SC-004).
- Running inside the endpoint reuses `Repo`, the `Exercise` constraints and the deployment (one
  node, Principle VI) — no second service.
- `PUT` with a client-chosen key is idempotent by HTTP semantics, matching FR-016.
- `Req` is the project's mandated HTTP client (AGENTS.md).

**Alternatives considered**:
- *Release `eval` / remote console command*: needs shell access to the production node (stronger
  than "authorized team member"), cannot be called with "a regular user's session", and the
  "acting identity" would be self-declared. Rejected.
- *Admin LiveView screens*: forbidden by FR-012 ("no screen in the product").
- *A separate admin application*: a second deployable for a few calls a month. Rejected
  (Principle VI).

## R-04 — Team identities: personal, hashed, expiring, revocable tokens

**Decision**: New table `team_identities` (`id`, `label`, `token_hash`, `expires_at`,
`revoked_at`, timestamps). A token is `grt_` + 32 random bytes (`:crypto.strong_rand_bytes/1`,
URL-safe Base64, no padding); only its SHA-256 is stored (unique index). Lookup is by hash, so no
plaintext comparison is needed. A token is valid iff the row exists, `revoked_at IS NULL` and
`expires_at > now()`. Default lifetime 180 days, configurable per grant (1–365).

Granting, listing and revoking happen outside the screens:
- Releases: `bin/guitar_ritual eval 'GuitarRitual.Release.grant_team_identity("Ana Souza")'`
  (prints the token **once**), `…list_team_identities()`, `…revoke_team_identity("<id>")`.
- Development: `mix team.identity.grant "Ana Souza" [--days N]`, `mix team.identity.list`,
  `mix team.identity.revoke <id>` (thin wrappers over the same `Templates` functions).

**Rationale**: one identity per person with a label (NFR-3.6, "who did it"); revoking one row
affects nothing else (FR-013); hashing at rest means a database dump does not leak working
credentials; expiry gives the "expired" refusal case in US4-AS3 a concrete meaning. Team tokens are
only read by the `:team_api` pipeline; the `:browser` pipeline never looks at `Authorization`, and
no route turns a team token into a session — so a team identity cannot sign in to screens, and a
session cookie on `/team` is ignored (`401`).

**Alternatives considered**: shared secret in an environment variable (no per-person identity,
revoking affects everyone — violates FR-013); `Phoenix.Token` signed tokens (cannot be revoked
individually without a table anyway); reusing `users` with a role flag (a team identity would then
be a user account — explicitly forbidden).

## R-05 — Change records: append-only table guarded by a trigger

**Decision**: New table `template_changes` (`id`, `team_identity_id` FK `ON DELETE RESTRICT`,
`identity_label` copied at write time, `action` ∈ {`load`,`update`}, `template_key`,
`inserted_at` UTC μs). Rows are inserted in the same transaction as the template write. A
`BEFORE UPDATE OR DELETE` trigger raises an exception, so no code path (including a future bug)
can change or remove a record. Identities are never deleted (only revoked), so the FK never blocks.
The read endpoint filters by `template_key`, newest first, capped at 500 rows.

**Rationale**: FR-015 requires permanence and survival after revocation; copying the label keeps
the record self-describing even if a label is later corrected. Records hold no user data.

**Alternatives considered**: storing records in application logs (not queryable, rotated, and logs
must not hold template text anyway); event-sourcing the templates (overkill for the scale).

## R-06 — Request semantics: full replacement, all or nothing, unchanged detection

**Decision**: `PUT /team/templates` takes `{"templates": [ … ]}` with 1–200 items. Processing:
1. Decode and validate **every** item with an embedded-schema changeset (`Templates.Input`):
   key format, duplicate keys in the request, category, duration, tempos, `texts` keys ⊆
   {`pt`,`en`} and non-empty, each name trimmed/required/≤100, each instructions ≤10,000,
   unknown top-level fields refused. Any error → `422` with every problem as
   `{key, field, code, message}`; no transaction is opened.
2. Inside one `Repo.transaction`, lock existing rows `FOR UPDATE` by key, compare the normalized
   input with stored data (category, duration, tempos, the exact set of `{language, name,
   instructions}`), and classify each as `loaded`, `updated` or `unchanged`.
3. Insert/replace rows and texts, recompute the display copy (R-01/R-02), bump `lock_version`, and
   insert one `template_changes` row per `loaded`/`updated` item.
4. Respond `200` with `{results: [{key, status}]}` in request order.

Concurrent requests on the same key serialize on the row lock; a concurrent first load of the same
key is caught by the unique index on `team_key` and retried once inside the call.

**Rationale**: FR-014/FR-016 and US4-AS7/AS8. Validating before the transaction keeps the
"nothing applied, nothing recorded" rule trivially true. Comparing after trimming means a resend of
the same file is `unchanged` and records nothing (edge case "retried after network failure").

**Alternatives considered**: `POST` per template (no atomic batch; breaks US4-AS7); partial
success (explicitly rejected by the spec); PATCH-style merge of languages (spec says languages not
sent are removed).

## R-07 — Read-only view and the editor address

**Decision**: `/exercises/:id` stays the single detail/editor address (`ExerciseEditorLive`,
`:edit`). `handle_params` resolves the id with `Exercises.get_library_item/2`:
own exercise → editor (unchanged); visible template → **template mode** (assign `template`,
`exercise: nil`, no form) rendering a read-only `<.template_view>` component; anything else → the
existing not-found handling (`Ecto.NoResultsError` → 404). In template mode every mutating event
(`save`, `validate`, `recover`, `add_clip`, `remove_clip`, `request_delete`, `confirm_delete`,
`overwrite`, `save_as_new`, `reload`) is caught by a single guard clause that changes nothing and
puts the catalog flash `exercise.template.read_only`. This guard is required because `save` with
`exercise: nil` would otherwise *create* an exercise.

**Rationale**: FR-006/FR-007 and the clarification "opening the editor address of a template shows
the read-only view". Reusing the LiveView keeps the route table and the "Back to list" query
handling (R-14 of 003) intact.

**Alternatives considered**: a separate `/templates/:id` route (then `/exercises/:id` for a
template still needs handling, so two code paths); redirecting to the list (loses the view).

## R-08 — Customize

**Decision**: "Customize" links to `/exercises/new?template=<id>` (plus the list query, and
`from=plan` is not combined). `load_new/1` fetches the visible template with
`Exercises.get_visible_template/2`; the form is built from its display values (pt name, category,
duration, tempos, instructions) and these become the editor's initial values, so the existing
leave guard (`assets/js/leave_guard.ts`) asks nothing until a change. A missing/hidden/malformed
`template` id shows the not-found handling. Save goes through the unchanged
`Exercises.create_exercise/2` (owner from `Scope`, no reference to the template, clips none), then
the 003 "patch to the stored exercise" flow makes the second save an update. The same-name warning
already compares only with `owned/1` rows.

**Rationale**: FR-009/FR-010/FR-011 with zero change to the save path. The template values are
captured at mount, so a concurrent team update does not change an open editor (edge case).

**Alternatives considered**: a server-side "copy template" call (would create the exercise before
save — violates FR-011).

## R-09 — Context boundaries

**Decision**:
- `GuitarRitual.Exercises` (user library) gains read functions scoped by `%Scope{}`:
  `list_library/2`, `library_counts/1`, `get_library_item/2`, `get_visible_template/2`,
  `usable_exercise_ids/2`, `template?/1`. `update_exercise/4` and `delete_exercise/2` return
  `{:error, :template}` when the id is a template (instead of `:not_found`) so screens can show the
  catalog message. Existing `list_exercises/2`, `count_exercises/1`, `owned_exercise_ids/2`,
  `duplicate_name?/3` stay owner-only.
- New context `GuitarRitual.Templates` (team content component of the logical architecture):
  `apply_batch/2`, `list_changes/1`, `authenticate/1`, `grant_identity/2`, `list_identities/0`,
  `revoke_identity/1`; schemas `TeamIdentity`, `TemplateText`, `TemplateChange`; embedded
  `Input`; `StarterContent` path helper.
- `GuitarRitual.Plans.fetch_exercise/2` (add block) accepts owned **or** visible templates.
- `GuitarRitual.Practice` `tempo_logged` linking uses `Exercises.usable_exercise_ids/2` instead of
  `owned_exercise_ids/2`.

**Rationale**: constitution stack row "contexts by component of the logical architecture"; the
team operation is a different actor with a different authorization model, so it does not belong
inside a `%Scope{}`-based context.

## R-10 — Library UI: labels, invitation, counts

**Decision**: Each row (Exercises list and Plan library) gets a text badge
`exercise.origin.template` ("modelo"/"template") or `exercise.origin.own`
("seu exercício"/"your exercise") next to the 003 category badge — text, not color (FR-001,
Principle V). The template row links to its read-only view; there is no Delete in rows today, so
nothing to hide there. `M = library_counts.own + library_counts.templates`. The invitation section
(`#exercises-invitation`) renders when `own == 0 and templates > 0`, with a "New exercise" link and
the Customize hint; the 003 `#exercises-empty` renders only when both are zero. The Plan screen
library uses the same counts and rules (005 FR-006). Material summary for templates is the existing
`material_text(0)` → "Instructions only".

**Rationale**: reuses 003/005 components; streams stay the list mechanism (AGENTS.md).

## R-11 — Starter content file

**Decision**: `priv/content/templates.json`, in exactly the `PUT /team/templates` body format, with
five templates (all with `pt` text and instructions on what each develops): `chromatic-1-2-3-4`
"Cromático 1-2-3-4" (warm_up), `major-scale-caged-shapes` "Escala maior em 5 formas" (theory),
`pentatonic-minor-box-1` "Pentatônica menor — posição 1" (technique),
`alternate-picking-single-string` "Palhetada alternada em uma corda" (technique),
`legato-hammer-pull` "Legato: hammer-on e pull-off" (technique). Applied only with the team
operation (`mix templates.push`), never by `seeds.exs`, migrations or per user. Tests load it with
`Templates.apply_batch/2` to prove the file is valid (FR-021).

**Rationale**: same input format means the file is tested by the same validator; the team can
edit it and re-push (unchanged items record nothing).

## R-12 — Logging and untrusted text

**Decision**: the `/team` routes are declared with `log: false`; all `Templates`/`Exercises`
queries use `log: false` (existing `@repo_opts` pattern); error responses never echo submitted text
(only key, field, code). Templates render with HEEx interpolation (escaped) and instructions in a
`white-space: pre-line` block — plain text, no links (FR-019, Principle IV). A logging test
(`test/guitar_ritual_web/templates_logging_test.exs`) captures logs around a push and asserts no
template text appears.

## R-13 — Performance (SC-007)

**Decision**: add a partial index `exercises_templates_listed_name_key_index` on
`(name_key, inserted_at) WHERE user_id IS NULL AND listed` and a unique partial index on
`team_key WHERE team_key IS NOT NULL`. Extend the existing `exercises_performance_test.exs` with
500 own + 100 templates and the same thresholds 003 used for the library list, search and count.

**Rationale**: the `OR` of two indexed predicates is served by a BitmapOr at this size; the target
is one node and 1,000 users (Principle VI).

## R-14 — Offline and resent changes

**Decision**: the only device queues are the 005 plan-change queue (plan blocks, never exercise
saves/deletes) and the 006/008 practice outbox (session facts and tempo logs). Exercise
save/delete happen only through LiveView events. Therefore: a resent tempo log for a visible
template is linked (R-09); a resent plan `add_block` for a template is accepted; a LiveView
`recover`/`save`/`confirm_delete` that targets a template hits the R-07 guard and is refused,
which drops it (the client re-renders from the server). No new client queue logic and no change to
`assets/js/practice/outbox.ts` are needed.

## R-15 — Dependencies and tooling

**Decision**: no new Hex or npm packages. `Req` (already a dependency) for the push task;
`:crypto` for tokens. No `.autonomous.toml` or `mise.toml` change. One migration created with
`mix ecto.gen.migration add_template_exercises`.
