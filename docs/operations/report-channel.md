# Report channel runbook

Every publication report is stored first and then forwarded once to the team through one
configured HTTPS endpoint (specs/039-report-publication/contracts/team-channel.md).

## Configuration

| Variable | Required | Meaning |
|---|---|---|
| `REPORT_CHANNEL_URL` | yes, in production | HTTPS endpoint that receives each report as a JSON `POST`. |
| `REPORT_CHANNEL_TOKEN` | no | When set, sent as `Authorization: Bearer <token>`. |
| `REPORT_CHANNEL_SIMULATE` | dev only | `fail` makes the simulated channel fail; otherwise it logs `report_forwarded`. |

Without `REPORT_CHANNEL_URL` the app still boots and stores reports, and logs
`report_channel_missing` (error level, `alert: true`) at start. Reports then stay pending and are
delivered once the URL is set and the app restarted.

## Delivery

- A 2xx answer within 10 s marks the report forwarded; it is never sent again.
- Anything else (status, timeout, TLS or connection error) leaves it pending and it is retried
  with backoff `min(2^attempt, 600)` s plus jitter, with no practical attempt limit.
- The endpoint must accept a repeated `report_id`; the team deduplicates by it.
- A job that is discarded or pruned is re-created by the per-minute sweep.

## Backlog alert

Every minute the app counts pending reports. When 10 or more are pending, or the oldest is older
than 1 hour, it logs one error tagged `report_backlog` (`alert: true`, metadata `count` and
`oldest_age_seconds` only). No second alert is emitted until both values have dropped below the
thresholds. Route logs with `alert: true` to the on-call channel, independent of the report
channel itself.

## Decisions to record before release

- Owner of the report inbox and the expected response time: **operations decision, not yet made**.
- Release gate for wave 006: point `REPORT_CHANNEL_URL` at the real endpoint, submit a report and
  confirm the payload arrives and `forwarded_at` is set.
