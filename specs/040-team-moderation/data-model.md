# Data Model: Team Moderation of the Gallery

**Feature**: `040-team-moderation` | Decisions referenced as R-xx are in [research.md](research.md).

One migration, generated with `mix ecto.gen.migration add_team_moderation`
(`priv/repo/migrations/<ts>_add_team_moderation.exs`), changes `publications` and creates
`moderation_records`. No other table changes. `publication_reports` (039) and `team_identities`
(009) are read, never altered.

## 1. `publications` (existing, changed)

New column:

| Column | Type | Null | Meaning |
|---|---|---|---|
| `team_prior_status` | `text` | yes | The status the publication had when the team withdrew it: `'published'` or `'withdrawn_by_author'`. Set only while `status = 'withdrawn_by_team'`. |

New check constraints:

- `publications_team_prior_status_valid`: `team_prior_status IS NULL OR team_prior_status IN
  ('published','withdrawn_by_author')`
- `publications_team_prior_status_coherent`: `(status = 'withdrawn_by_team') = (team_prior_status
  IS NOT NULL)`

Migration `up` backfills `team_prior_status = 'published'` for any row already in
`withdrawn_by_team` (none expected; no code path created that state before this feature) before
adding the coherence constraint. `down` drops both constraints and the column, after setting any
`withdrawn_by_team` row to `withdrawn_by_author`.

Existing constraints that keep holding in every transition (R-05):
`publications_status_valid`, `publications_withdrawn_at_coherent`
(`(status = 'published') = (withdrawn_at IS NULL)`), `publications_published_has_source`
(`status <> 'published' OR source_plan_id IS NOT NULL`), the partial list index
`WHERE status = 'published'`.

Schema `Fretmonk.Publications.Publication` gains:

```elixir
field :team_prior_status, Ecto.Enum, values: [:published, :withdrawn_by_author]
```

and two changesets used only by `Fretmonk.Moderation`:

- `team_withdraw_changeset(publication, now)` — `status: :withdrawn_by_team`,
  `team_prior_status: <current status>`, `withdrawn_at: publication.withdrawn_at || now`.
- `team_restore_changeset(publication)` — to `:published` (`withdrawn_at: nil`,
  `team_prior_status: nil`) when `team_prior_status == :published` and `source_plan_id` is not
  nil; otherwise to `:withdrawn_by_author` (`team_prior_status: nil`, `withdrawn_at` kept).
  Never touches `title`, `description`, `level`, `topics`, `content`, `content_digest`,
  `published_at`, `study_days`, `weekly_minutes`, `search_text`, `title_key` or `id` (SC-005).

`republish_changeset/3` additionally sets `team_prior_status: nil`.

### State transitions

```text
                 author publish (038)                   team withdraw
   (none) ─────────────────────────────▶ published ───────────────────────▶ withdrawn_by_team
                                           │   ▲                              │  │  ▲
                           author withdraw │   │ author republish             │  │  │ team withdraw
                    or plan deleted (038)  ▼   │ (038)                        │  │  │
                                    withdrawn_by_author ◀─────────────────────┘  │  │
                                           │   team restore when prior =         │  │
                                           │   withdrawn_by_author or no source  │  │
                                           └─────────────────────────────────────┼──┘
                                                                                 │
   published ◀── team restore when prior = published and source plan exists ─────┘
   published ◀── author republish when the plan content differs from `content` (R-07)
```

Rules:

- Team withdraw from `published` or `withdrawn_by_author` → `withdrawn_by_team`; from
  `withdrawn_by_team` → no change.
- Team restore from `withdrawn_by_team` only; from any other state → no change.
- Author publish on a `withdrawn_by_team` row is allowed only when the lifted-block rule holds
  (R-07); author update and author withdraw are always refused for `withdrawn_by_team`.
- Plan deletion leaves a `withdrawn_by_team` row's status untouched; the FK `ON DELETE SET NULL`
  clears `source_plan_id` (FR-022). The row is erased only with the author's account.

### Lifted-block rule (derived, not stored)

`lifted? = Snapshot.normalize(Snapshot.build(blocks, exercises)) != publication.content`, with a
build error counting as `true`. Computed by `Publications.publish_state/2`, `marks/1`,
`preview/3` and under lock in `publish/4`. `content` is the snapshot the team withdrew; nothing in
moderation changes it.

## 2. `moderation_records` (new)

| Column | Type | Null | Rules |
|---|---|---|---|
| `id` | `bigint GENERATED ALWAYS AS IDENTITY` PK | no | ordering and cursor (newest first = `id DESC`) |
| `occurred_at` | `timestamptz(6)` | no | UTC, set by the server (`DateTime.utc_now/0`) |
| `team_identity_id` | `uuid` FK → `team_identities(id)` `ON DELETE RESTRICT` | yes | `NULL` when no valid identity |
| `identity_label` | `text` | yes | copy of the identity's label at write time; `NULL` iff `team_identity_id` is `NULL` |
| `action` | `text` | no | `withdraw`, `restore`, `read_reports`, `read_records` |
| `outcome` | `text` | no | `changed`, `no_change`, `refused` |
| `refusal` | `text` | yes | when `outcome = 'refused'`: `missing_credential`, `invalid_credential`, `revoked_credential`, `publication_not_found`, `invalid_input`; else `NULL` |
| `publication_id` | `uuid` | yes | **no FK** (survives erasure); the target when given and castable to a UUID |
| `prior_state` | `text` | yes | publication status before the action, when a publication was found |
| `resulting_state` | `text` | yes | publication status after the action, when a publication was found |
| `reason` | `text` | yes | trimmed team text, 1–500 chars; only on `withdraw`/`restore` with outcome `changed`/`no_change`; cleared on author account deletion |

