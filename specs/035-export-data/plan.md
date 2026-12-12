# Implementation Plan: Export my data

**Branch**: `feature/035-export-data` | **Date**: 2026-12-12 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/035-export-data/spec.md`

## Summary

A signed-in user opens the account menu and chooses "Export my data". On the new
`/account/export` screen they press one button and download `fretmonk-data-YYYY-MM-DD.json`.
The file is one indented JSON document with their account, every exercise they own and its
material, every plan with blocks and notes, the tempo log (deleted entries excluded) and the
completed sessions. It contains no recordings, no internal records and no other user's data.
This is the user's LGPD right to a copy of their data.

Approach (see [research.md](research.md)):

- **Delivery (R-01, R-02):** an authenticated `POST /account/export`. It takes the session and
  a CSRF token and reads no identifier. A small TypeScript hook (`DataExport`) intercepts the
  screen's real form, fetches the response and saves it as a Blob download. Nothing is stored,
  emailed or linked (FR-021). Signed-out requests get `401`, and the hook then sends the user
  to sign in.
- **Builder (R-03 to R-07):** a new pure context, `Fretmonk.DataExport`. It runs five
  user-scoped queries in one read-only, repeatable-read transaction and builds ordered maps
  (`Jason.OrderedObject`), which are encoded with `Jason` `pretty: true`. Coded values are
  English codes, text is verbatim, and timestamps are ISO 8601 UTC.
- **Screen (R-08, R-10):** a LiveView in the existing `:frame` live_session. All texts are
  server-rendered with gettext. The hook owns only the state attributes (idle, busy, failed,
  offline), which `JS.ignore_attributes` protects, so the texts still follow a language
  switch.
- **Tests (R-09, R-12):** ExUnit for the builder, the controller and the LiveView. Vitest for
  the hook. Playwright for US1–US4 with a fail-next/delay-next seam. The route is added to
  the screen registry and the conformance audit.

**Assumptions recorded (headless plan):**

- **Delivery is fetch + Blob, not LiveView push.** Rejected: pushing megabytes of JSON over
  the LiveView socket (SC-003 volumes), a reusable `GET` link (FR-003/FR-021), and an Oban job
  with a stored file (FR-021, Principle VI).
- **Origin author is exported as shown.** The stored code `"team"` is written as the catalog
  text "Fretmonk team" / "Time Fretmonk" in the account language. Rejected: the raw code,
  because it is not "as shown in the product" (R-05).
- **Video address is the full watch URL** built from the stored video id. Rejected: the bare
  id, which is not a usable address (R-06).
- **Session `plan_name` is `null` when the plan was deleted.** Sessions keep only a nilified
  `plan_id` and store no plan name, so the name cannot be recovered. Rejected: adding a
  stored name column, which is out of scope and would need a backfill that cannot be done.
- **Ids of the user's own exercises and plans are included** so blocks and tempo entries can
  reference exercises (FR-007). Ids of templates and of other users are never written.
- **Back link goes to `/plan`.** The screen has no parent screen. The Plan screen is the
  signed-in home. Rejected: no back link, because 02 § 6.4 and the conformance audit expect
  one above the `h1` on secondary screens.

## Technical Context

**Language/Version**: Elixir 1.20 / Erlang OTP 28 (mise.toml: erlang 28.5.0.9, elixir 1.20.5-otp-28); TypeScript ~5.9 on Node 24.23.0 (mise.toml)

**Primary Dependencies**: Phoenix 1.8.17, Phoenix LiveView 1.2.16 (`JS.ignore_attributes`), Ecto SQL 3.13 / Postgrex 0.23, Jason 1.4.5 (`OrderedObject`, `pretty: true`), Gettext 1.x. Oban 2.24 exists, but this feature does not use it (synchronous by design, R-01). No new dependency.

**Storage**: PostgreSQL 18 as the Docker Compose service `db` (`compose.yaml`, localhost:5432, `pg_isready` healthcheck, `docker compose up --wait`); psql, pg_dump and pg_restore run through `docker compose exec db`. Read-only for this feature: no migration, no new table. The generated file is never persisted.

**Testing**: ExUnit (`DataCase`, `ConnCase`, `Phoenix.LiveViewTest` + `LazyHTML`), Vitest 3 + happy-dom (`assets/test`), Playwright 1.65.2 (`@playwright/test` pinned to the image's version) against the e2e production build, with downloads captured through `page.waitForEvent("download")`. `mix precommit`.

**Target Platform**: One Phoenix node (Linux) + managed PostgreSQL; evergreen desktop and mobile browsers from 320 to 1920 points wide. Toolchain through mise; local services through Docker Compose.

**Project Type**: Web application (Phoenix monolith: LiveView screens + TypeScript hooks).

**Performance Goals**: Export for 500 exercises and 5 years of history (about 1,800 sessions and thousands of tempo entries) is ready in under 30 s (SC-003). The expected time is under 2 s with five queries and two preloads. Opening the screen runs no export query.

**Constraints**: No stored file, no link, no email (FR-021). No identifier in the request (FR-011). Read-only transaction (FR-017). No hard-coded text (Principle V). WCAG 2.x AA. No horizontal overflow at 320. Exactly one accent-filled control.

**Scale/Scope**: Up to 1,000 users and 100 concurrent, with exports rare (once per user on demand). 1 new route pair (LiveView `GET` + controller `POST`), 1 context module, 1 controller, 1 LiveView, 1 hook, about 22 catalog keys per language, and 1 account-menu entry.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- [x] **I. Practice never stalls** — The export is a separate screen outside the practice session. It touches no practice code or offline queue. The failure message is plain words with a retry and no error codes (FR-013), and offline is stated with what to do (R-08).
- [x] **II. Server owns durable data; timing/audio on device** — The document is built on the server from the source of truth. Every query is scoped by `scope.user.id` from the session, and the request accepts no identifier (R-02, R-03). There is no timing or audio path.
- [x] **III. Timing and audio accuracy** — N/A: the feature does not touch the metronome, timer, tuner, recorder or clip timing. It adds no client code to the session engine.
- [x] **IV. Privacy and untrusted content** — Recordings are on the device only and are never on the server, so they cannot be exported (FR-009). Other users' data is excluded by query scope and by ownership tests (FR-016). `provider_uid`, tokens, the change journal and usage events are never read (data-model § 2.6). The file is never logged or stored. The email appears only in the owner's own file. User text is written as data in JSON and is never rendered as HTML.
- [x] **V. Accessible and bilingual by construction** — Every string is in gettext (pt-BR + en) and the parity test enforces both. Busy and done are announced politely and failure with `role="alert"`. There are 44-point targets, visible focus, and a reduced-motion spinner fallback. Notices pair an icon with text. The single-column layout works from 320 to 1920 (contracts/ui-export-screen.md § 5).
- [x] **VI. Agnostic specs, decisions in the plan** — `spec.md` stays technology-free, and every choice is here and in research.md. It is the simplest solution at the target scale: synchronous, in-memory, no job, no storage, no new dependency (R-01, R-03).
- [x] **VII. Autonomous development** — Everything is automatable (ExUnit, Vitest, Playwright with download capture and fail/delay seams). The 1440/320 comparison with the recorded composition is listed under "Pre-merge manual verification" in `tasks.md`, not as a checkbox task.
- [x] **VIII. Design system conformance** — The screen is built from documented components only (button, card, page header, back link, notices, saving ring), uses `--fm-*` tokens, and has one accent fill. It has no picture, so its composition and registry row (provisional "Deviations recorded" status, no picture) are added to `06-screens.md` § 2 and § 8 in the same PR; the operator confirms the status by the 1440/320 comparison during pre-merge manual verification. The account-menu entry follows 02 § 6.3 ("actions as full-width outline buttons"), and 02 § 6.3 is updated to list it. The feature formats no durations, tempos or media times on screen (rule 3 is not triggered), and it adds no new component variant (rule 4).
- [x] **Technology stack** — Elixir/Phoenix context + controller, a LiveView for the account screen (stack row "CRUD screens … account menu"), a TypeScript hook, PostgreSQL, and Gettext. Oban is not needed, because the export is synchronous. No deviation.
- [x] **Repository language** — All artifacts are in en-US. Portuguese appears only as catalog values and in example data.
- [x] **Screens named (workflow rule)** — Export screen `/account/export`: no picture in `docs/system-design/screens/`. Its composition is recorded in `06-screens.md` § 8 by this feature. It builds from `02-components.md` § 1, § 5, § 6.3, § 6.4, § 7, § 8 and `04-patterns.md` § 1.1, § 2, § 3.1, § 3.2, § 4, § 5. `03-domain-components.md` does not apply because no domain component is used. Account menu: no picture; 02 § 6.3 is updated.
- [x] **Route registry/audit task (workflow rule)** — `tasks.md` must carry a task that adds `/account/export` to the `06-screens.md` registry (checked by `test/fretmonk_web/screen_registry_test.exs`), to `e2e/support/screens.ts` and to the runtime conformance audit in `e2e/support/conformance.ts`. `POST /account/export` and the `/__test__` seams are not page routes.

**Post-design re-check (after Phase 1):** all gates still pass. The design adds one read-only
context, one controller with a dedicated pipeline, one LiveView, one hook and two test
seams. It needs no migration and no new dependency. No violations, so Complexity Tracking
lists only design choices.

## Project Structure

### Documentation (this feature)

```text
specs/035-export-data/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01 … R-12
├── data-model.md        # Phase 1: source tables → export sections, exclusions, invariants
├── quickstart.md        # Phase 1: validation guide
├── contracts/
│   ├── export-file.md       # JSON format_version 1: key order, types, nullability, never-present list
│   ├── http-export.md       # GET /account/export (LiveView), POST /account/export, test seams
│   └── ui-export-screen.md  # account-menu entry, DOM ids, hook state machine, catalog keys
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks; not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── data_export.ex                         # NEW Fretmonk.DataExport: build/2, encode/1, filename/1
└── exercises/fault_injection.ex           # :data_export key used via fail_next!/maybe_fail!/delay (no API change)
lib/fretmonk_web/
├── router.ex                              # :export_download pipeline; live "/account/export"; post "/account/export"; /__test__ seams
├── controllers/data_export_controller.ex  # NEW create/2: 200 attachment | 401 | 500
├── controllers/test_support_controller.ex # fail_next_export/2, delay_next_export/2
├── live/data_export_live.ex               # NEW DataExportLive (page header, cards, form with DataExport hook)
└── components/account_menu.ex             # #account-export-link entry
priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po, priv/gettext/default.pot   # account.export.* keys
assets/js/
├── data_export.ts                         # NEW DataExport hook (state machine, fetch, Blob download)
└── app.ts                                 # register the hook
assets/css/app.css                         # export screen styles (tokens only), if not covered by existing classes
assets/test/data_export.test.ts            # NEW Vitest
test/fretmonk/data_export_test.exs         # NEW
test/fretmonk_web/controllers/data_export_controller_test.exs  # NEW
test/fretmonk_web/live/data_export_live_test.exs               # NEW
test/support/                              # fixtures: extend exercises/accounts fixtures for tempo entries and sessions if missing
e2e/tests/data-export.spec.ts              # NEW US1–US4, layout 320/1440
e2e/support/screens.ts, e2e/support/conformance.ts   # add /account/export
docs/system-design/06-screens.md           # registry row + § 8 composition
docs/system-design/02-components.md        # § 6.3 lists the "Export my data" action
```

**Structure Decision**: This is the existing Phoenix monolith, with no new top-level
directory. Domain logic goes in `lib/fretmonk/` as a new `Fretmonk.DataExport` context that
reads the Accounts, Exercises, Plans, Practice and Templates tables. The web layer is in
`lib/fretmonk_web/` (router, `controllers/`, `live/`, `components/account_menu.ex`). The
client hook is in `assets/js/` with Vitest in `assets/test/`. Browser tests are in
`e2e/tests/` with helpers in `e2e/support/`. Catalogs are in `priv/gettext/` and design
records in `docs/system-design/`. All of these directories exist today.

## Phase 0 / Phase 1 outputs

- [research.md](research.md) resolves every unknown. The Technical Context has no "NEEDS
  CLARIFICATION" left.
- [data-model.md](data-model.md), [contracts/](contracts/) (3 files) and
  [quickstart.md](quickstart.md) are produced.
- The agent context file was not changed, because `AGENTS.md` holds project rules, not
  per-feature context.

## Complexity Tracking

No constitution violations. The table records the non-obvious design choices so reviewers
and the `analyze` gate can check them.

| Choice | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Client hook with `fetch` + Blob instead of a plain form post | FR-013 (retry on the same screen), FR-014 (busy state, ignore repeats, offline state). The hook also handles the 401 → sign-in path. | A native form post navigates away on failure and cannot show busy or offline states. It is kept only as the no-JS fallback. |
| Dedicated `:export_download` pipeline answering `401` | `fetch` would silently follow a `302` to the sign-in page and look like a corrupt download. | Reusing `:practice_json` would work, but it ties an account feature to the practice outbox's documented contract. |
| `JS.ignore_attributes` on hook-owned state attributes | Texts must re-render on a language switch (rejoin, 034 R-05), while the busy/failed/offline state must survive patches. | `phx-update="ignore"` would freeze the texts in the previous language. |
| Read-only, repeatable-read transaction | Gives a consistent snapshot across five queries and guarantees FR-017 at the database level. | Separate auto-commit reads could export a block whose exercise was just deleted in between. The cost is one `BEGIN … READ ONLY`. |
