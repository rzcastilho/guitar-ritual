# Research: Team Moderation of the Gallery

**Feature**: `040-team-moderation` (backlog `006-community-gallery/004-team-moderation`) |
**Date**: 2026-12-12

Every Technical Context item of [plan.md](plan.md) is resolved here. Each entry: Decision,
Rationale, Alternatives considered. The stack is fixed by the constitution (Elixir/Phoenix,
LiveView, PostgreSQL 18 in Docker Compose, Oban, Gettext, Playwright 1.65.2, mise); nothing below
adds a dependency.

## R-01 Where moderation lives

**Decision**: A new context `Fretmonk.Moderation` (`lib/fretmonk/moderation.ex`) with one schema,
`Fretmonk.Moderation.Record` (`lib/fretmonk/moderation/record.ex`). It owns withdraw, restore,
read-reports, list-records and refusal recording. It calls `Fretmonk.Reports.for_team/1` for the
reports read and owns the team transitions of `publications.status`; author transitions stay in
`Fretmonk.Publications`.

**Rationale**: the constitution asks for one context per component of the logical architecture;
moderation is its own component (INT-7) and has its own permanent table. Keeping team transitions
out of `Publications` keeps that module's "every function takes a `%Scope{}`" rule intact
(moderation has no user scope).

**Alternatives considered**: adding the functions to `Publications` (breaks its scope-first
contract and mixes two authorities); adding them to `Templates` next to `TeamIdentity` (that
context is about exercise templates; identity stays there because 009 owns it).

## R-02 The operation channel: HTTP endpoints under `/team`

**Decision**: Four JSON endpoints in the existing `/team` scope (contracts/team-moderation-api.md):

| Operation | Route | Recorded on success |
|---|---|---|
| Read reports | `GET /team/publications/:id/reports` | yes, `read_reports` |
| Withdraw | `POST /team/publications/:id/withdraw` `{"reason"?}` | yes, `withdraw` |
| Restore | `POST /team/publications/:id/restore` `{"reason"?}` | yes, `restore` |
| Read records | `GET /team/moderation/records?publication_id=&cursor=` | no (exposes no user data) |

All routes `log: false`, `cache-control: no-store`, handled by a new
`FretmonkWeb.TeamModerationController` + `FretmonkWeb.TeamModerationJSON`.

**Rationale**: spec FR-001 requires "the restricted team operation of 009": that operation is the
bearer-token JSON API under `/team` (`PUT /team/templates`, `PUT /team/content`,
`GET /team/metrics`). POST for state changes, GET for reads, matching the existing team routes.
Idempotency comes from the state machine (R-05), so no request-id ledger is needed.

**Alternatives considered**: Mix tasks / `bin/fretmonk eval` release functions (need shell access
to the node, which grants far more than moderation and cannot record a refused attempt
meaningfully); a single `POST /team/moderation` with an `action` field (less legible, and the 009
family uses resource routes); an admin LiveView (explicitly out of scope, FR-001).

## R-03 Authentication and recording refused attempts

**Decision**:

- `Fretmonk.Templates` gains `identify/1` returning `{:ok, identity}`,
  `{:error, :missing_credential}`, `{:error, :invalid_credential}` or
  `{:error, :revoked_credential}`. `authenticate/1` keeps its exact behaviour (it becomes
  `identify/1` collapsed to `:error`).
  - `missing_credential`: no `authorization` header, more than one, not `Bearer `, empty token,
    token not starting with `grt_`, or token over 200 bytes. A request carrying only a user's
    session cookie lands here because the session is never read.
  - `invalid_credential`: well-formed token whose hash is unknown, or known but `expires_at` ≤ now
    and not revoked.
  - `revoked_credential`: hash matches an identity with `revoked_at` set (takes precedence over
    expiry).
