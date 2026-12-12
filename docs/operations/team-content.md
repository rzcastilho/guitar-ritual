# Team content: templates and ready-made plans

How the team loads and updates exercise templates (009) and the ready-made plans of the gallery
(011) outside the screens. There is no admin UI: every change goes through one audited operation,
`PUT /team/content`. Full request/response shapes: `specs/011-ready-made-plans-gallery/contracts/team-api.md`.

Users see a change on their next view of the gallery. Loading or updating content never touches
user data (plans, exercises, sessions).

## 1. Get a team identity

```bash
mix team.identity.grant "Ana (content)"   # prints a grt_… token once; store it safely
mix team.identity.list
mix team.identity.revoke <id>             # immediate; later requests answer 401
```

In a release, use `bin/fretmonk eval` with the matching `Fretmonk.Release` functions.
Identities expire; tokens are never logged or stored in plain text.

## 2. Push content

### `PUT /team/content`

All or nothing: templates are validated, then plans against the templates visible after this
request, and only if nothing failed one transaction applies everything.

```bash
curl -s -X PUT https://$HOST/team/content \
  -H "authorization: Bearer $FRETMONK_TEAM_TOKEN" \
  -H "content-type: application/json" \
  --data-binary @priv/content/plans.json
```

- Body ≤ 1 MB; `templates` (≤ 200) and/or `plans` (≤ 100), at least one non-empty.
- `200` → `{"templates": [...], "plans": [{"key": …, "status": "loaded|updated|unchanged"}]}`.
  `unchanged` writes no record. An update replaces the plan fully (languages not sent are removed).
- `422` → every error with `section`, `key`, `field`, `code`; nothing is applied or recorded.
  Messages never echo titles, descriptions or instructions.
- `401 {"error":"unauthorized"}` for a missing, unknown, revoked or expired token; nothing changes.
- A plan without a `pt` text is not listed in the gallery (it disappears from list, count, search
  and address) until a `pt` text is sent again.

### `mix content.push` (development / any machine with the source)

```bash
FRETMONK_TEAM_TOKEN=grt_… mix templates.push          # starter templates first
FRETMONK_TEAM_TOKEN=grt_… mix content.push            # priv/content/plans.json
FRETMONK_TEAM_TOKEN=grt_… mix content.push my.json --url https://example.com
```

Prints `plans <key>: loaded|updated|unchanged`, or each error as
`<section> <key|item N> <field> <code>: <message>`, and exits non-zero on any non-200 answer.
Running it twice is safe: the second run reports `unchanged` and writes no record.

### Release: `curl`

A release has no Mix. Send the file with the `curl` form above; read the answer's status line
(`-i` or `-w '%{http_code}'`) in scripts, because a `422` is a normal, informative outcome.

## 3. Audit: `GET /team/plans/changes`

```bash
curl -s -H "authorization: Bearer $FRETMONK_TEAM_TOKEN" \
  "https://$HOST/team/plans/changes?key=pentatonic-starter"
```

Newest first, at most 500 records of `{identity, action: load|update, key, at}`. Unknown key →
`200 {"changes": []}`; malformed key → `422`. Templates have the equivalent
`GET /team/templates/changes`. Records never contain user data and are permanent.

## 4. Usage signals: `GET /team/metrics`

Read-only; same token as above. Reading changes nothing and leaves no audit record.

```bash
curl -s -H "authorization: Bearer $FRETMONK_TEAM_TOKEN" https://$HOST/team/metrics
```

`200` returns `as_of` (UTC date) and four signals, each a list of exactly 12 entries newest
first (tempo progress is a single object):

- `consistency.weeks`: `week_start`, `sessions`, `active_users`, `sessions_per_active_user`
  (`null` with no active users).
- `tempo_progress`: `pairs`, `mean_percent`, `median_percent` (progress toward each exercise
  target; `null` with no pairs; may be negative).
- `retention.cohorts`: `month`, `cohort_size`, `matured`, `retained`, `retention_percent`
  (a session 30 to 37 days after sign-up; `null` until a member matured).
- `growth.months`: `month`, `accounts`.

No account, event or exercise identifier ever appears. Refusals: `401 {"error":"unauthorized"}`
(missing, unknown, revoked or expired token); `503 {"error":"unavailable"}` when the database
cannot answer. Full contract: `specs/029-usage-metrics/contracts/team-metrics-api.md`.

## 5. Material: tuning, clips, audio, tablature, diagram

A template item may carry the same material as an own exercise. Every field is optional; the
fields are validated with the same rules as the exercise screens (033). Full contract:
`specs/033-add-material-support-to-templates/contracts/team-api-material.md`.

