---

description: "Task list for Navigable skeleton (001-skeleton)"
---

# Tasks: Navigable skeleton

**Input**: Design documents from `/specs/001-skeleton/`

**Prerequisites**: plan.md, spec.md, research.md (R-01…R-18), data-model.md, contracts/ (http-routes, ui-screens, observability, client-catalog, operations-cli), quickstart.md

**Tests**: INCLUDED. The plan maps every acceptance scenario and success criterion to an ExUnit, Vitest or Playwright check (plan.md traceability table, research R-17) and the constitution requires automated tests for server logic. Within each story, write the test tasks first and see them fail before implementing.

**Organization**: Tasks are grouped by user story. Paths are repository-root relative (the root becomes the Mix project, plan.md "Structure Decision"). Run Elixir/Node commands through `mise exec --`. PostgreSQL runs only in compose service `db` (`docker compose up -d --wait db`).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1…US6 as in spec.md
- Text shown to users is never written in English in code: every string is a catalog key (data-model.md § 2); pt-BR texts go only in `.po` / `pt-BR.json`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Project initialization and tooling

- [X] T001 Create `compose.yaml` with service `db` (`postgres:18`, `postgres`/`postgres`, `5432:5432`, volume at `/var/lib/postgresql`, `pg_isready` healthcheck interval 2 s retries 30) and service `db_restore` (profile `restore`, no volume, `5433:5432`) per R-03
- [X] T002 Generate the Phoenix app at the repository root with `mix phx.new . --app guitar_ritual --module GuitarRitual --database postgres --no-mailer --no-dashboard --binary-id`, keeping existing `mise.toml`, `.autonomous.toml`, `.specify/`, `specs/`; then remove daisyUI, `dns_cluster` and Swoosh leftovers per R-02 (`mix.exs`, `mix.lock`, `.formatter.exs`, `.gitignore`, `config/`, `lib/`, `assets/`)
- [X] T003 Declare dependency constraints in `mix.exs` per R-01 (phoenix ~> 1.8, phoenix_live_view ~> 1.1, ecto_sql ~> 3.13, bandit, gettext, oban ~> 2.20, lazy_html test-only, esbuild, tailwind) and add the `assets.setup`/`assets.build`/`assets.deploy`/`setup` aliases including a TypeScript esbuild profile; lock in `mix.lock`
- [X] T004 [P] Set up client tooling in `assets/package.json`, `assets/tsconfig.json`, `assets/vitest.config.ts` (typescript ~5.9, vitest ^3, happy-dom, `typecheck` and `test` scripts); lock in `assets/package-lock.json`
- [X] T005 [P] Set up browser-test package in `e2e/package.json`, `e2e/playwright.config.ts` (`@playwright/test` exactly `1.65.2`, `@axe-core/playwright`, Chromium with `--ignore-certificate-errors` + `ignoreHTTPSErrors`, `webServer` = `scripts/e2e/start_prod.sh`, readiness `https://localhost:4443/health`); lock in `e2e/package-lock.json`
- [X] T006 [P] Extend `.gitignore` for `backups/`, `tmp/e2e-cert/`, `e2e/results/`, `.env*`, `_build/`, `deps/`, `node_modules/`, `priv/static/assets/`

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Core infrastructure every story depends on (application shell, catalog mechanism, visual tokens, layouts, test support)

**⚠️ CRITICAL**: No user story work can begin until this phase is complete

