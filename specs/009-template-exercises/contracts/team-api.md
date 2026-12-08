# Contract: Team Templates API

**Feature**: `009-template-exercises` | Decisions: research R-03 – R-06, R-11, R-12

Machine-facing JSON over HTTPS, served by the product's endpoint. No screens. Pipeline
`:team_api` = `accepts ["json"]` + `GuitarRitualWeb.TeamAuth` plug. It does **not** fetch the
session, so a user's cookie is ignored. Routes are declared with `log: false`.

## Authentication

```
Authorization: Bearer grt_<43 URL-safe base64 chars>
```

| Condition | Status | Body |
|---|---|---|
| Header missing or not `Bearer` | `401` | `{"error": "unauthorized"}` |
| Token unknown, revoked or expired | `401` | `{"error": "unauthorized"}` (indistinguishable) |
| Only a user session cookie | `401` | same |
| Valid | proceeds; `conn.assigns.team_identity` set | |

A `401` changes nothing and records nothing. Responses carry `cache-control: no-store`.

## `PUT /team/templates` — load or update

Request (`content-type: application/json`; same format as `priv/content/templates.json`):

```json
{
  "templates": [
    {
      "key": "chromatic-1-2-3-4",
      "category": "warm_up",
      "default_duration_minutes": 5,
      "default_start_bpm": 60,
      "default_target_bpm": 100,
      "texts": {
        "pt": {"name": "Cromático 1-2-3-4", "instructions": "Desenvolve independência…"},
        "en": {"name": "Chromatic 1-2-3-4", "instructions": "Builds finger independence…"}
      }
    }
  ]
}
```

Rules: [data-model.md § 6](../data-model.md). `instructions` may be omitted (stored as `""`).

### `200 OK` — applied (all items valid)

```json
{"results": [
  {"key": "chromatic-1-2-3-4", "status": "loaded"},
  {"key": "major-scale-caged-shapes", "status": "unchanged"},
  {"key": "legato-hammer-pull", "status": "updated"}
]}
```

- `loaded`: key did not exist → template created; one `load` record.
- `updated`: key existed and data differs → full replacement (languages not sent are removed);
  one `update` record.
- `unchanged`: identical after normalization (trim of names) → nothing written, no record.
- Order of `results` = order of the request.

### `422 Unprocessable Entity` — nothing applied, nothing recorded

```json
{"errors": [
  {"key": "chromatic-1-2-3-4", "field": "default_duration_minutes", "code": "duration_invalid",
   "message": "must be one of 5, 10, …, 120"},
  {"key": "scale-x", "field": "texts.es", "code": "language_unsupported",
   "message": "language \"es\" is not supported; use pt or en"},
  {"key": null, "index": 3, "field": "key", "code": "key_invalid",
   "message": "must be 1–64 characters of a–z, 0–9 and -, starting with a letter or digit"}
]}
```

- Every problem in every item is listed; `key` is `null` (with `index`) when the key itself is
  invalid. Messages are English, team-facing, and never echo submitted name/instructions text.
- Malformed JSON → `400 {"error": "malformed_json"}`. Body over 1 MB → `413`.

### Idempotency and concurrency

Sending the same body again yields all `unchanged` and adds no record. Concurrent requests on the
same key serialize on a row lock; the second sees the first's data.

## `GET /team/templates/changes?key=<team key>` — read the record

`key` is required and must have the key format (`422` otherwise). Returns newest first, at most 500:

```json
{"changes": [
  {"identity": "Ana Souza", "action": "update", "key": "chromatic-1-2-3-4",
   "at": "2026-12-08T14:03:11.204311Z"},
  {"identity": "Bruno Lima", "action": "load", "key": "chromatic-1-2-3-4",
   "at": "2026-12-01T09:00:00.000000Z"}
]}
```

There is no endpoint, parameter or method that updates or deletes a record; the table is
append-only at the database level (trigger). Records stay readable after their identity is revoked.

## Other methods

Any other method or path under `/team` → `404` (Phoenix default). There is no delete operation
for templates in this feature.

## Identity administration (outside HTTP)

| Action | Release | Development |
|---|---|---|
| Grant | `bin/guitar_ritual eval 'GuitarRitual.Release.grant_team_identity("Ana Souza", 180)'` | `mix team.identity.grant "Ana Souza" --days 180` |
| List | `… eval 'GuitarRitual.Release.list_team_identities()'` | `mix team.identity.list` |
| Revoke | `… eval 'GuitarRitual.Release.revoke_team_identity("<id>")'` | `mix team.identity.revoke <id>` |

Grant prints the plaintext token once. List prints id, label, expires_at, revoked_at (never the
hash). Revoke is immediate (next request is `401`) and idempotent.

## Push client

`mix templates.push [FILE] [--url URL]` — defaults `FILE=priv/content/templates.json`,
`URL=http://localhost:4000`; token from `GUITAR_RITUAL_TEAM_TOKEN`. Sends the file with `Req.put/2`,
prints one line per key (`loaded`/`updated`/`unchanged`) or every error, and exits non-zero on any
non-`200`.

## Starter content file

`priv/content/templates.json` — at least the five templates of research R-11, all with `pt` name
and instructions, `chromatic-1-2-3-4` named "Cromático 1-2-3-4" in category `warm_up`. Validated
by a unit test through `Templates.apply_batch/2`. Never applied by seeds, migrations or per user.
