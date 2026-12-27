# Contract: data export, account section (changed)

Extends the existing export file contract (feature that delivered `Fretmonk.DataExport`). Only the
`account` object changes.

```json
{
  "format_version": 1,
  "account": {
    "name": "…",
    "email": "…",
    "photo_url": "…",
    "language": "en-US",
    "theme": "system",
    "session_end_animation": true,
    "sign_in_provider": "google",
    "tier": "pro",
    "created_at": "2026-12-01T10:00:00Z"
  }
}
```

| Field | Type | Values | Rule |
|---|---|---|---|
| `tier` | string | `"free"`, `"pro"` | the stored account tier's stable name, English in both UI languages; `"pro"` for every account in this feature |

- Position: after `sign_in_provider`, before `created_at` (the account object keeps a fixed key order).
- `format_version` stays `1`: one added field is backward compatible (spec clarification).
- Every other field and section is byte-identical to before for the same data and clock (SC-005;
  acceptance scenario US 3.2).
- The value comes from the user row loaded for the export request; nothing in the request selects it.