- [X] T007 Configure `config/config.exs`, `config/dev.exs`, `config/test.exs` (database `guitar_ritual_dev` / `guitar_ritual_test` on compose `db`, Oban `testing: :manual`, `:force_ssl` nil, `:health_checker` default) and `config/prod.exs`
- [X] T008 Create `lib/guitar_ritual/repo.ex`, `lib/guitar_ritual/application.ex` (supervise Repo, Oban with `queues: [default: 10]` + `Oban.Plugins.Pruner`, Endpoint, Telemetry) and `lib/guitar_ritual/release.ex` (`migrate/0`) per R-16, R-14
- [X] T009 Add Oban migration `priv/repo/migrations/<ts>_add_oban.exs` using `Oban.Migration.up()` creating `oban_jobs` and `oban_peers` (data-model.md § 1; `binary_id` and `utc_datetime_usec` conventions)
- [X] T010 Create `lib/guitar_ritual_web/gettext.ex` (backend, `default_locale: "pt_BR"`, `locales: ~w(pt_BR)`) and the catalog files `priv/gettext/default.pot`, `priv/gettext/errors.pot`, `priv/gettext/pt_BR/LC_MESSAGES/default.po`, `priv/gettext/pt_BR/LC_MESSAGES/errors.po` with header `Plural-Forms: nplurals=2; plural=(n > 1);` and every server key of data-model.md § 2 (each msgid must match `Text catalog entry.key` pattern; pt-BR msgstr non-empty; domains per `Text catalog entry.domain`) per R-10
- [X] T011 Create `lib/guitar_ritual_web/endpoint.ex` (static paths incl. `sw.js`, session cookie `secure` in prod, `Plug.RequestId`, `check_origin` from `PHX_HOST`) and `lib/guitar_ritual_web/telemetry.ex`; configure `render_errors: [formats: [html: GuitarRitualWeb.ErrorHTML, text: GuitarRitualWeb.ErrorText], layout: false]`
- [X] T012 Create `lib/guitar_ritual_web/router.ex` skeleton with `:browser` pipeline, `:health` pipeline (no session/CSRF, `accepts ["text"]`) and an empty `live_session :frame`; routes are added by the story tasks
- [X] T013 [P] Write design tokens and base styles in `assets/css/app.css` per R-12: light-theme CSS variables (text `#1a1a1a`/`#fff`, muted `#4a4a4a`, accent `#0b5cad`, offline banner `#1a1a1a` on `#fff4cc`), 16 px base font, `:focus-visible` 3 px outline offset 2 px, `min-height/min-width: 44px` on links and buttons, `overflow-wrap: anywhere`, `max-width` containers with `padding-inline: 1rem`, visually-hidden skip link visible on focus, and the `prefers-reduced-motion: reduce` block
- [X] T014 Create `lib/guitar_ritual_web/components/layouts/root.html.heex` and `lib/guitar_ritual_web/components/layouts.ex` with `<html lang="pt-BR">` derived from the Gettext locale, catalog `<title>` as `<page title key> · app.name`, skip link as first focusable element (`href="#main"`, `layout.skip_to_content`), `<div id="offline-indicator" role="status" aria-live="polite" hidden>`, and layouts `public/1` and `frame/1` (header with `app.name`, `<nav aria-label>` from `menu.label`, `<main id="main" tabindex="-1">`) per contracts/ui-screens.md; define `lib/guitar_ritual_web/components/core_components.ex` and `lib/guitar_ritual_web/guitar_ritual_web.ex` helper imports
- [X] T015 [P] Create client catalog `assets/js/i18n/catalog.ts` (`currentLocale`, `t`, `tn` with `Intl.PluralRules`, `{name}` interpolation, fallback to `pt-BR`, unknown key returns the key) and `assets/js/i18n/locales/pt-BR.json` with `offline.indicator` and plural `offline.pending_retry` (`one`/`other`, `{count}`) per contracts/client-catalog.md and data-model.md § 2 (`Text catalog entry.key`, `.text` (singular), `.plural forms` keyed `one`/`other`, `.interpolation` `{name}`)
- [X] T016 [P] Create ExUnit support `test/support/conn_case.ex`, `test/support/data_case.ex` and `test/test_helper.exs` (sandbox, Oban manual mode)

**Checkpoint**: `mix compile --warnings-as-errors` passes against compose `db`; app boots; foundation ready.

---

## Phase 3: User Story 1 - Open the product and read what it is (Priority: P1) 🎯 MVP

**Goal**: Public sign-in screen with introduction, terms and privacy links, all served only over HTTPS (redirect + HSTS), with a production container image.

**Independent Test**: Open the address at 320/768/1920 px, read the introduction, open terms and privacy; request over plain HTTP and get 301 to the same HTTPS path.

### Tests for User Story 1 ⚠️ (write first, ensure they fail)

