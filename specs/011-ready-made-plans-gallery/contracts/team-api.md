# Contract: Team Content API (templates + ready-made plans)

**Feature**: `011-ready-made-plans-gallery` | Decisions: research R-03, R-04, R-06 – R-08, R-15

Extends the 009 contract (`specs/009-template-exercises/contracts/team-api.md`), which stays valid
unchanged for `PUT /team/templates` and `GET /team/templates/changes`. All routes below use the
existing `:team_api` pipeline: `accepts ["json"]` + `GuitarRitualWeb.TeamAuth`; the session is
never fetched; routes are declared `log: false`; responses carry `cache-control: no-store`.

## Authentication (unchanged from 009)

`Authorization: Bearer grt_…` of a `team_identities` row that is not revoked and not expired.
Missing header, non-Bearer scheme, unknown/revoked/expired token, or only a user session cookie →
`401 {"error": "unauthorized"}`, nothing changed, nothing recorded.

## `PUT /team/content` — load or update templates and plans, all or nothing

Request body (≤ 1 MB, the endpoint's parser limit):

```json
{
  "templates": [ /* optional; 009 template items, ≤ 200 */ ],
  "plans": [
    {
      "key": "pentatonic-starter",
      "level": "beginner",
      "topics": ["scales", "improvisation"],
      "texts": {
        "pt": {"title": "Pentatônica para iniciantes", "description": "Quatro dias por semana…"},
        "en": {"title": "Pentatonic for beginners", "description": "Four days a week…"}
      },
      "blocks": [
        {"template": "chromatic-1-2-3-4", "day": 1, "position": 1,
         "duration_minutes": 5, "start_bpm": 60, "target_bpm": 80, "tools": ["metronome"]},
        {"template": "pentatonic-minor-box-1", "day": 1, "position": 2,
         "duration_minutes": 15, "start_bpm": 60, "target_bpm": 90}
      ]
    }
  ]
}
```

- At least one of `templates`/`plans` must be a non-empty list; any other top-level field →
  `field_unknown`.
- Plan item rules: [data-model.md § 6](../data-model.md).
- Processing order: templates validated (009 rules) → plans validated against the template keys
  visible after the request's templates → if no error, one transaction applies templates, then
  plans (research R-04).

### `200 OK`

```json
{
  "templates": [{"key": "chromatic-1-2-3-4", "status": "unchanged"}],
  "plans": [
    {"key": "pentatonic-starter", "status": "loaded"},
    {"key": "alternate-picking-builder", "status": "updated"},
    {"key": "legato-and-speed", "status": "unchanged"}
  ]
}
```

Both lists are always present (empty when not sent), in request order.

| Status | Meaning | Record |
|---|---|---|
| `loaded` | key did not exist → created; `published_at = now` | one `load` |
| `updated` | key existed, content digest differs → full replacement (texts, blocks, level, topics; languages not sent removed); `published_at` kept, `updated_at = now` | one `update` |
| `unchanged` | key existed, same content digest | none |

### `422 Unprocessable Entity` — nothing applied, nothing recorded

```json
{"errors": [
  {"section": "plans", "key": "pentatonic-starter", "field": "blocks[1].duration_minutes",
   "code": "duration_invalid", "message": "must be one of 5, 10, …, 120"},
  {"section": "plans", "key": "pentatonic-starter", "field": "blocks[0].template",
   "code": "template_unknown", "message": "template \"scale-x\" does not exist or has no pt name"},
  {"section": "plans", "key": null, "index": 2, "field": "key", "code": "key_invalid",
   "message": "must be 1–64 characters of a–z, 0–9 and -, starting with a letter or digit"},
  {"section": "templates", "key": "legato-hammer-pull", "field": "texts.pt.name",
   "code": "name_too_long", "message": "name exceeds 100 characters"}
]}
```

- `section` is `templates` or `plans` (or `request` for top-level problems such as
  `content_required` and `field_unknown`).
- `index` appears only when `key` is `null`. Messages are English, never echo titles,
  descriptions, names or instructions (template keys referenced by a block *are* echoed: they are
  team identifiers, not content).
- A body over 1 MB → `413` from the parser; nothing applied.

## `GET /team/plans/changes?key=<plan key>` — the permanent record of one plan

`200 OK`, newest first, at most 500:

```json
{"changes": [
  {"identity": "Ana (content)", "action": "update", "key": "pentatonic-starter", "at": "2026-12-10T14:03:11.123456Z"},
  {"identity": "Ana (content)", "action": "load",   "key": "pentatonic-starter", "at": "2026-12-09T18:20:00.000001Z"}
]}
```

Invalid key format → `422 {"errors": [{"key": null, "field": "key", "code": "key_invalid", …}]}`.
Unknown key → `200 {"changes": []}`. Records never contain user data.

## `PUT /team/templates` and `GET /team/templates/changes` (009)

Unchanged request and response shapes. `PUT /team/templates` now runs through the same
`TeamContent` orchestration with no plans; its 009 response `{"results": [...]}` and error shape
(no `section` field) are preserved.

## Mix task: `mix content.push`

```
GUITAR_RITUAL_TEAM_TOKEN=grt_… mix content.push [FILE] [--url URL]
```

`FILE` defaults to `priv/content/plans.json`, `URL` to `http://localhost:4000`. Sends the file to
`PUT /team/content` with Req (`retry: false`). Prints `templates <key>: <status>` /
`plans <key>: <status>` per key, or every error as `<section> <key|item N> <field> <code>: <message>`;
exits non-zero on any non-200 answer. `mix templates.push` is unchanged. In a release, the same
request is made with `curl` (documented in `docs/operations/`).

## Starter file `priv/content/plans.json`

`{"plans": [...]}` in the format above: 6 plans, 2 per level, topics covering at least technique,
scales, rhythm, improvisation and music-theory, `pt` and `en` texts on every plan, blocks
referencing only the five templates of `priv/content/templates.json`. Applied only through the
team operation (`mix content.push` after `mix templates.push`, or the test-only route).

## Test-only routes (compiled only with `:test_routes`, never in production)

| Route | Effect |
|---|---|
| `POST /__test__/team/starter-plans` | grants a fresh identity "starter content" and applies `templates.json` + `plans.json` through `TeamContent` (records written) |
| `POST /__test__/gallery/seed-many` `{"count": 5000}` | bulk-inserts listed plans directly (performance only; no records) |
| `DELETE /__test__/team/plans` | deletes every gallery plan (blocks/texts cascade); `globalSetup` calls it **before** `DELETE /__test__/team/templates` |

`DELETE /__test__/team/templates` (009) first deletes gallery plans as well, because gallery blocks
restrict template deletion.
