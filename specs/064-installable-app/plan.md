# Implementation Plan: Install Fretmonk on the device

**Branch**: `feature/064-installable-app` | **Date**: 2026-12-30 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/064-installable-app/spec.md` (breakdown 011-practice-habit/003, id 003, installable-app).

## Summary

Make Fretmonk installable from the browser and nicer to practise from a music stand, with no new data
and no new route. Technical approach (details in [research.md](research.md)):

- **Installation information** (FR-001/002): a server-built web app manifest at
  `/manifest.webmanifest` (`start_url /practice`, `scope /`, `display standalone`, no orientation,
  colors read at compile time from `docs/system-design/tokens.json`), four PNG icons rendered once
  from the existing symbol, and head tags on every page (manifest link, apple-touch icon,
  `theme-color` that follows the theme preference and is rewritten on theme switch) (R-01..R-03).
- **"Install app" entry** (FR-005..008, 017): a new item in the account menu between "Reminders" and
  "Export my data", driven by a client hook that catches `beforeinstallprompt`/`appinstalled` at
  module load; it starts the browser's dialog when offered, otherwise expands a generic three-step
  explanation in place; hidden in standalone display (R-04).
- **Screen kept on** (FR-009..012): a `ScreenWake` wrapper around the Screen Wake Lock API, driven by
  the practice engine through a pure `screenWakeWanted(session, running)` predicate; silently
  ignored where unsupported or refused; renewed on return from the background (R-05).
- **Updates without interruption** (FR-013/014): no update UI; the service worker stops claiming open
  pages, nothing reloads on a new worker, and a socket rejoin keeps the practice engine state
  (existing behaviour, locked in by a regression test) (R-06).
- Signed-out launch uses the existing `return_to` guard; Google sign-in (OIDC popup, fake provider in
  tests) is unchanged (R-07, R-08).

Assumptions recorded (headless session, no person to ask): the window color uses media-scoped
`theme-color` tags for "System" rather than a script-only switch (rejected: wrong color before
scripts run); icons are committed artifacts of a one-off Playwright render rather than built in the
pipeline (rejected: adds an undeclared image tool); the release-safety requirement is met by removing
`clients.claim()` and adding tests rather than by a deferred-activation protocol (rejected: more
moving parts for no observable gain, because the worker never reloads pages).

## Technical Context

**Language/Version**: Elixir 1.20 / Erlang OTP 28 (Phoenix, LiveView; versions pinned in `mise.toml`); TypeScript on Node 24 (from `mise.toml`) for the client

**Primary Dependencies**: Phoenix, Phoenix LiveView, Gettext, Jason (existing); browser APIs: Web App Manifest, Service Worker (`assets/js/sw.ts`, existing), `beforeinstallprompt`/`appinstalled`, `display-mode` media query, Screen Wake Lock API. No new Hex or npm package. Oban, Req, Swoosh untouched.

**Storage**: N/A — no table, column or migration (FR-019). PostgreSQL 18 stays the database (Docker Compose service `db`, port 5432, `pg_isready` healthcheck; `psql`/`pg_dump`/`pg_restore` via `docker compose exec db`) only for the existing tests. Client state is in page memory only.

**Testing**: ExUnit (manifest module, controller, head tags, account menu markup and texts), Vitest in `assets/test/` (install hook, wake lock, predicate, theme-color rewrite), Playwright 1.65.2 (`@playwright/test` pinned to the image's version) with targeted `test:only` runs; final gate `scripts/check.sh fast`.

**Target Platform**: Evergreen browsers on phones, tablets and computers; installed as a standalone web app where the browser supports it; server is the single Phoenix node.

**Project Type**: Web application (Phoenix monolith with LiveView and a TypeScript client bundle).

**Performance Goals**: manifest is a compile-time constant JSON (no runtime work); wake lock released within 5 s of the session ending (SC-005, in practice synchronous with the render); metronome within 5 ms and no drift (SC-008, Principle III) unchanged.

**Constraints**: no new data stored or sent (FR-019); no reload, prompt or banner on release (FR-014); no error UI when the wake lock is refused (FR-011); no offline start, push or store (FR-016); no raw colors outside tokens (Principle VIII); every string from Gettext in PT and EN (Principle V).

**Scale/Scope**: one node, up to 1 000 users / 100 concurrent; 1 new controller + 1 module, 2 new client modules, edits to account menu, root layout, theme, service worker and practice engine; 4 PNG icons; 4 new browser specs.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- [x] **I. Practice never stalls** — wake lock failures are swallowed and never block a control (FR-011); a release never reloads a running session (R-06); offline behaviour unchanged (FR-016).
- [x] **II. Durable data on the server, timing and audio on the device** — no new durable data; the wake lock runs on the device with no server round trip (FR-012).
- [x] **III. Timing and audio accuracy** — the wake lock is an independent call outside the audio clock scheduler and timer; verified by a targeted run of `practice-metronome-timing` with the fake wake lock active (SC-008).
- [x] **IV. Privacy and untrusted content** — nothing about installation is stored, measured or sent; the manifest endpoint sets no cookie (FR-019); no user text involved.
- [x] **V. Accessible and bilingual** — native button with `aria-expanded`, keyboard and Escape, 44-point target, 320–1920 wide, axe checks at 320/1440 in both themes and languages; all texts in Gettext PT/EN (FR-017).
- [x] **VI. Agnostic specs, technical decisions in the plan** — spec stays behaviour-only; APIs and files are named only here; simplest solution (no new dependency, no new table).
- [x] **VII. Autonomous development** — all checks automatable; real-device installation and screen-dimming go to pre-merge manual verification, not to tasks (quickstart).
- [x] **VIII. Design system conformance** — no new screen or route (registry unchanged; the manifest is not a page route); the entry reuses the account-menu outline button (02 §6.3) and the explanation panel is documented as a new account-menu variant in `02-components.md` §6.3 and `06-screens.md` in the same change; colors come from tokens (manifest and `theme-color` read `tokens.json` / `tokens.light.json`).
- [x] **IX. Free practice, fair Pro** — identical for Free and Pro; no tier value, limit, price or upgrade prompt (FR-015).
- [x] **Technology Stack** — matches the "Installed app and offline start: web app manifest and service worker" row; practice engine stays a TypeScript LiveView hook; no deviation.
- [x] **Repository language** — all artifacts in en-US; UI strings only in the PT/EN catalogs.
- [x] **Quality gates** — no full browser suite in tasks; quickstart lists targeted `test:only` runs and `scripts/check.sh fast` as the final row; new specs land in existing groups (`account`, `practice`, `shell`) by name prefix, no group split needed.
- [x] **Screens in plan** — no new or changed screen picture: the account menu (shell, picture `docs/system-design/screens/plan.png` top bar, components 02 §6.3) gains one entry; `/practice` (picture `session.png`) has no visual change. Composition recorded in `06-screens.md`.

**Post-design re-check (after Phase 1)**: all gates still pass. The design added no table, no route
with a page, no dependency and no tier logic; the one new visual element (explanation panel) is
documented in the design system in the same change. No violation; Complexity Tracking is empty.

## Project Structure

### Documentation (this feature)

```text
specs/064-installable-app/
├── plan.md              # This file
├── research.md          # Phase 0: R-01..R-09
├── data-model.md        # Phase 1: manifest, window color, entry and wake-lock state (no DB)
├── quickstart.md        # Phase 1: run and validation guide
├── contracts/
│   ├── app-manifest.md              # /manifest.webmanifest, icons, head tags, launch
│   ├── ui-install-entry.md          # account-menu entry markup, states, catalog keys
│   └── screen-wake-and-updates.md   # ScreenWake API, predicate, engine wiring, SW rules
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
lib/fretmonk_web/
├── app_manifest.ex                         # NEW: manifest map + theme colors from tokens (compile time)
├── controllers/app_manifest_controller.ex  # NEW: GET /manifest.webmanifest
├── router.ex                               # route in a session-less scope (like :crawler)
├── endpoint.ex                             # no-cache header also for /manifest.webmanifest
└── components/
    ├── account_menu.ex                     # "Install app" entry between Reminders and Export
    └── layouts/root.html.heex              # manifest link, apple-touch icon, theme-color tags

