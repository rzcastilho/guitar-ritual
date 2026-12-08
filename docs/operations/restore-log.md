# Restore log

One row per restore verification (`scripts/db/verify_restore.sh --record`). A backup
only counts once a restore from it has been verified (FR-008, SC-006).

| Date (UTC) | Source database | Dump size (bytes) | Tables compared | Rows | Outcome | Operator |
|---|---|---|---|---|---|---|
| 2026-12-07 | guitar_ritual_dev | 8961 | 2 | 11 | OK | automation |