- [X] T017 [P] [US1] ConnTest for `/`, `/terms`, `/privacy`: status 200, `lang="pt-BR"`, sign-in has `h1`, introduction, terms link then privacy link in that order, and **no** `button`, `form` or link to `/plan` (FR-002, FR-003, FR-016); terms/privacy have title, provisional notice, back link, distinct `<title>` in `test/guitar_ritual_web/controllers/page_controller_test.exs`
- [X] T018 [P] [US1] Plug test for ForceSSL with production options in `test/guitar_ritual_web/plugs/force_ssl_test.exs`: plain-HTTP GET/HEAD → 301 to `https://<PHX_HOST><same path+query>` with no page body; HTTPS response carries `strict-transport-security: max-age=31536000`; `X-Forwarded-Proto: https` honoured only when `TRUST_FORWARDED_PROTO=true`, ignored otherwise; non-GET → 307 (R-06)
- [X] T019 [P] [US1] Playwright spec `e2e/tests/sign-in.spec.ts` (intro, links open pages, 30-second journey SC-001) and `e2e/tests/transport.spec.ts` (`http://localhost:4080/<path>` → 301 to HTTPS for `/`, `/terms`, `/privacy`, `/health`, `/plan`; HSTS header on HTTPS)

### Implementation for User Story 1

- [X] T020 [US1] Implement `lib/guitar_ritual_web/plugs/force_ssl.ex` (runtime wrapper over `Plug.SSL`, options read from `config :guitar_ritual, :force_ssl`; `hsts: true`; `rewrite_on: [:x_forwarded_proto]` only when trusted; `host:` from `PHX_HOST`) and place it first in `lib/guitar_ritual_web/endpoint.ex` before `Plug.Static` (R-06)
- [X] T021 [US1] Implement `config/runtime.exs` per R-15 and R-06: `DATABASE_URL`, `SECRET_KEY_BASE`, `PHX_HOST` (required), `PORT`, `POOL_SIZE`, `DATABASE_SSL`, `TRUST_FORWARDED_PROTO`, `TLS_CERT_PATH`/`TLS_KEY_PATH`/`HTTPS_PORT` (in-app TLS listener plus redirect-only HTTP listener), `:force_ssl` options for prod, `secure: true` session cookie
- [X] T022 [US1] Create `lib/guitar_ritual_web/controllers/page_controller.ex` and templates `lib/guitar_ritual_web/controllers/page_html.ex` + `page_html/sign_in.html.heex`, `terms.html.heex`, `privacy.html.heex` using the `public` layout and catalog keys only; add routes `/`, `/terms`, `/privacy` to `lib/guitar_ritual_web/router.ex`; add the matching `.pot`/`.po` entries (`sign_in.*`, `legal.*`, `terms.*`, `privacy.*`, `page_title.sign_in|terms|privacy`) in `priv/gettext/` files from T010
- [X] T023 [P] [US1] Create `Dockerfile` (multi-stage: hexpm build image from `mise.toml` versions → `mix deps.get --only prod`, `mix assets.deploy`, `mix release`; runtime `debian:<codename>-slim` with `libstdc++6 openssl libncurses6 locales ca-certificates`, non-root user, `ENTRYPOINT ["/app/bin/server"]`), `.dockerignore`, and release overlays `rel/overlays/bin/server`, `rel/overlays/bin/migrate` (R-14)
- [X] T024 [US1] Create `scripts/release/build_image.sh [tag]` per contracts/operations-cli.md (reads versions from `mise.toml`, `ELIXIR_IMAGE` override, last line `IMAGE OK guitar-ritual:<tag>`)
- [X] T025 [US1] Create `scripts/e2e/start_prod.sh` (build `MIX_ENV=prod` release with digested assets, create/migrate `guitar_ritual_e2e` in compose `db`, self-signed cert in `tmp/e2e-cert/`, HTTPS 4443 + redirecting HTTP 4080, ready when `/health` returns `up`) per contracts/operations-cli.md
- [X] T026 [P] [US1] Write `docs/operations/production-config.md` listing every environment variable of R-15 (no secrets) with defaults and which are required

**Checkpoint**: US1 verified by T017–T019; the sign-in screen works end to end over HTTPS — this is the MVP.

---

## Phase 4: User Story 2 - Navigate the frame of the internal screens (Priority: P2)

**Goal**: Frame with main menu (Plan, Practice, Exercises), each a LiveView placeholder, current destination highlighted.

**Independent Test**: Open `/plan`, activate each menu item; placeholder appears and only the current item has `aria-current="page"`.

### Tests for User Story 2 ⚠️

