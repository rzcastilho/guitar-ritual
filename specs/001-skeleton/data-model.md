# Data Model: Navigable skeleton (001-skeleton)

Phase 1 output for [plan.md](./plan.md). This slice stores **no user data** (FR-016). Its "entities" are configuration and records: catalog entries, menu destinations, log entries, backups, and the infrastructure tables that the first migrations create. Decisions referenced as R-xx are in [research.md](./research.md).

## 1. Database (PostgreSQL 18)

| Table | Created by | Purpose in this slice | Notes |
|---|---|---|---|
| `schema_migrations` | Ecto | Migration versions | Compared by restore verification (R-09). |
| `oban_jobs` | `Oban.Migration.up()` migration | Background jobs (none enqueued in this slice) | Sample rows inserted only by `verify_restore.sh --seed-sample` in the local dev database. |
| `oban_peers` | `Oban.Migration.up()` migration | Oban leadership | Unlogged table; excluded from content comparison (always empty after restore). |

Conventions fixed now for later features (R-02): primary keys `binary_id` (UUID), `timestamps(type: :utc_datetime_usec)`, one Ecto context per architecture component (`GuitarRitual.Identity`, `GuitarRitual.Exercises`, …) — none created in this slice.

## 2. Text catalog entry (FR-010)

Not stored in the database; versioned in the repository.

| Field | Server (Gettext) | Client (`assets/js/i18n`) |
|---|---|---|
| key | `msgid`, semantic dotted key, `^[a-z0-9_]+(\.[a-z0-9_]+)+$` | JSON property name, same pattern |
| domain | `default` (screens) or `errors` (error screens/messages) | — (single file per locale) |
| text (singular) | `msgstr` in `priv/gettext/pt_BR/LC_MESSAGES/<domain>.po` | string value in `locales/pt-BR.json` |
| plural forms | `msgid_plural` + `msgstr[0..1]` (`nplurals=2; plural=(n > 1)`) | object keyed by `Intl.PluralRules` category (`one`, `other`) |
| interpolation | `%{name}` | `{name}` |

**Validation rules**
- Every key used in code exists in `default.pot`/`errors.pot` (`mix gettext.extract --check-up-to-date`).
- Every key has a non-empty `pt_BR` translation (ExUnit).
- Every client locale file has the identical key set and plural shapes (Vitest).
- No interface text outside the catalog (catalog-coverage test, R-10). The machine-facing `/health` body (`up`/`down`) is exempt (FR-007).

**Initial key set** (pt-BR text is written in the `.po`/JSON files at implementation, not here — constitution: specs in en-US):

| Key | Used by |
|---|---|
| `app.name` | page title suffix, header brand |
| `layout.skip_to_content` | skip link |
| `menu.label` | `<nav aria-label>` |
| `menu.plan`, `menu.practice`, `menu.exercises` | menu items |
| `page_title.sign_in`, `page_title.terms`, `page_title.privacy`, `page_title.plan`, `page_title.practice`, `page_title.exercises`, `page_title.offline`, `page_title.not_found`, `page_title.server_error` | `<title>` per screen (distinct) |
| `sign_in.heading`, `sign_in.introduction` | sign-in screen (FR-002) |
| `legal.terms_link`, `legal.privacy_link`, `legal.back_to_start` | links (FR-003) |
| `terms.heading`, `terms.provisional_notice`, `terms.body`, `privacy.heading`, `privacy.provisional_notice`, `privacy.body` | placeholder legal pages |
| `placeholder.plan.heading`, `placeholder.practice.heading`, `placeholder.exercises.heading`, `placeholder.coming_soon` | placeholder screens |
| `offline.notice.heading`, `offline.notice.body`, `offline.notice.try_again` | `/offline` page (FR-011) |
| `errors.not_found.heading`, `errors.not_found.body`, `errors.server_error.heading`, `errors.server_error.body`, `errors.back_to_start` | 404/500 and LiveView server-error message (FR-009, FR-017) |
| client: `offline.indicator` | offline indicator banner (FR-018) |
| client: `offline.pending_retry` (plural, `{count}`) | not displayed in this slice; exists to exercise plural + interpolation in client tests until a real plural string arrives |

## 3. Menu destination (FR-004, FR-005)

Compile-time list in `GuitarRitualWeb.Navigation`, ordered.

| id | path | label key | title key | LiveView |
|---|---|---|---|---|
| `:plan` | `/plan` | `menu.plan` | `page_title.plan` | `GuitarRitualWeb.PlanLive` |
| `:practice` | `/practice` | `menu.practice` | `page_title.practice` | `GuitarRitualWeb.PracticeLive` |
| `:exercises` | `/exercises` | `menu.exercises` | `page_title.exercises` | `GuitarRitualWeb.ExercisesLive` |

**Rules**: exactly these three, in this order (US2-1); exactly one is current, the one whose LiveView is mounted (US2-2/3); Gallery and Progress are appended by later waves.

**State**: `current_destination` (socket assign) transitions on live navigation: `plan ⇄ practice ⇄ exercises` (any to any). No persisted state.

## 4. Blocking-error log entry (FR-009)

A log record (not stored in the database), produced by `GuitarRitual.Observability.ErrorReporter`. Full format in [contracts/observability.md](./contracts/observability.md).

| Field | Type | Required | Source |
|---|---|---|---|
| `timestamp` | ISO-8601 UTC | yes | Logger |
| `request_id` | string | yes | `Plug.RequestId` (HTTP) / LiveView correlation id (socket) |
| `route` | string | yes | router path pattern or LiveView module |
| `action` | string | yes | controller action, or `mount` / `handle_params` / `handle_event:<event>` |
| `error_kind` | string | yes | `error` / `exit` / `throw` + exception module |
| `message` | string | yes | exception message |
| `stacktrace` | string | yes | formatted stacktrace |
| `params` | map | yes (may be empty) | request/event params after filtering |
| `user_id` | UUID or null | yes | always `null` in this slice |

**Forbidden content**: name, email, photo, IP address, cookies, session, authorization headers, any header. Enforced by allow-list construction and tested by capture.

## 5. Backup artifact and restore record (FR-008)

| Item | Shape |
|---|---|
| Backup file | `backups/<database>-<YYYYMMDDTHHMMSSZ>.dump`, `pg_dump --format=custom`, whole database; `backups/` is git-ignored; newest `BACKUP_RETAIN` (≥ 7) kept. |
| Restore record | One row appended to `docs/operations/restore-log.md`: date (UTC), source database, dump file size, tables compared, row totals, outcome (`OK`/`FAILED`), operator (`automation` or name). |
| Go-live record | `docs/operations/go-live-log.md`: public address, date, health answered `up`, sign-in opened over HTTPS, backup mechanism enabled — filled by a person at go-live, outside this feature. |
| Performance record | `docs/operations/performance-log.md`: date, build (git sha), per-screen time-to-usable in ms, pass/fail vs. 2000 ms (SC-009). |
