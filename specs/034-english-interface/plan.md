# Implementation Plan: English Interface

**Branch**: `feature/034-english-interface` | **Date**: 2026-12-12 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/034-english-interface/spec.md`

## Summary

Ship the interface in Brazilian Portuguese and US English, picked from the browser for
signed-out visitors (first `pt-*`/`en-*` in preference order, else English) and from the
account for signed-in users, with a language control in the account menu that switches
at once without losing work.

Most of the groundwork already exists: en catalogs (27 server strings still empty), the
`users.locale` column, translation tables for team content, and a client catalog that reads
`<html lang>`. What is missing is choosing the locale. The approach (see
[research.md](research.md)):

- **One supported-languages list** in config (`Fretmonk.Languages`), read by detection, the
  menu, saving and formatting (R-01).
- **Locale resolution:** an endpoint plug (Accept-Language or session), the `:browser`
  pipelines (account language), and LiveView `on_mount`. New accounts start with the
  detected language; existing accounts keep `pt-BR` (R-02 to R-04).
- **Live switch:** an optimistic client change (`<html lang>` plus a `fm:language-changed`
  event that client modules re-render on), `language:set` saved in the background, then a
  LiveView **rejoin** so server text re-renders while form recovery keeps unsaved input. On
  failure it rolls back with a notice (R-05).
- **Fallback and parity:** both sides fall back to pt-BR at runtime; parity tests fail the
  build (R-06).
- **Formatting:** one formatter per format with `Intl`/locale (R-07). Music names come from
  the catalog; note names are letters in both languages (R-08).
- **Team content:** shown in the interface language with whole-item pt fallback, gallery
  search on the shown text, and copy in the copier's language (R-09).
- **Layout and extensibility:** a test-only pseudo-language for the 40% layout check (R-10),
  and a stub third language proven by config alone (R-12).

**Assumptions recorded (headless plan):**

- **Live switch mechanism:** a LiveView rejoin. Rejected alternatives: `push_navigate`,
  which drops unsaved input, and a full reload, which FR-003 forbids.
- **Client catalog registration:** the client catalog is a JSON file plus one registration
  entry in `catalog.ts`, following that file's documented convention. Rejected: a generated
  or glob-imported registry, which adds build machinery for one line.
- **No database constraint on `users.locale`:** a third language must not need a migration.
- **Existing tests:** they pin `pt-BR` (Playwright `use.locale`, `ConnCase` header) so they
  stay valid now that the default for unknown browsers is English (R-11).
- **Signed-in 404/500 pages:** these never reach the pipeline, so they use the session
  language written at the last full load. A change made on another device shows on those
  pages only after the next normal page load.

## Technical Context

**Language/Version**: Elixir 1.20 / Erlang OTP 28 (mise.toml: erlang 28.5.0.9, elixir 1.20.5-otp-28); TypeScript ~5.9 on Node 24.23.0

**Primary Dependencies**: Phoenix 1.8.17, Phoenix LiveView 1.2.16, Gettext 1.1.0, Ecto/Postgrex, Oban (unchanged by this feature), esbuild/tailwind (existing); browser `Intl` APIs on the client. No new dependency.

**Storage**: PostgreSQL 18 via Docker Compose (`compose.yaml` service `db`, localhost:5432, `pg_isready` healthcheck, `docker compose up --wait`). One migration adds `exercise_template_texts.name_key` and `gallery_plan_texts.search_text` + generated `search_document` (GIN). `users.locale` is reused.

**Testing**: ExUnit (contexts, plugs, LiveView with `Phoenix.LiveViewTest`/`LazyHTML`), Vitest 3 + happy-dom (`assets/test`), Playwright 1.65.2 (`@playwright/test` pinned) against the e2e production build, `mix precommit`.

**Target Platform**: One Phoenix node (Linux, Fly.io) + managed PostgreSQL; evergreen desktop and mobile browsers from 320 to 1920 points wide.

**Project Type**: Web application (Phoenix monolith with LiveView screens and TypeScript hooks).

**Performance Goals**: Language switch updates client-rendered text within one frame. Server text follows within one save round trip plus the rejoin (< 1 s on a normal connection). Locale resolution adds no query on signed-in requests (the scope already loads the user). Gallery search stays a single indexed query.

**Constraints**: No full reload on switch; unsaved input and running practice sessions untouched (FR-010, Principle I); no hard-coded text (Principle V); pseudo-language and stub language never in `prod` builds; WCAG 2.x AA for the new control.

**Scale/Scope**: Up to 1,000 users and 100 concurrent. 2 languages. About 626 server keys and 459 client keys per language. 14 registry routes. Team content: tens of templates and plans.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- [x] **I. Practice never stalls** — The switch never reloads; the practice engine only re-renders labels on `fm:language-changed` and survives the rejoin through its existing `disconnected`/`reconnected` callbacks; the outbox is untouched (R-05).
- [x] **II. Server owns durable data; timing/audio on device** — The language is stored on the account (`users.locale`). `language:set` writes only the scope's own user. No timing or audio path changes.
- [x] **III. Timing and audio accuracy** — N/A: the metronome, timer, tuner and clip timing are unchanged. Re-rendering labels does not touch the audio clock. The existing timing specs stay in the suite, and the switch e2e test asserts that a running timer keeps counting.
- [x] **IV. Privacy and untrusted content** — No new data is collected. User content is shown as written, never translated (FR-009). Logs carry only `user_id`. The browser header is parsed, not stored.
- [x] **V. Accessible and bilingual by construction** — This feature completes it: catalog parity on both sides, pt-BR fallback, `<html lang>` follows the active language, the control has a labelled group, `aria-pressed`, a live region and 44-point targets, and the 40% pseudo-language layout check covers every route (R-06, R-10).
- [x] **VI. Agnostic specs, decisions in the plan** — `spec.md` stays technology-free; all choices are here and in research.md. Simplest design: config list, existing columns, no dependency.
- [x] **VII. Autonomous development** — Everything is automatable (ExUnit, Vitest, Playwright). The comparison with pictures at 1440 is listed for the "Pre-merge manual verification" section of `tasks.md`, not as a checkbox task.
- [x] **VIII. Design system conformance** — The only new UI is the language segmented control inside the account menu. It uses `02-components.md` § 2.3 and § 6.3 and tokens only, the selected state `bg.selected` + `accent.default` border, and is documented in 02 § 6.3 in the same PR. No new route, so registry rows are unchanged. Every registry route also gets a pseudo-language visit. New formatters follow rule 3 (one per format per side).
- [x] **Technology stack** — Gettext on the server and a client text catalog (stack row "Languages"), LiveView for the account menu, TypeScript hooks, PostgreSQL native full-text search for the gallery. No deviation.
- [x] **Repository language** — All artifacts are in en-US; Portuguese appears only as catalog values and quoted UI examples.
- [x] **Screens named (workflow rule)** — Account menu: no picture; composition in `02-components.md` § 6.3, built from 02 § 2.3 (segmented) and `04-patterns.md` § 6, with the composition text updated in this feature. All other registry screens change only copy and formats: their pictures are those in `06-screens.md` § 2 (`landing.png`, `sign-in.png`, `plan.png`, `my-plans.png`, `session.png`, `exercise-list.png`, `exercise-editor.png`, `progress.png`, `gallery.png`, `published-plan.png`; Gallery exercise, Terms, Privacy, Offline and Error pages have none). Their sections are unchanged apart from `04-patterns.md` § 5.3 and § 6.
- [x] **Route registry/audit task (workflow rule)** — N/A for new rows: the feature adds no page route (only `/__test__` seams, which are excluded from the registry). `tasks.md` still carries a task adding every registry route to the pseudo-language layout visit list.

**Post-design re-check (after Phase 1):** all gates still pass. The design added a single
migration on existing tables, two test seams under `/__test__`, and one documented control.
No violations, so Complexity Tracking lists none.

## Project Structure

### Documentation (this feature)

```text
specs/034-english-interface/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01 … R-12
├── data-model.md        # Phase 1: languages config, users.locale, team text columns
├── quickstart.md        # Phase 1: validation guide
├── contracts/
│   ├── live-events.md            # language:set event, fm:language-changed, test seams
│   ├── language-resolution.md    # precedence, Accept-Language table, first sign-in
│   ├── ui-language-control.md    # account menu control markup and behavior
│   └── catalogs-and-formats.md   # parity rules, fallback, formatters, pseudo-language
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks; not created here)
```

### Source Code (repository root)

```text
config/config.exs                         # :languages list, :default_language
lib/fretmonk/
├── languages.ex                          # NEW Fretmonk.Languages (list, detection, mapping)
├── accounts.ex                           # update_locale/2, sign_in_with_identity/2 locale on insert
├── accounts/user.ex                      # locale_changeset/2, inclusion from Languages
├── templates.ex                          # localize/2, library search/order on localized name_key
├── gallery.ex                            # localize/2, search on localized document, fetch_for_copy(lang)
├── plans.ex                              # copy_ready_plan/4 uses copier's content language
└── team_content.ex                       # writes name_key / search_text on push
lib/fretmonk_web/
├── endpoint.ex                           # plug FretmonkWeb.Plugs.Locale
├── plugs/locale.ex                       # NEW endpoint-level resolution
├── user_auth.ex                          # put_locale/2 in pipelines, on_mount locale, clear on sign-out
├── router.ex                             # pipelines + /__test__ seams
├── gettext.ex                            # no locales: restriction; pt_BR + pseudo fallback callbacks
├── format.ex                             # NEW decimal/2, ordinal/1
├── live/frame_hooks.ex                   # language:set handler
├── components/account_menu.ex           # language_control/1
├── components/layouts.ex, layouts/root.html.heex, controllers/page_html/offline.html.heex  # lang attribute
└── controllers/{auth_controller,test_support_controller}.ex  # pass detected locale; seams
priv/gettext/{en,pt_BR}/LC_MESSAGES/*.po  # fill 27 en gaps, new account.language.* / format.ordinal.* keys
priv/repo/migrations/<ts>_localize_team_content.exs
assets/js/
├── i18n/catalog.ts                       # pt-BR fallback, en.json → en-US.json, pseudo registration
├── i18n/format.ts                        # formatters
├── i18n/language_control.ts              # NEW LanguageControl hook, rejoin
├── i18n/pseudo.ts                        # NEW pseudoize (activated only for qps-ploc)
├── app.ts, sw.ts, states/connection.ts   # hook registration, offline refresh, rejoin window
└── practice/, plan/, tablature/, fretboard/, clip_player/, audio_player/, exercise_editor.ts  # fm:language-changed re-render
assets/test/                              # catalog, format, language_control, per-module re-render tests
test/fretmonk/, test/fretmonk_web/, test/support/conn_case.ex   # pt-BR default header, new tests
e2e/playwright.config.ts                  # use.locale "pt-BR"
e2e/tests/i18n-*.spec.ts, e2e/support/    # detection, switch, content, pseudo layout
docs/system-design/02-components.md, 04-patterns.md  # § 6.3 control; § 6.1/6.3 corrections
```

**Structure Decision**: This is the existing Phoenix monolith. Domain logic lives in
`lib/fretmonk/` (contexts: Accounts, Templates, Gallery, Plans, TeamContent, plus the new
`Languages`). The web layer is `lib/fretmonk_web/`: plugs, `UserAuth`, LiveViews, and the
`AccountMenu` component. Client hooks are in `assets/js/` with Vitest in `assets/test/`.
Browser tests are in `e2e/tests/` with helpers in `e2e/support/`. Catalogs are in
`priv/gettext/` and `assets/js/i18n/locales/`, and design docs in `docs/system-design/`.
No new top-level directory is introduced.

## Phase 0 / Phase 1 outputs

- [research.md](research.md) resolves all unknowns. The Technical Context has no open
  questions left.
- [data-model.md](data-model.md), [contracts/](contracts/) and [quickstart.md](quickstart.md)
  are produced.
- The agent context file was not changed: `AGENTS.md` holds project rules, not
  per-feature context.

## Complexity Tracking

No constitution violations. The table records the non-obvious design choices so reviewers
and the `analyze` gate can check them.

| Choice | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| LiveView rejoin after a saved switch | Server-rendered `gettext` text without assigns is never re-sent by change tracking. | `push_navigate` loses unsaved input (FR-010); a full reload is forbidden (FR-003). |
| Test-only pseudo-language served by the e2e build | FR-011 must check every route, both server- and client-rendered text. | Lengthening only client strings would miss most of the UI; a shipped pseudo-locale would violate "test-only". |
| Per-language search document on `gallery_plan_texts` | Search must match the shown text (FR-008). | A per-language column on `gallery_plans` would need a migration for each new language. |
