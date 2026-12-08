# Implementation Plan: Navigable skeleton

**Branch**: `feature/001-skeleton` (feature id `001-skeleton`) | **Date**: 2026-12-07 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/001-skeleton/spec.md`

## Summary

Deliver the first deployable slice of Guitar Ritual: a single Phoenix 1.8 / LiveView application (Elixir 1.20.5, OTP 28.5, versions from `mise.toml`) backed by PostgreSQL 18 (Docker Compose service `db` locally and in tests). It serves a public sign-in screen with the product introduction and links to provisional terms and privacy pages (no sign-in control yet), and an internal frame of three LiveViews — Plan, Practice, Exercises — with a main menu that marks the current destination with `aria-current="page"` plus a non-color cue. Cross-cutting foundations land now so later features only plug in: HTTPS-only transport with HSTS enforced inside the app at runtime (works behind a TLS proxy or with in-app TLS), a `/health` endpoint that checks the database within a hard time budget, an allow-listed blocking-error logger with no personal data, Gettext (pt-BR, semantic keys) plus a small TypeScript client catalog with plurals and interpolation, a navigation-only service worker that shows a catalog-driven offline notice after one visit, a live offline indicator, WCAG 2.1 AA baseline styling (contrast tokens, 44 px targets, visible focus, reduced motion), backup/restore scripts verified against a clean, empty PostgreSQL container, a provider-neutral production container image, and runbooks. Oban is installed (no workers) so the library baseline and its tables exist from the first backup. Every acceptance scenario maps to an ExUnit, Vitest or Playwright 1.65.2 check run against a production-mode build. The first public deploy is out of scope: a manual item outside the autonomous backlog, recorded later in `docs/operations/go-live-log.md`.

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; TypeScript ~5.9 compiled by esbuild; Node 24.23.0 for client tooling — all toolchains pinned in `mise.toml` (R-01).

**Primary Dependencies**: Phoenix ~> 1.8, Phoenix LiveView ~> 1.1, Ecto SQL ~> 3.13 + Postgrex, Bandit ~> 1.7, Gettext, Oban ~> 2.20, Jason, esbuild and Tailwind v4 standalone binaries via hex wrappers (daisyUI removed). Client: `phoenix`, `phoenix_live_view` JS, TypeScript, Vitest + happy-dom. Browser tests: `@playwright/test` exactly `1.65.2`, `@axe-core/playwright`. Exact versions locked in `mix.lock`, `assets/package-lock.json` and `e2e/package-lock.json` (R-01, R-02).

**Storage**: PostgreSQL 18 (`postgres:18` image) via `compose.yaml` service `db` on `localhost:5432` with a `pg_isready` healthcheck (`docker compose up -d --wait db`); an extra `db_restore` service (profile `restore`, no volume, port 5433) gives a clean, empty target for restore checks. Tables in this slice: `schema_migrations`, `oban_jobs`, `oban_peers` only. No user data (R-03, data-model § 1).

**Testing**: ExUnit (ConnTest, LiveViewTest, CaptureLog) against compose `db`; Vitest for client TypeScript (catalog, offline indicator, service worker) plus `tsc --noEmit`; Playwright 1.65.2 (Chromium) with axe-core against a `MIX_ENV=prod` release over HTTPS on localhost; shell-based restore verification. Single entry point `scripts/check.sh` (R-17).

**Target Platform**: Linux container (Debian slim runtime image, `mix release`) on one application node with managed PostgreSQL 18; browsers on desktop, tablet and phone, 320–1920 CSS px wide (R-14).

**Project Type**: Web application — one server-rendered Phoenix/LiveView project at the repository root with client TypeScript in `assets/` (no separate front-end project).

**Performance Goals**: Sign-in screen and each placeholder screen usable in < 2 s against a production-mode build (SC-009, measured by Playwright and recorded); `/health` answers `down` in < 5 s when the database is unreachable (3 s internal budget).

**Constraints**: HTTPS only, 301 for plain HTTP + HSTS, implemented in the app and configurable at runtime for proxy or in-app TLS (FR-006, R-06); no personal data in logs (FR-009); all interface text from the catalog, pt-BR only (FR-010); WCAG 2.x AA with 44 px targets and reduced motion (FR-012–FR-015); no offline product content — only the notice (FR-011); no Google sign-in or user data (FR-016); no hosting provider or credentials committed (operator decision).

**Scale/Scope**: Constitution target — one node, up to 1,000 users and 100 concurrent. This slice: 9 screens/states (sign-in, terms, privacy, 3 placeholders, offline notice, 404, 500), 1 machine endpoint, ~40 catalog keys, 5 operations scripts, 4 runbook/record documents.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.2.0. Pre-research evaluation and post-design re-check give the same result: **PASS**, no violations, Complexity Tracking holds recorded assumptions only.

**Principles**

- [x] **I. Practice never stalls** — N/A for practice behavior: this slice has no practice session, timer or facts to queue. Its failure-message clause is met: offline notice, offline indicator, 404 and 500 screens say what happened and what to do, from the catalog, without error codes (R-08, R-11, R-13).
- [x] **II. Server for durable data, device for timing/audio** — No durable user data and no timing/audio exists yet. The split is set up as required: server as source of truth (PostgreSQL + Ecto contexts per component, R-02), and the Practice destination is a LiveView where the client engine hook will mount with `phx-update="ignore"`. Owner checks are N/A until accounts exist (002).
- [x] **III. Timing and audio accuracy (NON-NEGOTIABLE)** — N/A: no metronome, timer, tuner or video in this slice. The limits apply from 006/007/008 on.
- [x] **IV. Privacy and untrusted content** — Nothing is collected (no sign-in, no user data, FR-016). Blocking-error logs are allow-listed and exclude name, email, photo, IP, cookies and session, with a capture test (R-08, contracts/observability.md). No user-supplied text is displayed. No microphone use.
- [x] **V. Accessible and bilingual by construction** — WCAG 2.1 AA baseline with concrete tokens (contrast ≥ 4.5:1, focus ≥ 3:1, 44 px targets, skip link, `aria-current`, reduced motion), verified by axe + custom Playwright checks at 320/768/1920 and +40 % text (R-12, R-17). Gettext with semantic keys + client catalog with `Intl.PluralRules` plurals and interpolation; catalog-coverage test makes hard-coded text fail. EN arrives in wave 005 by adding texts only (R-10). Shipping pt-BR only is the spec's scope decision, not a deviation: the mechanism is bilingual-ready.
- [x] **VI. Agnostic specs, technical decisions in the plan** — `spec.md` stays technology-free (the database is named only as "a managed relational database"; PostgreSQL is chosen here); all technology lives here and in research.md. Simplest fit for one node: single Mix app, no umbrella, no external error tracker, no CDN, no extra services beyond PostgreSQL (R-02, R-08).
- [x] **VII. Autonomous development by default** — Built by the autonomous tool through specify → clarify → plan → tasks → analyze → implement → converge. Every requirement maps to an automated check (traceability table below); the first public deploy is outside this feature (operator decision).

**Technology Stack**

- [x] **Backend** — Elixir + Phoenix; `GuitarRitual` (core) / `GuitarRitualWeb` (web); contexts per architecture component added by later features.
- [x] **Database** — PostgreSQL 18. Full-text search: N/A until the gallery (wave 006).
- [x] **CRUD screens** — LiveView: Plan, Practice, Exercises placeholders are LiveViews in one `live_session`. Static public pages (sign-in, terms, privacy, offline) are controller-rendered: they have no interaction and the stack row lists only Plan, Exercises, Gallery, Progress and the account menu as LiveView screens (R-04).
- [x] **Practice engine** — N/A: no engine yet; TypeScript build (esbuild + `tsc --noEmit` + Vitest) is set up so the future hook lands in `assets/js/`.
- [x] **Metronome / Tuner / Recorder / Video** — N/A: not in this slice (waves 001-mvp/007–008, 007).
- [x] **Offline queue (IndexedDB)** — N/A: no facts to queue in this slice. The service worker caches only the offline notice (R-13), which is distinct from the practice offline queue.
- [x] **Tablature/fretboard editors, Music theory module** — N/A: wave 003 / 001-mvp/009.
- [x] **Background jobs** — Oban installed and supervised, migrations applied, no workers yet (R-16).
- [x] **Identity** — N/A: Google OAuth is 002-google-sign-in (FR-016); `binary_id` keys chosen now.
- [x] **Languages** — Gettext on the server and a client text catalog (R-10); pt-BR shipped, EN-ready.
- [x] **Deployment** — One app node + managed PostgreSQL, HTTPS enforced in-app, daily backup (managed or scripted) with restore verified by automation, provider-neutral image and runbook (R-06, R-09, R-14, R-18).
- [x] **Library versions pinned in lockfiles and chosen here** — R-01.

**Development workflow and gates**

- [x] **Repository language en-US** — all artifacts of this plan are en-US; Portuguese text exists only in `.po` and `locales/pt-BR.json`.
- [x] **Tooling declared in `.autonomous.toml`** — mise (Erlang, Elixir, Node), Docker for PostgreSQL, Playwright 1.65.2 browsers: all already declared; nothing installed by hand. `@playwright/test` pinned to the image's version.
- [x] **Spec Kit version / no `specify init --force`** — untouched by this feature.
- [x] **Server domain logic has automated tests** — health, ForceSSL, error reporter, navigation, catalog covered by ExUnit.
- [x] **Music-theory/practice-engine client tests** — N/A (no such module yet); client test harness (Vitest) established for catalog, indicator and service worker.
- [x] **Timing/audio limits demonstrated** — N/A: no timing/audio.
- [x] **PR review of accessibility and data exposure** — every new screen has axe + custom a11y checks; data exposure limited to health `up`/`down` and allow-listed logs.

## Requirement traceability

| Requirement | Design | Verification |
|---|---|---|
| FR-001 / SC-002 widths | R-12, R-14, R-18 | Playwright widths (320/768/1920); `build_image.sh` |
| FR-002, FR-003 / US1, SC-001 | R-04, contracts/ui-screens | ExUnit ConnTest + Playwright US1 |
| FR-004, FR-005 / US2 | R-05 | LiveViewTest + Playwright US2 |
| FR-006 / US1-4 | R-06 | ExUnit plug test (prod options) + Playwright HTTP→HTTPS |
| FR-007 / US5-1, SC-005 | R-07 | ExUnit (up/down/timeout) + quickstart § 4 |
| FR-008 / US5-3, SC-006 | R-09 | `verify_restore.sh --record` + restore-log row |
| FR-009 / US5-2 | R-08, R-11 | ExUnit CaptureLog allow-list test; 500 page test |
| FR-010 / US6, SC-007 | R-10 | catalog-coverage ExUnit; Vitest key parity; gettext up-to-date check |
| FR-011 / US4-1, SC-008 | R-13 | Vitest SW handler + Playwright offline notice |
| FR-012, FR-013 / US3, SC-003, SC-004 | R-12 | Playwright keyboard, axe, 44 px boxes, +40 % text |
| FR-014 / US3-4 | R-12 | Playwright reduced-motion computed styles |
| FR-015 | R-12 | Playwright 320 px checks |
| FR-016 | R-04 | ExUnit: sign-in has no button/form; no user tables |
| FR-017 | R-11 | ExUnit 404 + Playwright 404 screen |
| FR-018 / US4-2 | R-13 | Vitest indicator + Playwright `setOffline` |
| SC-009 | R-17 | Playwright timing → `performance-log.md` |

## Project Structure

### Documentation (this feature)

```text
specs/001-skeleton/
├── spec.md              # Feature spec (specify + clarify)
├── plan.md              # This file
├── research.md          # Phase 0 output
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/           # Phase 1 output
│   ├── http-routes.md
│   ├── ui-screens.md
│   ├── observability.md
│   ├── client-catalog.md
│   └── operations-cli.md
├── checklists/requirements.md
└── tasks.md             # Phase 2 output (/speckit-tasks, not created here)
```

### Source Code (repository root)

The repository root (which today holds `mise.toml`, `.autonomous.toml`, `.specify/` and `specs/`) becomes the Mix project root. Entries marked *(new)* are created by this feature.

```text
mise.toml                         # existing: toolchain versions (unchanged)
.autonomous.toml                  # existing: agent image (unchanged)
compose.yaml                      # (new) services db (postgres:18, 5432, pg_isready) and db_restore (profile restore, 5433)
Dockerfile, .dockerignore         # (new) multi-stage release image
mix.exs, mix.lock, .formatter.exs, .gitignore   # (new)
config/                           # (new) config.exs, dev.exs, test.exs, prod.exs, runtime.exs
lib/
├── guitar_ritual/                # (new) core
│   ├── application.ex            #   supervises Repo, Oban, Endpoint; attaches ErrorReporter
│   ├── repo.ex
│   ├── release.ex                #   migrate/0 for bin/migrate
│   ├── health.ex                 #   check/0 with time budget (R-07)
│   └── observability/error_reporter.ex   # allow-listed blocking-error log (R-08)
└── guitar_ritual_web/            # (new) web
    ├── endpoint.ex, router.ex, gettext.ex, telemetry.ex
    ├── navigation.ex             #   menu destinations (data-model § 3)
    ├── plugs/force_ssl.ex        #   runtime Plug.SSL wrapper (R-06)
    ├── components/               #   core_components.ex, layouts.ex, layouts/root.html.heex (frame/public/error layouts)
    ├── controllers/              #   page_controller.ex + page_html/ (sign_in, terms, privacy, offline),
    │                             #   health_controller.ex, error_html.ex + error_html/ (404, 500), error_text.ex
    └── live/                     #   frame_hooks.ex, plan_live.ex, practice_live.ex, exercises_live.ex
