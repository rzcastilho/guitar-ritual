# Contract: team channel (outbound HTTPS)

One configured endpoint (`REPORT_CHANNEL_URL`, HTTPS in production) receives each report as one
request. This is the only external interface the feature adds.

## Request

```http
POST <REPORT_CHANNEL_URL>
Content-Type: application/json
Authorization: Bearer <REPORT_CHANNEL_TOKEN>     # only when the token is configured
```

```json
{
  "type": "publication_report",
  "version": 1,
  "report_id": "6f1c7e4a-0d0b-4f5e-9a35-1f0b6b3a2c11",
  "submitted_at": "2026-12-12T14:03:27Z",
  "publication": {
    "id": "0a8b…",
    "title": "Alternate picking, 4 weeks",
    "url": "https://fretmonk.example/gallery/publications/0a8b…"
  },
  "author": { "id": "3c2d…", "name": "Ana" },
  "reason": { "code": "broken_or_malicious_link", "label": "Broken or malicious link" },
  "comment": { "content_type": "text/plain", "text": "The video link goes to a download page." },
  "reporter": { "id": "9e7f…", "name": "Bruno" }
}
```

| Field | Rule |
|---|---|
| `report_id` | Stable across resends; the team deduplicates by it (spec edge case "confirmation lost"). |
| `submitted_at` | `inserted_at` in UTC, ISO 8601, seconds precision, `Z` suffix. |
| `publication.title`, `publication.url`, `author.name` | Snapshot columns as recorded at report time. |
| `publication.id`, `author.id` | Current `publications.id` and `publications.user_id`. |
| `reason.label` | Fixed English label (data-model.md § 4), never translated. |
| `comment.text` | The stored comment, or the string `"none"` when there is no comment. Plain text, JSON-escaped, never markup. |
| `reporter` | `{ "id": null, "name": "deleted account" }` once the reporter was detached. |

Never present: email addresses, the reporter's locale, IP, session data, or any other account
field.

## Response

| Answer | Meaning for the product |
|---|---|
| Any `2xx` within 10 s | Delivered: `forwarded_at` is set; never sent again. Body ignored. |
| Any other status, timeout, TLS or connection error | Not delivered: report stays pending; resent with backoff `min(2^attempt, 600)` s (+ jitter), no attempt limit. |

The endpoint must accept a repeated `report_id` (possible only if a 2xx was lost in transit).