- [X] T027 [P] [US2] LiveViewTest in `test/guitar_ritual_web/live/frame_test.exs`: exactly three menu links in order plan/practice/exercises (US2-1); mounting each view sets `aria-current="page"` on that link only; live navigation between destinations moves it (US2-2, US2-3); skip link is first focusable; `<title>` distinct per destination; no account menu
- [X] T028 [P] [US2] ExUnit unit test for `GuitarRitualWeb.Navigation` in `test/guitar_ritual_web/navigation_test.exs`: list equals `[:plan, :practice, :exercises]` with paths and label/title keys per data-model.md § 3 (`Menu destination.id`, `.path`, `.label key`, `.title key`)
- [X] T029 [P] [US2] Playwright spec `e2e/tests/frame.spec.ts`: click through three destinations, highlight moves, current item has non-color cue (computed font-weight and underline bar differ from non-current), menu visible and not collapsed at 320/768/1920

### Implementation for User Story 2

- [X] T030 [US2] Implement `lib/guitar_ritual_web/navigation.ex` as the compile-time ordered destination list defined by data-model.md § 3 (`Menu destination.id`, `.path`, `.label key`, `.title key`, `.LiveView`) per R-05
- [X] T031 [US2] Implement `lib/guitar_ritual_web/live/frame_hooks.ex` (`on_mount` assigning `:current_destination` from `socket.view`; `page_title` from the title key; also generates the LiveView correlation id stored in the socket for US5)
- [X] T032 [P] [US2] Create `lib/guitar_ritual_web/live/plan_live.ex`, `practice_live.ex`, `exercises_live.ex` (placeholder `h1` `placeholder.<id>.heading` + `placeholder.coming_soon`; Practice root element reserved for the future engine hook with `phx-update="ignore"` per plan Constitution Check II)
- [X] T033 [US2] Finish `Layouts.frame/1` in `lib/guitar_ritual_web/components/layouts.ex`: `<nav aria-label>` + `<ul>` built from `Navigation.destinations/0`, `<.link navigate>` items, `aria-current="page"` on the current one, heavier weight + 3 px underline bar for current (add classes in `assets/css/app.css`), items wrap with `flex-wrap`, no collapse at any width; register `/plan`, `/practice`, `/exercises` in `live_session :frame` in `lib/guitar_ritual_web/router.ex`; add keys `menu.*`, `placeholder.*`, `page_title.plan|practice|exercises` to the `.pot`/`.po` files

**Checkpoint**: US1 and US2 both work independently.

---

## Phase 5: User Story 3 - Keyboard-only and accessible use (Priority: P2)

**Goal**: Every screen meets the baseline accessibility rules (keyboard, focus, contrast, 44 px targets, widths, +40 % text, reduced motion).

**Independent Test**: Tab through sign-in and frame; run axe, target-size, width and reduced-motion checks on every screen.

### Tests for User Story 3 ⚠️

- [X] T034 [P] [US3] Playwright helpers in `e2e/support/layout.ts` (no horizontal scroll, no overlapping boxes, no clipped text), `e2e/support/targets.ts` (every interactive box ≥ 44×44), `e2e/support/expansion.ts` (lengthen every text node by 40 %) and a `SCREENS` list (`/`, `/terms`, `/privacy`, `/plan`, `/practice`, `/exercises`, `/offline`, unknown path) in `e2e/support/screens.ts`
- [X] T035 [P] [US3] Playwright `e2e/tests/keyboard.spec.ts`: Tab order on sign-in reaches terms then privacy with visible focus ring (outline ≥ 3 px) and Enter activates; on the frame the skip link is first, then every menu item reachable and activatable with accessible names
- [X] T036 [P] [US3] Playwright `e2e/tests/a11y.spec.ts`: `@axe-core/playwright` tags `wcag2a wcag2aa wcag21a wcag21aa` on every screen in `SCREENS` returns no violations (contrast, names, landmarks, one `h1`, distinct titles); and `e2e/tests/layout.spec.ts`: widths 320/768/1920 plus +40 % expansion on every screen, targets ≥ 44×44 (FR-013, FR-015, SC-002, SC-004)
- [X] T037 [P] [US3] Playwright `e2e/tests/motion.spec.ts`: with `emulateMedia({ reducedMotion: 'reduce' })` every computed animation/transition duration ≤ 0.01 ms on every screen and no `topbar` element is animated