- `FretmonkWeb.TeamAuth` gains an optional `:on_refused` option (`{module, function}`); when given,
  it calls it with `(conn, kind)` before sending the same `401 {"error":"unauthorized"}`. The
  `:team_api` pipeline used by 009/011/029 passes no option, so their contract ("a 401 changes
  nothing and records nothing") is unchanged.
- Moderation routes use a new pipeline `:team_moderation` = `accepts ["json"]` +
  `FretmonkWeb.TeamAuth, on_refused: {FretmonkWeb.TeamModerationController, :record_refused}`.
  The callback reads the attempted operation from `conn.private.phoenix_action` and the target
  from `conn.path_params["id"]` (or `conn.query_params["publication_id"]` for records); both are
  available because Phoenix matches the route before running the pipeline.
- The response body never differs between kinds (FR-004); only the stored row carries the kind.

**Rationale**: one plug keeps one implementation of bearer parsing; an opt-in callback is the
smallest change that keeps the 009 contract byte-for-byte.

**Alternatives considered**: a second plug duplicating the parser (two places to keep in sync); a
global change to `TeamAuth` that records every 401 on every team route (spec clarify: "The 009
template load/update operation keeps its contract").

## R-04 Target identifier

**Decision**: The publication is targeted by its UUID (the id in `/gallery/publications/:id` and in
the report payload of 039). `Ecto.UUID.cast/1` failure, a UUID with no `publications` row
(erased, or never existed), and anything else (ready-made plans live in `gallery_plans`, keyed by
text) all yield `publication_not_found` → `404 {"error":"publication_not_found"}` and a refused
record with `refusal: "publication_not_found"`. The record stores `publication_id` only when the
given value casts to a UUID; a non-UUID target is stored as `NULL` (it cannot be a publication and
storing arbitrary caller text is avoided).

**Rationale**: matches the gallery address and the forwarded report; ready-made team plans are
naturally excluded because they are a different table (spec clarify: "refused as publication not
found").

**Alternatives considered**: storing the raw target string (arbitrary text in a permanent table,
no value for traceability since it cannot match any publication).

## R-05 State machine and idempotency

**Decision**: transitions, all under `SELECT … FOR UPDATE` of the publication row in one
transaction that also inserts the record:

| Operation | From | To | Outcome | Side data |
|---|---|---|---|---|
| withdraw | `published` | `withdrawn_by_team` | `changed` | `team_prior_status = 'published'`, `withdrawn_at = now` |
| withdraw | `withdrawn_by_author` | `withdrawn_by_team` | `changed` | `team_prior_status = 'withdrawn_by_author'`, `withdrawn_at` kept |
| withdraw | `withdrawn_by_team` | same | `no_change` | none |
| restore | `withdrawn_by_team`, prior `published`, `source_plan_id` not null | `published` | `changed` | `withdrawn_at = NULL`, `team_prior_status = NULL`; `published_at`, content and card values untouched |
| restore | `withdrawn_by_team`, prior `withdrawn_by_author` **or** `source_plan_id` null | `withdrawn_by_author` | `changed` | `team_prior_status = NULL`, `withdrawn_at` kept |
| restore | `published` / `withdrawn_by_author` | same | `no_change` | none |

Every row of the table inserts exactly one record with `prior_state` and `resulting_state`.
Restoration is not rate limited and emits no usage event (spec clarify).

**Rationale**: FR-005 – FR-007; the existing check `publications_withdrawn_at_coherent`
(`(status = 'published') = (withdrawn_at IS NULL)`) and `publications_published_has_source`
(`status <> 'published' OR source_plan_id IS NOT NULL`) still hold in every target state, so the
second restore branch is required, not optional (FR-006, 038 FR-019).

**Alternatives considered**: a separate `team_withdrawals` table (one more join on every gallery
read; the status column already exists with `withdrawn_by_team` reserved by 038); request-id
idempotency (the state check gives the same "repeat = no change + current state" answer the spec
asks for).

## R-06 Serialization with author actions (FR-018)

**Decision**: the team transaction takes exactly one row lock: the publication, `FOR UPDATE`.
Author paths already lock user → plan → publication (`Publications.publish/update/withdraw`);
`Plans.delete_plan/3` locks the plan and then updates the publication; gallery copy takes
`FOR SHARE OF p0` on the publication. Because the team path holds only the publication lock and
waits for nothing else while holding it, no lock cycle exists. Under PostgreSQL READ COMMITTED an
author `UPDATE … WHERE status = 'published'` that waited on the team lock re-evaluates its `WHERE`
after the team commit and no longer matches.

The author's publish path changes in one place: `lock_publish_target/1` accepts a
`withdrawn_by_team` row only when the lifted-block rule holds (R-07), so a team withdrawal is never
silently undone.

**Rationale**: simplest correct serialization at the target scale (one node, 100 concurrent).

**Alternatives considered**: advisory locks keyed by publication id (another mechanism to reason
about); locking the plan from the team side (needs plan → publication order; the team path does not
otherwise need the plan).

## R-07 The republish block (FR-013 – FR-015)

**Decision**: "block lifted" ⇔ the document publishing would build now
(`Snapshot.build/2` on the plan's blocks and used exercises, localized like publish) normalized
with `Snapshot.normalize/1` differs from `publication.content`, the stored snapshot the team
withdrew. This is exactly the existing `changed_document?/3` comparison used for "unpublished
changes" (038), which excludes title, description, level and topics by construction and ignores
notes, tempo log, sessions, recordings, plan name and active plan (none of them are in the
snapshot). A plan whose snapshot cannot be built (no blocks, invalid media) counts as differing,
and the normal publish rules then refuse it with their own message.

Changes:

- `Publications.publish_state/2` and `marks/1` compute `changed?` for `published` **and**
  `withdrawn_by_team` rows (the `changed_plans/2` filter widens to both). For
  `withdrawn_by_team`, `changed?` means "publish may be offered".
- `publish_target/1` (preview) and `lock_publish_target/1` (publish) return the row for
  `withdrawn_by_team` when changed, else `{:error, :withdrawn_by_team}` (existing error, existing
  message). Inside `publish_locked/5` the comparison runs on the document built under lock, so a
  revert between preview and confirm is refused with no change.
- `insert_or_republish/5` reuses `Publication.republish_changeset/3` for the team-withdrawn row and
  additionally clears `team_prior_status`. Same id, new snapshot, `published_at = now`, rate limit
  applies. (The product records no "plan published" usage event today; `Metrics` events are
  `account_created`, `plan_copied` and practice facts, so neither republish nor restore adds one.)
- `PublishPlanLive` mount accepts `:withdrawn_by_team` with `changed?: true` for `:new`;
  the form is already prefilled from the publication in any state (`prefill/1`).
- `update_publication/4` and `withdraw/3` already refuse `withdrawn_by_team` (`{:not_published,
  :withdrawn_by_team}` and `:not_found`); tests pin that behaviour (FR-013).

**Rationale**: reuses one proven comparison, so "counted change" has a single definition across
038 and this feature (spec clarify).

**Alternatives considered**: a `team_withdrawn_digest` column compared with `Snapshot.digest/2`
(the digest includes form fields, which must not count); a "dirty since withdrawal" flag set by
every plan/exercise write (many write paths to touch, and it cannot see a revert, which FR-014
requires).

## R-08 The moderation record table and its immutability

**Decision**: table `moderation_records` (data-model.md § 2) with a `bigint` identity primary key
used as the pagination cursor (newest first = `id DESC`). Immutability is enforced in the database:

- a `BEFORE UPDATE` trigger raises unless the only change is `reason` set to `NULL`
  (needed by FR-021 account deletion);
- a `BEFORE DELETE` trigger always raises;
- `publication_id` has **no** foreign key (records must outlive erased publications);
- `team_identity_id` references `team_identities` with `ON DELETE RESTRICT` (identities are revoked,
  never deleted, 009), and the label is copied into `identity_label` at write time.

No content of the publication (title, description) and no email is stored; the reason is
team-written text.

**Rationale**: FR-008 "never changed or removed by any operation or screen" is strongest when the
database refuses it; triggers are plain SQL in the migration, no extension needed.

**Alternatives considered**: application-only immutability (any future `Repo.update_all` could
break it silently); `REVOKE UPDATE` on the role (the app connects as the owner role in dev/test and
production uses one role; not portable across environments).

## R-09 Account deletion (FR-021)

**Decision**: `Moderation.clear_reasons_for_user!/1` runs inside both deletion transactions in
`Fretmonk.Accounts` (`delete_account/1`, `delete_own_account/1`) immediately before
`Publications.erase_for_user!/1`: `UPDATE moderation_records SET reason = NULL WHERE
publication_id IN (SELECT id FROM publications WHERE user_id = $1) AND reason IS NOT NULL`. The
erase then deletes publications and (by existing cascade) reports; records survive with id,
action, outcome, states, label and time.

**Rationale**: order matters — after the erase the publication ids can no longer be resolved to
the user.

**Alternatives considered**: storing `author_id` on records (a user identifier in a permanent table
that must survive account deletion; spec forbids user data on records).

## R-10 Reading reports (FR-010)

**Decision**: `Fretmonk.Reports.for_team/1` returns, for a publication id, the publication's
status, title, author display name (`Accounts.display_name/1` evaluated under
`Gettext.with_locale(FretmonkWeb.Gettext, "en", …)` so the fallback name is English) and author
account id, and reports
ordered `inserted_at ASC, id ASC`, each with id, reason code, English label
(`Report.reason_label_en/1`), comment (plain string, JSON-escaped by `Jason`), reporter account id
and display name — or `null` id and `"deleted account"` when `reporter_id` is NULL — `inserted_at`
(ISO 8601 UTC) and `forwarded` (`forwarded_at != nil`). No email is ever selected (explicit
`select:` maps, never whole `User` structs). Works in every publication state. The read and the
`read_reports` record are written in one transaction.

**Rationale**: the reporter's display name comes from the report's `reporter_name` snapshot (039),
which is what the team saw in the forwarded message.

**Alternatives considered**: joining live `users.name` (could differ from the forwarded message;
also needs the user row that may be gone).

## R-11 Reason text (FR-011)

**Decision**: optional `reason` string in the JSON body of withdraw/restore. Trimmed; empty after
trim → `NULL`; > 500 characters (`String.length/1`, graphemes) → `422
{"errors":[{"field":"reason","code":"reason_too_long","message":"must be at most 500 characters"}]}`,
no transition, and a refused record with `refusal: "invalid_input"` (no reason stored on it). A
non-string `reason` → same `422` with `code: "reason_invalid"`. Check constraint
`char_length(reason) <= 500` as backstop. The reason is only returned by the records endpoint; no
author-facing query selects it.

**Rationale**: FR-011 and the edge case "markup-bearing reason stored and returned as plain text".

**Alternatives considered**: truncating silently (the team would believe a longer text was kept).

## R-12 Malformed request bodies

**Decision**: a malformed JSON body is answered `400` by `Plug.Parsers` in the endpoint before the
router; it is not recorded (no identity has been checked yet, nothing changes). Documented in the
contract and the operations note.

**Rationale**: parsing precedes routing for every route in the app; recording at that layer would
require a custom parser error handler for one feature. Nothing about a publication changes, which
is the safety property that matters.

**Alternatives considered**: a custom `Plug.Parsers` `:body_reader` / rescue to record
`invalid_input` (affects every JSON route of the application).

## R-13 Volume of refused-attempt records

**Decision**: every refused attempt writes one small row (no body, no credential). No rate limit
or coalescing is added. The operations note tells the team how to spot a flood by reading records
filtered by outcome; the app runs behind the existing Fly proxy limits.

**Rationale**: the spec requires a record per attempt (FR-004, SC-003/SC-004); at the target scale
a row is ~200 bytes, so even 1 million junk attempts is ~200 MB, visible long before it matters.

**Alternatives considered**: per-IP throttling of 401s (new state and tuning for a threat the scale
does not warrant; would also drop records the spec requires).

## R-14 Author-facing UI

**Decision**:

- **Plan screen** (`/plan/:id`, `FretmonkWeb.PlanComponents.plan_header/1`): when
  `@publish.status == :withdrawn_by_team`, render a neutral notice (`<.notice kind={:neutral}>`,
  02 §8) `#plan-team-withdrawn` in the header aside, `role="status"`, with title
  `plan.team_withdrawn.title` ("Publication withdrawn by the team") and body
  `plan.team_withdrawn.change_first` (before a counted change) or `plan.team_withdrawn.can_publish`
  (after). After a counted change, the existing `#plan-publish` link (or the disabled button + hint
  when the plan has no blocks) is shown. No "Published", "Unpublished changes", "View in the
  gallery", "Update publication" or "Withdraw from gallery" for this state (already true).
- **My plans** (`/plans`, `PlansLive`): a tag `#plans-team-withdrawn-<id>` with
  `plan.team_withdrawn.tag` ("Withdrawn by the team") in the tag list where "Published" sits. The
  row keeps the rest of its actions.
- **Publish plan** (`/plan/:id/publish`): reachable for `withdrawn_by_team` + changed, prefilled
  form (existing "form prefilled from a withdrawn publication" state).
- Information is in text (title + tag wording); the notice icon is decorative.

**Rationale**: FR-012, built from documented components (neutral notice 02 §8, tag), no new
component or variant.

**Alternatives considered**: an error-toned notice (02 §8 reserves danger for errors; this is a
state, not a failure); a flash message (disappears; FR-012 says "for as long as").

## R-15 Strings

**Decision**: new gettext keys in `priv/gettext/default.pot`, `en/…/default.po`,
`pt_BR/…/default.po` and the design-system string files:

| Key | en-US |
|---|---|
| `plan.team_withdrawn.title` | Publication withdrawn by the team |
| `plan.team_withdrawn.change_first` | Change the plan's week or blocks before you can publish it again. |
| `plan.team_withdrawn.can_publish` | You changed the plan, so you can publish it again. |
| `plan.team_withdrawn.tag` | Withdrawn by the team |

Portuguese texts live only in `pt_BR` catalogs (repository language rule). Team API messages are
English, team-facing, not catalog strings (same as 009).

## R-16 Privacy toward authors and other users (FR-017, SC-008)

**Decision**: no author-facing or user-facing query reads `moderation_records`, `reason`,
`team_prior_status` or report data. `publish_state/2` and `marks/1` expose only `status` and
`changed?`. The gallery reads are unchanged (`status = 'published'` filter) so a withdrawn
publication shows only the existing "plan not available" state. Data export (035) is unchanged —
it exports the user's own data and never included publications' moderation state. Tests grep
rendered Plan, My plans, Publish and gallery HTML for the reason text, the identity label and the
report comment.

## R-17 Testing strategy

**Decision**:

- ExUnit (`Fretmonk.DataCase`): `test/fretmonk/moderation_test.exs` — every row of R-05, records
  per operation, immutability triggers (update/delete raise; reason-to-null allowed), account
  deletion clearing reasons, ready-made plan and unknown ids, concurrency (team withdraw vs author
  publish/update/withdraw/delete and vs gallery copy, two processes with
  `Ecto.Adapters.SQL.Sandbox.allow/3` and `Process.monitor/1`).
- `test/fretmonk/publications_test.exs` (extended): republish block on/off per change kind
  (block change, exercise change, note, plan name, tempo log, revert), publish refused on equal
  content under lock, republish keeps id and clears the team state, rate limit applies.
- `test/fretmonk/templates_test.exs` (extended): `identify/1` kinds.
- `test/fretmonk_web/controllers/team_moderation_controller_test.exs`: each endpoint; 401 body
  identical for session-only, missing, malformed, unknown, expired and revoked; one refused record
  each with the right kind and never the token; 404/422 recorded; 009 routes still record nothing.
- `test/fretmonk_web/live/plan_team_withdrawn_live_test.exs` and plans list test: notice, tag,
  publish offered only after a counted change, no leak.
- Playwright `e2e/tests/moderation-*.spec.ts`: withdraw via API → gallery list/search/detail/copy
  gone; author notice → change → republish; restore; a11y (axe, keyboard, 320/1440) of the notice;
  the Plan and My plans conformance-audit entries gain the team-withdrawn state.

## R-18 Operations documentation

**Decision**: `docs/operations/team-moderation.md`: getting an identity (existing tasks), curl
recipes for the four endpoints, the takedown procedure for rights holders (reason format
suggestion "copyright, request received YYYY-MM-DD"), reading records, interpreting refusal kinds,
and the owner/response-time decision placeholder recorded as an operational decision (Q-1) rather
than product behaviour.

## R-19 Out of scope (confirmed)

Admin screens, in-product moderator role, automatic hiding after N reports (Q-13), notifying
authors/reporters/copiers, live push to viewers already on the detail page, changing copies.