assets/
├── js/
│   ├── install_app.ts                      # NEW: offer capture + InstallApp hook
│   ├── app.ts                              # import/register hook; no controllerchange reload
│   ├── theme.ts                            # rewrite theme-color tags on switch
│   ├── sw.ts                               # drop clients.claim(), cache fm-offline-v2
│   └── practice/
│       ├── wake_lock.ts                    # NEW: ScreenWake
│       ├── session.ts                      # screenWakeWanted predicate
│       └── engine.ts                       # drive ScreenWake from state changes; release on destroy
├── css/app.css                             # .account-install styles (tokens only), standalone hide
└── test/                                   # install_app, wake_lock, session, theme Vitest cases

priv/
├── static/images/app/                      # NEW: icon-192/512, icon-maskable-512, apple-touch-icon-180 (PNG)
└── gettext/{en,pt_BR}/LC_MESSAGES/default.po, default.pot   # account.install.* keys

scripts/render-app-icons.mjs                # NEW: one-off icon render with Playwright Chromium

test/fretmonk_web/
├── app_manifest_test.exs                   # NEW
├── app_head_test.exs                       # NEW: head tags per theme preference
├── install_app_menu_test.exs               # NEW: entry order, texts, hidden default
└── controllers/app_manifest_controller_test.exs   # NEW

e2e/tests/
├── account-install-app.spec.ts             # NEW (account group)
├── app-manifest.spec.ts                    # NEW (shell group)
├── practice-wake-lock.spec.ts              # NEW (practice group)
└── practice-release.spec.ts                # NEW (practice group)

docs/system-design/02-components.md, 06-screens.md   # entry + explanation panel documented
```

**Structure Decision**: the existing Phoenix monolith layout is kept: server code in
`lib/fretmonk_web/` (controllers, components, layouts), client code in `assets/js/` with the practice
engine under `assets/js/practice/`, static files in `priv/static/images/`, catalogs in
`priv/gettext/`, server tests in `test/fretmonk_web/`, client tests in `assets/test/`, browser specs in
`e2e/tests/`, design documentation in `docs/system-design/`. All of these directories exist today;
the only new directory is `priv/static/images/app/` for the icons.

## Complexity Tracking

No constitution violation; nothing to justify.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| None | — | — |