Check constraints:

- `moderation_records_action_valid`: `action IN ('withdraw','restore','read_reports','read_records')`
- `moderation_records_outcome_valid`: `outcome IN ('changed','no_change','refused')`
- `moderation_records_refusal_coherent`: `(outcome = 'refused') = (refusal IS NOT NULL)` and
  `refusal IS NULL OR refusal IN ('missing_credential','invalid_credential','revoked_credential','publication_not_found','invalid_input')`
- `moderation_records_identity_coherent`: `(team_identity_id IS NULL) = (identity_label IS NULL)`
- `moderation_records_identity_required`: `outcome = 'refused' OR team_identity_id IS NOT NULL`
- `moderation_records_credential_refusal_anonymous`:
  `refusal NOT IN ('missing_credential','invalid_credential','revoked_credential') OR team_identity_id IS NULL`
- `moderation_records_states_valid`: each of `prior_state`, `resulting_state` is `NULL` or in
  `('published','withdrawn_by_author','withdrawn_by_team')`
- `moderation_records_reason_length`: `reason IS NULL OR char_length(reason) BETWEEN 1 AND 500`
- `moderation_records_read_records_unrecorded`: `action <> 'read_records' OR outcome = 'refused'`
  (a successful records read is never recorded, R-02)

Indexes:

- `moderation_records_publication_id_index` on `(publication_id, id DESC)` — filtered listing and
  FR-021 reason clearing.
- primary key on `id` serves the unfiltered newest-first listing.

Triggers (immutability, R-08), created with `execute/2` in the migration:

```text
moderation_records_no_delete  BEFORE DELETE → RAISE EXCEPTION 'moderation records are permanent'
moderation_records_no_update  BEFORE UPDATE → RAISE unless NEW equals OLD in every column
                                              except reason, and NEW.reason IS NULL
```

Schema `Fretmonk.Moderation.Record` (`@primary_key {:id, :id, autogenerate: true}`), insert-only
changeset `create_changeset/1` from a map built by `Fretmonk.Moderation` (nothing is cast from
request params except the validated `reason`). Enum fields use `Ecto.Enum`.

What a record never holds: the bearer token or its hash, the request body, a user's email, name or
id, the publication's title, description or content, report comments or reporter data.

### Record matrix (what each request writes)

| Request | Outcome | Rows |
|---|---|---|
| any moderation route, 401 (missing/invalid/revoked) | `refused` + kind, no identity, target if castable | 1 |
| withdraw/restore/read_reports, valid identity, unknown/erased/ready-made/non-UUID id | `refused`, `publication_not_found`, identity | 1 |
| withdraw/restore, valid identity, reason invalid/too long | `refused`, `invalid_input`, identity, target, prior=resulting=current state | 1 |
| withdraw/restore, valid | `changed` or `no_change`, states, reason | 1 |
| read_reports, valid | `no_change`, prior=resulting=current state | 1 |
| read_records, valid | — | 0 |
| read_records, invalid `cursor`/`publication_id` from valid identity | `refused`, `invalid_input`, identity | 1 |
| malformed JSON body | answered 400 by the endpoint parser before auth (R-12) | 0 |

## 3. `publication_reports` (existing, read only)

Read by `Reports.for_team/1` (R-10): `id`, `reason`, `comment`, `reporter_id`, `reporter_name`,
`inserted_at`, `forwarded_at`. Not changed. Still cascades with the publication on account
deletion. Users still cannot report a non-`published` publication (039 rule unchanged).

## 4. `team_identities` (existing, read only)

Read by `Templates.identify/1` (R-03). Identities are never deleted (009), which makes the
`ON DELETE RESTRICT` reference from records safe; revocation sets `revoked_at` and leaves records
untouched (FR-002, US4-4).

## 5. Validation rules summary

| Input | Rule | Failure |
|---|---|---|
| `:id` path segment | `Ecto.UUID.cast/1` and an existing `publications` row | `404 publication_not_found`, recorded |
| `reason` | optional; string; trimmed; empty → nil; ≤ 500 chars | `422 reason_invalid` / `reason_too_long`, recorded `invalid_input` |
| `publication_id` query (records) | optional UUID | `422 publication_id_invalid`, recorded `invalid_input` |
| `cursor` query (records) | optional, URL-safe base64 of a positive integer | `422 cursor_invalid`, recorded `invalid_input` |
| bearer token | R-03 | `401 unauthorized`, recorded with kind |