### Implementation for User Story 3

- [X] T038 [US3] Audit and fix `assets/css/app.css`, `lib/guitar_ritual_web/components/layouts.ex` and page templates until T035–T037 pass (provisional notice in `terms`/`privacy` distinguished by bordered box + text, not color alone; no state by color alone; no fixed heights)
- [X] T039 [US3] Create `assets/js/app.ts` entry (LiveSocket with `phoenix` and `phoenix_live_view`, CSRF token, `topbar` started only when `matchMedia('(prefers-reduced-motion: reduce)')` is false) and point the esbuild profile at it in `config/config.exs`; remove generator client-error flashes in favor of the single offline indicator

**Checkpoint**: US1–US3 satisfy FR-012–FR-015, SC-002–SC-004.

---

## Phase 6: User Story 4 - Clear message when offline (Priority: P3)

**Goal**: After one visit, opening any address offline shows the catalog-driven offline notice; a live indicator appears when the connection drops.

**Independent Test**: Visit once, `context.setOffline(true)`, reload → notice; drop the connection on a loaded page → indicator announced, content intact; restore → indicator gone.

### Tests for User Story 4 ⚠️

- [X] T040 [P] [US4] Vitest `assets/test/sw.test.ts`: install caches exactly `GET /offline` in `gr-offline-v<N>`; activate deletes other caches; fetch handler intercepts only `request.mode === "navigate"`, network first, falls back to cached `/offline`; non-navigation requests untouched (mocked `caches`/`fetch`)
- [X] T041 [P] [US4] Vitest `assets/test/offline_indicator.test.ts`: `offline` event shows `t("offline.indicator")` and removes `hidden`; `online` empties and hides; existing DOM content unchanged
- [X] T042 [P] [US4] ConnTest in `test/guitar_ritual_web/controllers/offline_test.exs`: `GET /offline` 200, `x-robots-tag: noindex`, self-contained (no `<script>`, no external URLs), `h1`, body, try-again link `href=""`, distinct title
- [X] T043 [P] [US4] Playwright `e2e/tests/offline.spec.ts`: visit once → wait for SW active → `setOffline(true)` → reload `/`, `/plan`, `/terms` each show the notice (SC-008); on a loaded page `setOffline(true)` shows the indicator with `role="status"`, content still readable, `setOffline(false)` hides it (US4-2). Header comment records the HTTP-localhost fallback from plan.md if Chromium refuses the self-signed SW

### Implementation for User Story 4

- [X] T044 [US4] Add `/offline` route, `offline` action in `lib/guitar_ritual_web/controllers/page_controller.ex` and self-contained template `lib/guitar_ritual_web/controllers/page_html/offline.html.heex` (inline critical CSS, no JS, `lang="pt-BR"`, `x-robots-tag: noindex`); keys `offline.notice.*`, `page_title.offline` in `.pot`/`.po`
- [X] T045 [P] [US4] Implement `assets/js/sw.ts` per R-13 and add an esbuild profile emitting undigested `priv/static/sw.js` in `config/config.exs`; ensure `sw.js` is in `GuitarRitualWeb.static_paths/0` and served with `cache-control: no-cache`
- [X] T046 [P] [US4] Implement `assets/js/offline_indicator.ts` (window `offline`/`online` events and LiveSocket transport error/reconnect; text via `t("offline.indicator")`) and register both it and the service worker (scope `/`) from `assets/js/app.ts`

**Checkpoint**: US4 independently verifiable; offline notice appears after one visit.

---

## Phase 7: User Story 5 - Team can verify the product is healthy and recoverable (Priority: P3)

**Goal**: Health check with DB budget, allow-listed blocking-error log, 404/500 screens, backups with a tested restore, go-live runbook and record.

**Independent Test**: Query `/health` (up, then down with DB stopped in < 5 s); trigger a blocking error and inspect the log; run `scripts/db/verify_restore.sh --seed-sample --record`.

### Tests for User Story 5 ⚠️

