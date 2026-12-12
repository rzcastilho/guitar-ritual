# Contract: Team Moderation API

**Feature**: `040-team-moderation` | Decisions: research R-02 – R-05, R-10 – R-12

Machine-facing JSON over HTTPS, in the same family as the 009 team API
(`specs/009-template-exercises/contracts/team-api.md`). No screens. Pipeline `:team_moderation` =
`accepts ["json"]` + `FretmonkWeb.TeamAuth, on_refused: {FretmonkWeb.TeamModerationController,
:record_refused}`. The session is never fetched. Every route is declared with `log: false`.
Every response carries `cache-control: no-store` and `content-type: application/json`.

## Authentication

```
Authorization: Bearer grt_<43 URL-safe base64 chars>
```

| Condition | Status | Body | Recorded refusal kind |
|---|---|---|---|
| Header missing, repeated, not `Bearer`, empty, not `grt_…`, or > 200 bytes | `401` | `{"error":"unauthorized"}` | `missing_credential` |
| Only a user session cookie (no header) | `401` | same | `missing_credential` |
| Well-formed token, unknown hash, or expired | `401` | same | `invalid_credential` |
| Token of a revoked identity | `401` | same | `revoked_credential` |
| Valid | proceeds; `conn.assigns.team_identity` set | | |

The `401` body is identical for every kind (FR-004). Each `401` on these routes writes exactly one
`moderation_records` row: `outcome: "refused"`, the kind, the attempted `action`, `publication_id`
when the target casts to a UUID, no identity, no credential value. Nothing else changes.

The 009/011/029 routes (`/team/templates`, `/team/content`, `/team/plans/changes`,
`/team/metrics`) keep the `:team_api` pipeline and record nothing on `401`.

## Common errors

| Status | Body | When | Recorded |
|---|---|---|---|
| `400` | Phoenix parser error | malformed JSON body (before auth, R-12) | no |
| `404` | `{"error":"publication_not_found"}` | id not a UUID, no such publication (never existed or erased), or a ready-made plan key | yes, `publication_not_found` |
| `422` | `{"errors":[{"field": f, "code": c, "message": m}]}` | invalid input from a valid identity | yes, `invalid_input` |
| `503` | `{"error":"unavailable"}` | database unavailable | no (nothing could be written) |

Messages are English and never echo submitted text.

## Publication representation

```json
{"id": "0b9e…-uuid", "state": "published | withdrawn_by_author | withdrawn_by_team"}
```

## `POST /team/publications/:id/withdraw`

Request body (optional; `{}` or no body allowed):

```json
{"reason": "copyright, request received 2026-12-01"}
```

`reason`: optional string, trimmed, ≤ 500 characters; stored on the record only.

### `200 OK`

```json
{
  "publication": {"id": "…", "state": "withdrawn_by_team"},
  "outcome": "changed",
  "prior_state": "published",
  "record_id": 1842
}
```

- `outcome: "changed"` from `published` or `withdrawn_by_author`.
- `outcome: "no_change"` when already `withdrawn_by_team` (retry-safe; `prior_state` equals the
  current state).
- From the moment this response is sent, gallery list, search, filters, detail and copy no longer
  return or act on the publication (FR-023).

### `422` codes

`reason_invalid` (not a string), `reason_too_long` (> 500 characters after trim). No transition.

## `POST /team/publications/:id/restore`

Same request body and error codes as withdraw.

### `200 OK`

```json
{
  "publication": {"id": "…", "state": "published"},
  "outcome": "changed",
  "prior_state": "withdrawn_by_team",
  "record_id": 1843
}
```

- From `withdrawn_by_team` with prior `published` and an existing source plan → `published`
  (title, description, level, topics, content, `published_at` and id unchanged).
- From `withdrawn_by_team` with prior `withdrawn_by_author`, or with the source plan deleted →
  `withdrawn_by_author`.
- From any other state → `outcome: "no_change"`, current state returned.
- Not subject to the author's publication limit.

## `GET /team/publications/:id/reports`

### `200 OK`

```json
{
  "publication": {
    "id": "…",
    "state": "published",
    "title": "Alternate picking in 4 weeks",
    "author": {"account_id": "…uuid", "display_name": "Rita"}
  },
  "reports": [
    {
      "id": "…uuid",
      "reason": "copyright",
      "reason_label": "Copyright infringement",
      "comment": "Copied from <b>my</b> course",
      "reporter": {"account_id": "…uuid", "display_name": "João"},
      "submitted_at": "2026-12-10T14:03:22.120391Z",
      "forwarded": true
    },
    {
      "id": "…uuid",
      "reason": "other",
      "reason_label": "Other",
      "comment": null,
      "reporter": {"account_id": null, "display_name": "deleted account"},
      "submitted_at": "2026-12-11T09:00:00.000000Z",
      "forwarded": false
    }
  ],
  "record_id": 1844
}
```

- Any publication state. Reports oldest first; `[]` when none.
- `comment` is returned as stored plain text (JSON-escaped, never interpreted).
- No field carries an email address.
- Writes one record: `action: "read_reports"`, `outcome: "no_change"`.

## `GET /team/moderation/records`

Query parameters (all optional): `publication_id` (UUID), `cursor` (opaque, from the previous
page).

### `200 OK`

```json
{
  "records": [
    {
      "id": 1844,
      "occurred_at": "2026-12-12T10:15:02.004211Z",
      "action": "read_reports",
      "outcome": "no_change",
      "refusal": null,
      "identity_label": "Ana (moderation)",
      "publication_id": "…uuid",
      "prior_state": "published",
      "resulting_state": "published",
      "reason": null
    },
    {
      "id": 1840,
      "occurred_at": "2026-12-12T10:14:00.000000Z",
      "action": "withdraw",
      "outcome": "refused",
      "refusal": "revoked_credential",
      "identity_label": null,
      "publication_id": "…uuid",
      "prior_state": null,
      "resulting_state": null,
      "reason": null
    }
  ],
  "next_cursor": "MTgzOQ"
}
```

- Newest first (`id DESC`), at most 100 per response; `next_cursor` is `null` on the last page.
- Includes refused attempts of every kind and records of revoked identities.
- A successful read writes no record. A `401` writes a refused record with `action:
  "read_records"`; invalid `publication_id`/`cursor` → `422` (`publication_id_invalid`,
  `cursor_invalid`) and a refused `invalid_input` record.

## Retry semantics

All four operations are safe to retry after a network failure: withdraw/restore converge on the
target state and answer `no_change` with the current state; reads have no effect beyond their
record.