priv/
├── gettext/                      # (new) default.pot, errors.pot, pt_BR/LC_MESSAGES/{default,errors}.po
├── repo/migrations/              # (new) <ts>_add_oban.exs
└── static/                       # (new) robots.txt, favicon.ico, sw.js (built), assets/ (built)
rel/overlays/bin/                 # (new) server, migrate
assets/                           # (new) client
├── package.json, package-lock.json, tsconfig.json, vitest.config.ts
├── css/app.css                   #   tokens, focus, targets, reduced motion (R-12)
├── js/app.ts                     #   LiveSocket, topbar (motion-aware), SW registration, indicator
├── js/sw.ts                      #   service worker (R-13)
├── js/offline_indicator.ts
├── js/i18n/catalog.ts, js/i18n/locales/pt-BR.json   # client catalog (contracts/client-catalog.md)
└── test/                         #   Vitest specs
e2e/                              # (new) Playwright 1.65.2
├── package.json, package-lock.json, playwright.config.ts
├── tests/                        #   sign-in, transport, frame, keyboard, a11y, layout, motion, offline, not-found, performance
└── support/                      #   layout/target/expansion helpers
test/                             # (new) ExUnit
├── support/                      #   conn_case.ex, data_case.ex
├── guitar_ritual/                #   health_test.exs, observability/error_reporter_test.exs
└── guitar_ritual_web/            #   controllers/, live/, plugs/, catalog_coverage_test.exs
scripts/                          # (new) db/{backup,restore,verify_restore}.sh, release/build_image.sh, e2e/start_prod.sh, check.sh
docs/operations/                  # (new) production-config.md, go-live-runbook.md, backup-restore-runbook.md,
                                  #       restore-log.md, performance-log.md, go-live-log.md