- [X] T047 [P] [US5] ExUnit `test/guitar_ritual/health_test.exs` and `test/guitar_ritual_web/controllers/health_controller_test.exs`: `up`/200, injected failing checker → `down`/503, injected slow checker answered in < 5 s via 3 s budget, body exactly `up`/`down`, `cache-control: no-store`, `content-type: text/plain`, HEAD has no body (contracts/observability.md)
- [X] T048 [P] [US5] ExUnit `test/guitar_ritual/observability/error_reporter_test.exs` with `CaptureLog`: a raising HTTP route and a raising LiveView callback each produce one `blocking_error` entry containing every field of data-model.md § 4 (`Blocking-error log entry.timestamp`, `.request_id`, `.route`, `.action`, `.error_kind`, `.message`, `.stacktrace`, `.params`, `.user_id`); sensitive params shown `[FILTERED]`; also assert the `config/prod.exs` `:default_formatter` metadata list includes every metadata field (`:request_id`, `:route`, `:action`, `:error_kind`, `:message`, `:params`, `:user_id`) so the production format cannot drop one; sent cookie value, `x-forwarded-for` IP, session, `email`/`name` values never appear; 404 produces no entry
- [X] T049 [P] [US5] ConnTest `test/guitar_ritual_web/controllers/error_html_test.exs`: unknown path → 404 with catalog heading, body and link to `/`; raising route → 500 page with generic message, link to `/`, no error code, status 500 (FR-009, FR-017)
- [X] T050 [P] [US5] Playwright `e2e/tests/not-found.spec.ts` (404 screen status, text, link back; passes the a11y/layout helpers) and `e2e/tests/health.spec.ts` (`/health` over HTTPS returns `up`)
- [X] T051 [P] [US5] Shell test `scripts/db/test_backup_retention.sh`: running `backup.sh` eight times leaves exactly 7 files; `BACKUP_RETAIN=3` is rejected (contracts/operations-cli.md)

### Implementation for User Story 5

- [X] T052 [US5] Implement `lib/guitar_ritual/health.ex` (`check/0`: `Repo.query("SELECT 1", [], timeout: 2_000)` in `Task.async`, `Task.yield(task, 3_000) || Task.shutdown(task, :brutal_kill)`, injectable via `config :guitar_ritual, :health_checker`) and `lib/guitar_ritual_web/controllers/health_controller.ex`; add `GET /health` with the `:health` pipeline in `lib/guitar_ritual_web/router.ex` (R-07)
- [X] T053 [US5] Implement `lib/guitar_ritual/observability/error_reporter.ex` attaching to the router-dispatch, LiveView mount/handle_params/handle_event and live-component handle_event exception telemetry events; one allow-listed `Logger.error("blocking_error")` per failure carrying every field of data-model.md § 4 (`Blocking-error log entry.timestamp` from Logger, `.request_id`, `.route`, `.action`, `.error_kind`, `.message`, `.stacktrace` in the message body, `.params`, `.user_id` = nil); params filtered with `Phoenix.Logger.filter_values/2` extended with `password token secret code state email name photo picture cookie authorization`; skip `Phoenix.Router.NoRouteError`; attach in `lib/guitar_ritual/application.ex`; configure `config :logger, :default_formatter, metadata: [:request_id, :route, :action, :error_kind, :message, :params, :user_id]` in `config/prod.exs` (R-08)
- [X] T054 [US5] Implement `lib/guitar_ritual_web/controllers/error_html.ex`, `error_html/404.html.heex`, `error_html/500.html.heex` (own minimal document, `lang="pt-BR"`, catalog title/heading/body, link to `/`) and `lib/guitar_ritual_web/controllers/error_text.ex`; show the catalog server-error message with a link to `/` for LiveView crashes in the root layout (`phx-server-error`); add keys `errors.*`, `page_title.not_found|server_error` to `priv/gettext/errors.pot` and `pt_BR/LC_MESSAGES/errors.po` (R-11)
- [X] T055 [P] [US5] Create `scripts/db/backup.sh` (local mode via `docker compose exec -T db pg_dump --format=custom`, URL mode with `BACKUP_DATABASE_URL` via `docker run --rm postgres:18`, prune to newest `BACKUP_RETAIN` ≥ 7, last line `BACKUP OK <path> <bytes>`) per data-model.md § 5 (`Backup file.name` `backups/<database>-<YYYYMMDDTHHMMSSZ>.dump`, `.format` custom whole-database dump, `.retention` newest `BACKUP_RETAIN` ≥ 7) and contracts/operations-cli.md
- [X] T056 [P] [US5] Create `scripts/db/restore.sh <dump> [--service db_restore] [--database <name>]` (empty target only, `pg_restore --no-owner --exit-on-error`, last line `RESTORE OK <database>`)
- [X] T057 [US5] Create `scripts/db/verify_restore.sh [--seed-sample] [--record]` implementing steps 1–7 of contracts/operations-cli.md (fresh backup, clean `db_restore`, table list + row count + md5 comparison, skip unlogged `oban_peers`, `schema_migrations` versions, remove `db_restore`, `RESTORE VERIFIED tables=<n> rows=<n>`), appending the restore record row defined in data-model.md § 5 (Restore record) to `docs/operations/restore-log.md`
- [X] T058 [P] [US5] Create `docs/operations/backup-restore-runbook.md` (daily backup ≥ 7 retained, managed-database backups or scheduled `backup.sh` URL mode with a systemd timer/cron example, restore steps, how to verify) and `docs/operations/restore-log.md` with the table header
- [X] T059 [P] [US5] Create `docs/operations/go-live-runbook.md` (one app node + managed PostgreSQL 18, container image run, `bin/migrate`, TLS via proxy with `TRUST_FORWARDED_PROTO=true` or in-app `TLS_CERT_PATH`, daily backups per FR-008, smoke checks) and `docs/operations/go-live-log.md` with fields public address, date, health `up`, sign-in over HTTPS, backup mechanism — all marked **pending** (filled at the manual go-live, R-18)
- [X] T060 [US5] Run `scripts/db/verify_restore.sh --seed-sample --record` against the local database and commit the resulting `docs/operations/restore-log.md` row (SC-006)

