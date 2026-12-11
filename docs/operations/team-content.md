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

## 5. Operating notes

- Routes are not logged (`log: false`) and answer `cache-control: no-store`.
- A request cannot half-apply: fix every reported error and send the whole batch again.
- Removing a plan is not part of the operation; to retire one from the gallery, send it without
  a `pt` text.
