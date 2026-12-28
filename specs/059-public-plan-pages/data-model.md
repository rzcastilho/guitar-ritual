# Data model: Public plan pages for visitors (059)

## 1. `publications` (existing table, two new columns)

| Column | Type | Null | Default | Notes |
|---|---|---|---|---|
| `reach` | `text` (Ecto.Enum `:signed_in`, `:public`) | no | `'signed_in'` | Audience of the publication. Existing rows backfill to `signed_in` by the column default (FR-012). |
| `made_public_at` | `timestamptz` (`utc_datetime_usec`) | yes | — | Moment the author agreed; set together with `reach = public`, never cleared (FR-015b). |

Constraints (migration `add_reach_to_publications`, generated with `mix ecto.gen.migration`):

- `publications_reach_valid`: `reach IN ('signed_in', 'public')`.
- `publications_reach_agreement_coherent`: `(reach = 'public') = (made_public_at IS NOT NULL)`.
- No index: reach is read only together with the primary key lookup.

Schema `Fretmonk.Publications.Publication`: `field :reach, Ecto.Enum, values: [:signed_in, :public], default: :signed_in` and `field :made_public_at, :utc_datetime_usec`. Neither field is in any `cast` list (set programmatically only).

### Transitions of `reach`

| From | Event | To | Changeset |
|---|---|---|---|
| — | `Publications.publish/4` inserts a new row after the notice | `public`, `made_public_at = now` | `create_changeset/3` |
| any, status `withdrawn_by_author` | `publish/4` republishes the same row after the notice | `public`, `made_public_at = made_public_at \|\| now` | `republish_changeset/3` |
| `signed_in`, status `published` | author confirms "Make public" | `public`, `made_public_at = now` | new `make_public_changeset/2` |
| `signed_in`, status `published` | author confirms an update after the notice | `public`, `made_public_at = now` | `update_changeset/2` gains `put_public/2` |
| `public` | author update | `public` (unchanged) | `update_changeset/2` |
| any | team withdraw / team restore / author withdraw / time / views | unchanged | `team_withdraw_changeset/2`, `team_restore_changeset/1`, `withdraw_changeset/2` never touch reach (FR-013, FR-020) |
| `public` | anything | — | no changeset narrows reach (FR-014) |

`status` transitions (spec 038/040) are unchanged.

## 2. Ledger action (existing `changes` ledger)

New action string `"make_publication_public"` for `Ledger.run/5`, result
`%{"publication_id" => id}`, replayed by a new `replay/3` clause (idempotent per `request_id`).
Not rate limited (it only widens one existing row of the owner).

## 3. Derived read models (no storage)

### Plan access (`Fretmonk.Gallery.access/2`)

Input: `scope :: Scope.t() | nil`, `target :: {:team_plan, key} | {:team_exercise, key, template_key} | {:publication, id} | {:publication_exercise, id, ref}`.

| Condition | Result |
|---|---|
| Malformed key/id, unknown, team plan not `listed`, publication `status != :published`, author erased | `:unavailable` |
| Publication `published`, `reach = :signed_in`, `scope == nil` | `:sign_in_required` (no other data) |
| Exercise ref/template not part of the plan | `:unavailable` |
| Otherwise | `:readable` |

The existing `get_plan/2`, `get_plan_exercise/3`, `get_publication/2` and `get_publication_exercise/3`
accept `nil` scope and return `{:error, :sign_in_required}` exactly where `access/2` would, so the plug
and the LiveView cannot disagree.

### Visitor plan view

Same map as today's `get_publication/2` / `get_plan/2` output, with `own?: false` for `nil`.
Fields that MUST NOT be present for any reader (already absent from the snapshot, asserted by tests,
FR-004): user email, `user_id`, block notes, tempo log, recordings, copy counts, report state. For a
visitor the LiveView also never calls `Reports.reported?/2`.

## 4. Rate-limit store (ETS, in memory, not persisted)

Table `:public_plan_hits`, `:ordered_set`, `:public`, owned by `FretmonkWeb.PublicPlanLimiter`.

| Key | Value |
|---|---|
| `{address :: :inet.ip_address(), monotonic_us :: integer, unique :: integer}` | none |

- Read/insert: count of keys for `address` with `monotonic_us > now − window_us`; insert only when below `limit`.
- Retry hint: `ceil((oldest_in_window + window_us − now) / 1_000_000)` seconds, minimum 1.
- Sweep every 10 s: delete keys older than the window. Nothing survives a restart; nothing reaches the database or logs (FR-024).
- Config: `config :fretmonk, FretmonkWeb.PublicPlanLimiter, limit: 60, window_s: 60` (single source; test config may lower it).

## 5. Data export

`Fretmonk.DataExport` gains `{"publications", [...]}`: per publication of the user, `id`, `title`, `status`, `reach`, `made_public_at`, `published_at` (FR-015b). Snapshot content is not repeated (the plans section already exports the source plan).

## 6. Validation rules summary

- Reach and `made_public_at` set only by server code paths in § 1; never from form params.
- `make_public` requires: owner of the plan (`owned_plan/2`), publication `status = :published`, `reach = :signed_in`; otherwise `:not_found` (published by someone else, withdrawn, team-withdrawn) or `{:ok, already_public?: true}` when already public.