**Checkpoint**: US5 verified; restore recorded; go-live record stays pending until the manual go-live.

---

## Phase 8: User Story 6 - Interface text comes from a catalog (Priority: P3)

**Goal**: Provably no text outside the catalog; plurals and interpolation supported on server and client; changing a catalog entry changes the screen.

**Independent Test**: Coverage test passes; edit one `.po` entry and the screen shows it.

### Tests for User Story 6 ⚠️

- [X] T061 [P] [US6] ExUnit `test/guitar_ritual_web/catalog_coverage_test.exs`: render every screen (sign-in, terms, privacy, offline, three frame views, 404, 500) with `Gettext.put_locale("en")` and assert every text node and every `aria-label`, `title`, `alt`, `<title>` value matches the key pattern of data-model.md § 2 (`Text catalog entry.key`); `/health` exempt (FR-007)
- [X] T062 [P] [US6] ExUnit `test/guitar_ritual_web/catalog_test.exs`: every msgid in `default.pot` and `errors.pot` has a non-empty `pt_BR` msgstr (`Text catalog entry.text`); a plural `ngettext` + `%{name}` interpolation test (`Text catalog entry.plural forms`, `.interpolation` server column) for pt-BR (`n > 1`: 0 and 1 singular, 2 plural) and for English plural rules (`n != 1`: 1 singular, 0 and 2 plural) using a test-only `en` stub; changing a stub translation at runtime changes the rendered screen (US6-2)
- [X] T063 [P] [US6] Vitest `assets/test/catalog.test.ts`: `t`/`tn` interpolation and plural categories (`one`, `other`) for pt-BR (0 and 1 → `one`, 2 → `other`) and for English via a test-only `en` stub catalog (1 → `one`, 0 and 2 → `other`), unknown key returns the key (and fails the test run if logged), singular/plural misuse returns the key, every locale file has identical key set and plural shapes (`Text catalog entry.plural forms`, `.interpolation` client column)

### Implementation for User Story 6

- [X] T064 [US6] Wire `mix gettext.extract --check-up-to-date` and fix every drift between `priv/gettext/*.pot`, `.po` and the templates created in earlier stories; fix any test-revealed hard-coded string in `lib/guitar_ritual_web/` templates and `assets/js/`
- [X] T065 [US6] Add a short "Adding a language" section to `specs/001-skeleton/quickstart.md` (supply `priv/gettext/<lang>/LC_MESSAGES/*.po` + `assets/js/i18n/locales/<lang>.json`, no code change) per contracts/client-catalog.md

**Checkpoint**: All six stories independently functional.

---

## Phase 9: Polish & Cross-Cutting Concerns