| Field | Shape | Limits | Absent / `null` |
|---|---|---|---|
| `tuning` | `"standard"` \| `"drop_d"` \| `"half_step_down"` | — | `standard` |
| `clips` | list of `{url, start_seconds, end_seconds, name, loop}` | ≤ 20; `url` required (YouTube); times whole seconds 0–43,200, end > start; name ≤ 100 characters | none |
| `audio_items` | list of `{url, start_seconds, end_seconds, name, kind, loop}` | ≤ 20; `url` a complete `https` link ≤ 2,048 characters; `kind` `backing` (default) or `reference` | none |
| `tablature` | `{signature, measures, notes}` | signature `4/4`, `3/4` or `6/8`; measures 1–16; ≤ 1,536 notes `[string 1–6, position ≥ 1, fret 0–24 or "x", technique "h"\|"p"\|"/"\|"b"\|"~" or null]`, one per (string, position), no technique on `"x"` | blank tablature |
| `fretboard` | diagram object, exactly the keys the fretboard editor produces (`mode root scale chord chord_root extras highlights strings label mirrored`; `region`, `marks`, `name` may be omitted) | `scale`/`chord` ids and `chord_root` must be valid even in `scale` mode; `strings` is 6 booleans | no diagram |

**Full replacement.** A template is replaced as a whole: material not sent is removed (an absent
or empty `clips` deletes the stored clips). Resend everything you want to keep. Users' earlier
copies are never touched. A push that differs only in normalized material (another YouTube link
form, padded names, notes in another order) is `unchanged`; a real material difference is
`updated` and writes one `update` record.

**Errors (`422`, nothing applied).** `field` is a path such as `clips.3.end_seconds`.

| Code | Meaning |
|---|---|
| `clips_invalid`, `audio_items_invalid` | not a list, or more than 20 entries |
| `item_invalid` | entry not an object, or name not text |
| `field_unknown` | key not allowed in the entry |
| `link_invalid` | missing or unrecognized link (clip: YouTube; audio: complete `https`, ≤ 2,048) |
| `time_invalid` | not a whole number of seconds 0–43,200 |
| `end_after_start` | end ≤ start (missing start counts as 0) |
| `name_too_long` | name over 100 characters |
| `kind_invalid` | not `backing` or `reference` |
| `loop_invalid` | not true/false |
| `tablature_invalid`, `fretboard_invalid`, `tuning_invalid` | the value breaks a rule above |

**Body limit.** A body over 1,000,000 bytes (1 MB) answers `413` and writes nothing. With
`accept: application/json` the answer is
`{"error":"body_too_large","limit_bytes":1000000,"message":"…"}`; the Mix tasks send that header
and print the message. Split the file into smaller requests yourself; nothing splits it for you.

**Example.**

```bash
curl -s -X PUT https://$HOST/team/templates \
  -H "authorization: Bearer $FRETMONK_TEAM_TOKEN" \
  -H "content-type: application/json" \
  -H "accept: application/json" \
  --data-binary @- <<'JSON'
{ "templates": [ {
  "key": "major-scale-caged-shapes",
  "category": "theory",
  "default_duration_minutes": 15,
  "default_start_bpm": 50,
  "default_target_bpm": 90,
  "texts": { "pt": { "name": "Escala maior em 5 formas", "instructions": "…" } },
  "tuning": "standard",
  "clips": [
    { "url": "https://youtu.be/dQw4w9WgXcQ", "start_seconds": 30, "end_seconds": 95,
      "name": "Shape E", "loop": true }
  ],
  "audio_items": [
    { "url": "https://example.com/backing-a-major-90.mp3", "start_seconds": 0,
      "end_seconds": 120, "name": "Backing in A", "kind": "backing", "loop": false }
  ],
  "tablature": {
    "signature": "4/4", "measures": 1,
    "notes": [[6, 1, 5, null], [6, 3, 7, "h"], [5, 5, 4, null], [5, 7, "x", null]]
  },
  "fretboard": {
    "mode": "scale", "root": 0, "scale": "major", "chord": "major", "chord_root": 0,
    "extras": [], "highlights": [0], "strings": [true, true, true, true, true, true],
    "label": "interval", "mirrored": false,
    "region": { "kind": "caged", "from": 0, "to": 17, "shape": "E", "position": 1 }
  }
} ] }
JSON
```

The starter file `priv/content/templates.json` carries tablature (and, for the major scale, a
diagram) as a worked example; it has no clip or audio link.

## 6. Operating notes

- Routes are not logged (`log: false`) and answer `cache-control: no-store`.
- A request cannot half-apply: fix every reported error and send the whole batch again.
- Removing a plan is not part of the operation; to retire one from the gallery, send it without
  a `pt` text.