```

**Structure Decision**: Single Phoenix project at the repository root (the directory that today contains `mise.toml`, `.autonomous.toml`, `.specify/` and `specs/`), following the Phoenix generator layout: core in `lib/guitar_ritual/`, web in `lib/guitar_ritual_web/`, client TypeScript in `assets/`, browser tests in a separate `e2e/` package so the Playwright pin stays independent of the client build, operations scripts in `scripts/`, and runbooks and records in `docs/operations/`. Feature documentation stays in the existing `specs/001-skeleton/`. No umbrella and no separate front-end project: one deployable for one node (Principle VI).

## Complexity Tracking

No constitution violations. The table records the assumptions taken in this headless run and the alternatives rejected, so `analyze` can verify them.

| Decision / assumption | Why needed | Simpler or other alternative rejected because |
|---|---|---|
| Public pages are controller-rendered, not LiveView | Static legal/intro text; fastest load for the 2 s target; works without JS | All-LiveView adds a socket per visitor with no interaction to serve; the stack's LiveView row names CRUD screens, which these are not |
| ForceSSL as a runtime-configured plug instead of the endpoint's compile-time `force_ssl` | Same image must work behind a TLS proxy or with in-app TLS, and tests must run the production options | Compile-time option can't be toggled per deployment or tested in `MIX_ENV=test`; always trusting `X-Forwarded-Proto` is spoofable |
| Non-GET plain-HTTP requests get 307, not 301 | `Plug.SSL` behavior; preserves request method | Spec's "permanent redirect" is fully met because every route in this slice is GET; overriding Plug.SSL adds code for no current route |
| Extra compose service `db_restore` | "Clean, empty environment" for restore verification | Restoring into a second database on the same server is weaker evidence of a clean environment |
| Oban installed with no workers | Constitution makes this plan choose library versions; first backup/restore covers its tables | Deferring would push a schema change and version choice into a feature plan not responsible for it |
| Key-style Gettext msgids | Makes hard-coded or missing texts detectable automatically (SC-007) | English-source msgids silently fall back to English text |
| Client catalog in a TS/JSON module, not generated from `.po` | Two client strings in this slice; same API can later be fed by a generator | A `.po`→JSON build step is extra tooling with no current payoff |
| No CI workflow file added; `scripts/check.sh` is the gate | Spec requires checks runnable locally/in CI; no CI provider is chosen by the operator | Adding a provider-specific CI file would make a vendor choice the spec leaves to the owner |
| Service worker tests rely on Chromium `--ignore-certificate-errors` with the local self-signed cert | Keep offline tests on the same HTTPS prod build | Fallback documented: run offline specs on `http://localhost` (secure context) with ForceSSL off |