- [X] T066 [P] Playwright `e2e/tests/performance.spec.ts`: sign-in and each placeholder usable < 2000 ms against the prod build, writing `e2e/results/performance.json` (SC-009); create `docs/operations/performance-log.md` and record the run per data-model.md § 5 (`Performance record.date`, `.build` git sha, `.per-screen time-to-usable` ms, `.outcome` pass/fail vs. 2000 ms)
- [X] T067 Create `scripts/check.sh` running in order: `mix format --check-formatted`, `mix compile --warnings-as-errors`, `mix gettext.extract --check-up-to-date`, `mix test`, `npm --prefix assets run typecheck`, `npm --prefix assets test`, `npm --prefix e2e test` (exit code is the first failure's) per R-17
- [X] T068 Run `scripts/check.sh` and fix failures; run the quickstart.md §§ 1–6 flows (including DB-down `/health` < 5 s and the image smoke check with `X-Forwarded-Proto`) and fix discrepancies
- [X] T069 [P] Final review against the spec: confirm no sign-in control, no user tables (`schema_migrations`, `oban_jobs`, `oban_peers` only), no committed secrets or hosting provider config (FR-016, operator decision)

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (1)** → **Foundational (2)** → user stories → **Polish (9)**

### User Story Dependencies

- **US1 (P1)**: after Phase 2. No dependency on other stories. MVP.
- **US2 (P2)**: after Phase 2. Independent of US1 (frame is not linked from sign-in); shares layouts from T014.
- **US3 (P2)**: after Phase 2; its Playwright checks cover screens from US1/US2/US4/US5, so the full audit (T036) is run once those screens exist. Fixes (T038) may touch their templates.
- **US4 (P3)**: after Phase 2; T046 extends `assets/js/app.ts` created in T039 (US3), so do T039 first or create the file there.
- **US5 (P3)**: after Phase 2; T031 (US2) provides the LiveView correlation id used by T053 — implement T031 first or stub it.
- **US6 (P3)**: runs last among stories; its coverage test needs all screens' templates.

### Within Each Story

- Tests first (must fail), then models/config, services, controllers/LiveViews, integration.
- Same-file tasks are sequential: `router.ex` (T012, T022, T033, T044, T052), `layouts.ex` (T014, T033, T038), `app.css` (T013, T033, T038), `.pot`/`.po` files (T010, T022, T033, T044, T054), `app.ts` (T039, T046), `config/config.exs` (T007, T039, T045), `application.ex` (T008, T053).

### Parallel Opportunities

- Phase 1: T004, T005, T006 together after T002/T003.
- Phase 2: T013, T015, T016 together.
- All test tasks within a story (marked [P]) together.
- US1: T023 and T026 in parallel with T020–T022.
- US2: T032 in parallel with T030.
- US4: T045 and T046 together; US5: T055, T056, T058, T059 together.
- After Phase 2, US1, US2, US4 (server part) and US5 can be staffed in parallel.

---

## Parallel Example: User Story 1

```text
# Tests together:
Task: "ConnTest for /, /terms, /privacy in test/guitar_ritual_web/controllers/page_controller_test.exs"
Task: "ForceSSL plug test in test/guitar_ritual_web/plugs/force_ssl_test.exs"
Task: "Playwright sign-in and transport specs in e2e/tests/"

# Independent implementation:
Task: "Dockerfile, .dockerignore and release overlays"
Task: "docs/operations/production-config.md"
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Phase 1 → Phase 2 → Phase 3 (US1).
2. **Stop and validate**: T017–T019 pass; plain HTTP redirects with 301; image builds.

### Incremental Delivery

1. Setup + Foundational.
2. US1 (MVP) → US2 (frame) → US3 (accessibility audit across screens) → US4 (offline) → US5 (operations) → US6 (catalog proof).
3. Polish (performance record, `check.sh`), which completes the feature.

### Parallel Team Strategy

After Phase 2: A takes US1, B takes US2 then US3, C takes US5 (scripts/docs first), D takes US4; US6 and Polish follow once screens exist.

---

## Notes

- [P] tasks = different files, no dependency on incomplete tasks.
- Constrained fields are cited from `data-model.md` by `Entity.field`; constraints are not restated here.
- Specs are en-US; Portuguese appears only in `.po` and `pt-BR.json`.
- Commit after each task or logical group.
