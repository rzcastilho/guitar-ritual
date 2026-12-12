# Team moderation of the gallery

How the team withdraws a publication from the gallery, restores it by mistake, checks the
reports about it and reads the permanent record of every attempt (040). There is no admin
screen: everything goes through four endpoints under `/team`. Full shapes:
`specs/040-team-moderation/contracts/team-moderation-api.md`.

Withdrawing hides the publication from the gallery, search and its address at once. Copies
already made by other users are never touched. The author sees "Publication withdrawn by the
team" on the plan and can publish again only after changing the plan's blocks or exercises.

## 1. Get a team identity

Same identities as the other team APIs (009/011/029); nothing new to grant.

```bash
mix team.identity.grant "Ana (moderation)"   # prints a grt_… token once; store it safely
mix team.identity.list
mix team.identity.revoke <id>                # immediate; later requests answer 401
```

In a release use `bin/fretmonk eval` with the matching `Fretmonk.Release` functions. The label
is stored on every record the identity writes, so use a personal one. Tokens are never logged or
stored in plain text; they expire (1–365 days, default 180).

```bash
export H=https://$HOST
export T=grt_…
```

## 2. Endpoints

All requests need `authorization: Bearer $T`. Every response is JSON with `cache-control: no-store`.
A user session cookie gives no access.

### Withdraw: `POST /team/publications/:id/withdraw`

```bash
curl -s -X POST $H/team/publications/$P/withdraw \
  -H "authorization: Bearer $T" -H "content-type: application/json" \
  -d '{"reason":"copyright, request received 2026-12-01"}'
```

`200` → `{"publication":{"id","state":"withdrawn_by_team"},"outcome":"changed|no_change","prior_state","record_id"}`.
Repeating it answers `"outcome":"no_change"`: safe to retry after a network failure.
`reason` is optional, ≤ 500 characters, kept on the record only; the author never sees it.

### Restore: `POST /team/publications/:id/restore`

```bash
curl -s -X POST $H/team/publications/$P/restore -H "authorization: Bearer $T"
```

Back to `published` with the same id, title, content and date, unless the author had withdrawn
it earlier or deleted the plan: then it becomes `withdrawn_by_author`. From any other state:
`no_change`.

### Reports: `GET /team/publications/:id/reports`

```bash
curl -s $H/team/publications/$P/reports -H "authorization: Bearer $T"
```

Lists the reports (oldest first) with reason, comment and reporter display name; never an
email. Reading writes a `read_reports` record.

### Records: `GET /team/moderation/records`

```bash
curl -s "$H/team/moderation/records?publication_id=$P" -H "authorization: Bearer $T"
curl -s "$H/team/moderation/records?cursor=$NEXT_CURSOR" -H "authorization: Bearer $T"
```

Newest first, 100 per page; pass `next_cursor` as `cursor` until it is `null`. Reading records
writes nothing.

## 3. Takedown procedure for rights holders

Requests reach the team through an outside channel (email/contact form), not through the product.

1. Record the date the request was received and who sent it, outside this system.
2. Find the publication id: the `P` in `/gallery/publications/P`, or the report list of a
   reported publication.
3. Read the reports (`/reports`) for context, if any.
4. Withdraw with the reason `copyright, request received YYYY-MM-DD`.
5. Confirm: the response says `withdrawn_by_team` and `/gallery/publications/P` shows
   "plan not available".
6. Answer the rights holder. If it was a mistake or the claim is withdrawn, restore (section 2).

## 4. Reading records

Each record has `id`, `occurred_at` (UTC), `action` (`withdraw`, `restore`, `read_reports`,
`read_records`), `outcome` (`changed`, `no_change`, `refused`), `refusal`, `identity_label`,
`publication_id`, `prior_state`, `resulting_state` and `reason`.

- Records are permanent: the database refuses `UPDATE` and `DELETE` on `moderation_records`.
- Records of a revoked identity stay, with its label.
- When the author deletes their account, `reason` becomes `null`; everything else stays.

### Interpreting refusals (`outcome: "refused"`)

| `refusal` | Meaning | Identity label |
|---|---|---|
| `missing_credential` | no header, malformed, not `grt_…`, or only a session cookie | none |
| `invalid_credential` | unknown or expired token | none |
| `revoked_credential` | token of a revoked identity | none |
| `publication_not_found` | id is not a UUID, no such publication, or a ready-made plan key | the caller's |
| `invalid_input` | e.g. `reason_too_long`, bad `cursor`/`publication_id` | the caller's |

The three credential kinds answer the same `401 {"error":"unauthorized"}` body, so a caller
cannot tell them apart; only the records can. A burst of `invalid_credential` or
`revoked_credential` rows on one publication is worth investigating. No credential value is ever
stored.

## 5. Other answers

`400` malformed JSON (not recorded) · `404 publication_not_found` · `422 {"errors":[…]}` ·
`503 {"error":"unavailable"}` when the database is down (nothing recorded, retry later).

## 6. Operational decision (Q-1)

Who holds team identities, who owns takedown requests and the response time are operational
decisions, not product behaviour. Record them here; they are open until the team fills them in.

| Item | Decision | Decided on |
|---|---|---|
| Owner of takedown requests | _to be decided_ | |
| Target response time | _to be decided_ | |
| Identity holders | _to be decided_ | |

## 7. After deploy

Run the withdraw/restore recipe above against a throwaway publication in production and record it
in [go-live-log.md](go-live-log.md).
