# Implementation Plan: Design System Conformance Fixes Across All Screens

**Branch**: `feature/019-design-system-conformance-fixes-across` (feature id `019-design-system-conformance-fixes-across`; GitHub issue #39) | **Date**: 2026-12-10 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/019-design-system-conformance-fixes-across/spec.md`

## Summary

This feature brings every screen into line with the design system in `docs/system-design/`
(constitution v1.4.0, Principle VIII). It fixes each item of issue #39, or records the item as a
deliberate decision in `06-screens.md`. It also builds the minimal "Meus planos" screen at
`/plans` that operator answer Q1 asked for.

There is no schema change, no new dependency and no timing code change. The only new token is
`size.button-provider` (52 px). Decisions are R-01 – R-24 in [research.md](./research.md).

**Shared CSS** (`assets/css/app.css`):
- **Container** (R-01): `.gr-container` moves its padding outside the 1360 content box. At 1440
  the brand sits at x = 40 and the content is 1360 wide, on every screen including `/` and
  `/sign-in`.
- **Selected state** (R-02): one rule gives `bg.selected`, an accent border and
  `text.on-selected` to tool toggles, segmented options, pressed outline buttons, plan block
  selects, practice tool tabs, the speed control and the clip chips. The dead and conflicting
  rules are deleted.
- **Raw values** (R-03): the four blocks the issue names, plus the clip player block and the
  sign-in rules (Google button and sign-in layout, including the phone headline size), move to tokens and are wrapped in new `@tokens-only` markers. This extends the existing
  CI check (`stylesheet_tokens_test.exs`).
  - Mapping order: equal token, then nearest token in the scale, then token-bounded fluid
    `clamp()`, then named layout measures. A new token is added only for 52 px.
- **`.practice-button`** (R-04) is still referenced, so its uses migrate to `.secondary-button` /
  `.outline-button` and the class is deleted.
- **Component cleanup** (R-05 – R-08):
  - Tailwind utilities in `template_view` give way to component classes.
  - Leading `hero-play` / `hero-plus` icons go on the primary CTAs.
  - One `.field-label` style is added (caption, regular, tertiary).
  - The pt-BR display names become "Improviso" and "Ouvido".
  - Filter chips lose their category dots.

**Screens:**
- **Landing** (R-09):
  - The bento card no longer spans rows.
  - A 4th "install" fact, a "Planos prontos" section and nav link, a 5th FAQ item with a
    chevron, "01 02 03" step cards, and a hero-sized final CTA.
  - Unbuilt items are recorded as scope cuts.
- **Sign-in** (R-10, R-12):
  - The content is top-aligned under the header and aligned with the brand.
  - The legal links are underlined secondary text, and Prática uses a timer icon.
  - The Google button uses Google's neutral theme at 52 px.
- **Plan** (R-11, R-13 – R-15):
  - The sidebar and the action row move to the new `PlansLive` at `/plans`, which keeps every
    010 behaviour, including deleting the active plan.
  - Delete becomes a two-press in-place button.
  - `/plan` gets a "Meus planos" link and display-font week stats beside "Praticar hoje".
  - The week column grows, so all 7 days fit at 1440.
  - Empty days read "Livre / Descanso", and library chips pack into rows.
- **Practice** (R-16, R-17):
  - The title is "Sessão de hoje", with a meta line (weekday · blocks · minutes · "Editar plano")
    and a compact right-aligned progress bar.
  - Heroicon transport buttons, a 56 px "Iniciar" and a segmented speed control.
  - The clip chip shows only the name and the range.
  - A poster layer with an accent play button removes the red YouTube artifact.
- **Exercises and editor** (R-18, R-19):
  - The list gets a subtitle, a one-row filter bar (420 px search) and bordered rows.
  - The editor gets section cards, back/Cancel/Save at the top, a grid clip row, full-width
    3-column steppers and a preview with a mini block card and a "Material anexado" table.
- **Gallery** (R-20): the title "Galeria", a subtitle, and the empty-state pattern on
  `bg.surface`.

**Docs and tests:**
- **Docs** (R-21): `06-screens.md` routes match the router; the scope cuts, the `/plans`
  deviations and the sign-in / Google decisions are recorded; 03 §19 and §23 are updated; the
  token is added.
- **Tests** (R-22, R-23):
  - New: `design-conformance-layout.spec.ts` (container, 320/1440 overflow, 44 px targets, 7 days,
    the card stretch, one filter row, the selected state in both themes) and
    `plans_live_test.exs`.
  - The 010 `plans-*` e2e specs and their ExUnit counterparts move to `/plans`.
  - Pinned expectations are updated.

**Headless assumptions.** No human was available to ask, so each choice below records the
alternative it rejected.

- **Fluid display sizes keep `clamp()` with token bounds** (R-03). The hero title becomes
  `clamp(h1, 6.2vw, numeral)` and the facts become `clamp(hero, 9vw, timer)`.
  - *Rejected:* the spec's example of a fixed `font-size-numeral` for every clamp. A fixed 72 px
    hero title overflows at 320 (FR-025).
  - The spec's goal of no raw value is still met.
- **Layout measures without a scale token become named custom properties** in the commented
  "measures" block before each token block. Examples: the 420 px search, the 240 px progress and
  the sign-in column widths. This follows the `--exercise-row-identity-basis` precedent and is a
  justified Principle VIII violation (Complexity Tracking).
  - *Rejected:* new design tokens for single-screen widths. Constitution VIII lists colour, font
    size, radius, spacing and duration, not layout measures.
  - Media-query breakpoints stay literal, because CSS cannot read custom properties in media
    conditions. The test strips `@media` preludes.
- **The nav "Começar grátis" keeps its 017 reveal-on-scroll** (it is present in the nav, so
  FR-011 is met).
  - *Rejected:* an always-visible nav primary. It would put two primaries in view and break
    017's tested contract.
  - Recorded in `06-screens.md`.
- **"Planos prontos" renders the text and CTA, without plan cards.**
  - *Rejected:* querying team plans on the public, scope-less landing for decorative cards.
  - Recorded as a scope cut.
- **Design copy that names unbuilt features is adapted.** This affects `exercises.intro`,
  `gallery.intro`, `landing.plans.text` and `login.feature.practice.text`.
  - *Rejected:* using the design strings verbatim, which would advertise audio, tablature,
    fretboard and publishing.
- **Duplicate on `/plans` opens an in-row rename form for the copy** (010's "duplicate then
  rename").
  - *Rejected:* navigating to the copy, which leaves the list the user is managing.
- **`/plans` joins `live_session :plan`**, so `/plan` keeps its full-page leave guard.
  - *Rejected:* `live_session :frame`.
- **The empty-day key stays `plan.rest_day`** ("Descanso", the same value as the design's
  `plan.week.rest`), and a new key `plan.week.free` ("Livre") labels the day total.
  - *Rejected:* renaming the key, which would churn the tests for no visible change.
- **Progresso keeps `hero-chart-bar`**, the nearest Heroicon to `Login.dc.html`'s bar glyph.
  Prática changes to `hero-clock`.
  - *Rejected:* inline SVG, which AGENTS forbids in favour of `<.icon>`.
- **Red video artifact: a poster covers the embed until the first play.**
  - *Rejected:* `playerVars.controls: 0`, which changes the player behaviour that the 007/016
    timing specs cover.
- **The accent play button on the video overlay keeps an accent fill.** FR-019 calls for it
  explicitly, and it is the overlay's only action. This is a Principle VIII violation, justified
  in Complexity Tracking and recorded in `06-screens.md`.
  - *Rejected:* an outline play button, which diverges from the picture and loses contrast over
    video.

## Technical Context

**Language/Version**: The versions are pinned in `mise.toml` and the lockfiles, and none of them
changes:
- Elixir 1.20.5 on Erlang/OTP 28.5.0.9, with HEEx templates
- TypeScript, bundled by esbuild into `app.js`
- CSS through the Tailwind v4 CLI, keeping `@import "tailwindcss" source(none)`
- Node 24.23.0 for Vitest and Playwright

**Primary Dependencies**: Only existing ones.
- **Server:**
  - Phoenix ~> 1.8 (function components, `Layouts`)
  - Phoenix LiveView ~> 1.1: the new `PlansLive` plus the existing plan, practice, exercises,
    editor and gallery views; streams; `phx-hook`
  - Ecto and Gettext
  - Heroicons v2.2.0 through `<.icon>` / `hero-*`
- **Untouched:** Oban, Req and the Google OAuth flow.
- **Client:** the existing hooks (`PlanBoard`, `PracticeEngine`, `ClipPreview`,
  `TwoPressDelete`, which is generalised) and `Intl.DateTimeFormat`.
- **Browser tests:** `@playwright/test` 1.65.2 (pinned to the image's version) and
  `@axe-core/playwright` in `e2e/`.
- **No new Hex or npm package** (R-24).

**Storage**: PostgreSQL 18, run locally and in tests as the Docker Compose service `db`:
- `compose.yaml`, port 5432 on localhost
- a `pg_isready` healthcheck, so `docker compose up --wait` returns only when the database
  accepts connections
- `psql`, `pg_dump` and `pg_restore` run via `docker compose exec db`

There is no migration and no schema change. `/plans` reads through a new aggregate query,
`Plans.list_plan_rows/1`, over the existing `plans` and `plan_blocks` tables
([data-model.md](./data-model.md) §2). Nothing new is stored in IndexedDB.

**Testing**: The entry points are `mix precommit` and `scripts/check.sh`
([quickstart.md](./quickstart.md)).
- **ExUnit** against the compose `db`:
  - New: `plans_live_test.exs` and `list_plan_rows` cases.
  - New stylesheet assertions in `stylesheet_tokens_test.exs`.
  - Updated: `plan_live_test`, `plans_logging_test`, `landing_test`, `page_controller_test`,
    `exercises_live_test`, `exercise_editor_live_test`, `exercise_components_test`,
    `gallery_live_test`, `catalog_test`, `catalog_coverage_test`, `navigation_test`,
    `design_tokens_test`.
- **Vitest:** `two_press_delete`, `practice_render`, `practice_material`, `clip_view`,
  `plan_render` and `catalog`.
- **Playwright 1.65.2:**
  - New: `e2e/tests/design-conformance-layout.spec.ts` and `e2e/support/container.ts`.
  - The 10 `plans-*` specs and `support/plans.ts` are retargeted to `/plans`.
  - Updated: `plan-screen`, `plan-a11y`, `landing`, `sign-in-screen`, `practice-screen`,
    `practice-midnight`, `practice-leave`, `exercises-list`, `exercises-editor`,
    `templates-readonly`, `gallery-copy-*`, `theme`, `audit-label-inset`, `support/inset.ts`
    and `support/screens.ts`.

**Target Platform**: The same as 001–018:
- a Linux container (`mix release`) on one node with managed PostgreSQL
- current desktop, tablet and phone browsers, 320–1920 px wide
- CSS features used: `calc()` with custom properties, CSS grid, `counter(…, decimal-leading-zero)`,
  `:has()` (already in use), and the `details[open]` selector. All of these work in the
  evergreen browsers; CI runs Chromium.

**Project Type**: A web application. It is a single Phoenix project at the repository root:
- server in `lib/`
- client TypeScript in `assets/js/`
- styles in `assets/css/`
- browser tests in `e2e/`

**Performance Goals**:
- `/plans` lists up to 100 plans in one query and one render. The existing
  `plans-performance.spec.ts` budget (each action answers within 2 s with 50 plans) applies
  unchanged on `/plans`.
- No new font, image or request on any other page. The icons come from the bundled Heroicons
  CSS.
- The practice render budget (`practice-performance.spec.ts`) is unchanged.

**Constraints**:
- **Behaviour unchanged.** Timer, metronome, clip control timing, the offline queue and the
  practice facts are not modified (Principles I and III, FR-025).
- **Every 010 rule is preserved on `/plans`:** request ids, idempotency, the 100-plan limit,
  not-found handling, delete of the active plan, and practice-history preservation.
- **Accessibility:** WCAG 2.x AA, 44 px targets, visible focus, state not shown by colour alone,
  reduced motion, and 320–1920 px with no horizontal page scroll.
- **Catalogs:** every string comes from Gettext or the JSON catalogs, in pt-BR and en.
- **Stylesheet:**
  - No colour literal except the documented Google pair.
  - No raw `px`, `rem`, `em`, `ms` or `s` in any `@tokens-only` block.
  - `assets/css/tokens.css` stays byte-identical to `docs/system-design/tokens.css`.
- **Assets:** no inline `<script>`, and only the `app.js` / `app.css` bundles.

**Scale/Scope**: The constitution target (1 node, ≤ 1,000 users, 100 concurrent) is unaffected.
This feature touches:
- **1 new LiveView:** `plans_live.ex`.
- **About 12 server modules:**
  - the router and `navigation.ex`
  - `plans.ex` (`list_plan_rows/1`)
  - `plan_live.ex`, `practice_live.ex`, `exercises_live.ex`, `exercise_editor_live.ex` and
    `gallery_live.ex`
  - `plan_components.ex`, `exercise_components.ex`, `gallery_components.ex`, `layouts.ex` and
    `page_html.ex`
  - the `landing` and `sign_in` templates
- **About 8 TypeScript files:**
  - `two_press_delete.ts` and `plan/render.ts`
  - `practice/render.ts`, `practice/engine.ts` and `practice/material.ts`
  - `clip_player/view.ts`
  - the two locale files
- **About 30 CSS rule groups and 6 new token blocks** in `app.css`, plus 2 token files and the
  copy in `docs/system-design`.
- **About 45 Gettext ids and 2 client keys.**
- **3 design docs.**
- **About 25 test files.**

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.4.0, evaluated before research and again after the Phase 1 design. The result
did not change: **PASS**, with two justified violations of Principle VIII recorded in Complexity
Tracking (named layout measures in `app.css`, and the accent-filled overlay play button).

- [x] **I. Practice never stalls.** The practice changes are presentational only: the header
  meta, the icons, the button sizes, the speed control styling, the clip chip text and the
  video poster. The timer, metronome, offline queue and fact outbox are untouched. The poster
  only covers the embed before the first play, and Play calls the same controller method.
  Quickstart § 6 reruns the offline and timing specs.
- [x] **II. Durable data on the server, timing and audio on the device.**
  - `/plans` is server-rendered LiveView over the existing owner-scoped `Plans` functions.
  - The new `list_plan_rows/1` filters by `scope.user`, and an ExUnit ownership case proves that
    another user's plans never appear.
  - No timing or audio work moves to the server, and no per-event round trip is added.
- [x] **III. Timing and audio accuracy (NON-NEGOTIABLE).** N/A for new limits: this feature does
  not change any metronome, timer, tuner or clip-timing code, and `youtube_adapter.ts`
  `playerVars` are unchanged (R-17). The existing automated limit checks
  (`practice-metronome-timing`, `clip-player-real`, `practice-timer`) stay in the gate and must
  pass unchanged.
- [x] **IV. Privacy and untrusted content.**
  - Plan names on `/plans` are rendered as plain text with `data-user-data`.
  - The "Copiado de" tag shows only the stored provenance (the team author). No email and no
    other user's data is shown.
  - No log line gains plan names. `plans_logging_test` covers the moved events.
- [x] **V. Accessible and bilingual by construction.**
  - Every new control has a catalog accessible name. Row actions carry the plan name.
  - Targets are ≥ 44 px, and the selected state is carried by ARIA as well as colour.
  - Field labels stay associated. The contrast of `text.on-selected` on `bg.selected` and of
    `text.tertiary` labels is checked in both themes.
  - Icons are `aria-hidden`. The two-press delete cancels on Escape or blur.
  - Reduced motion covers the chevron and the selected-state transitions.
  - Every new string is in pt-BR and en ([contracts/catalog-keys.md](./contracts/catalog-keys.md)).
  - Playwright asserts 320 and 1440 with no overflow.
- [x] **VI. Agnostic specs, technical decisions in the plan; simplest solution.**
  - `spec.md` stays technology-free, and the technical choices are here and in `research.md`.
  - It reuses the existing test mechanism for the CI check, the existing two-press hook and the
    existing `Plans` functions.
  - It adds one token, one read query and one LiveView. No component library, no generator and
    no dependency.
- [x] **VII. Autonomous development by default.**
  - Built by the autonomous pipeline.
  - Every acceptance scenario maps to an ExUnit, Vitest or Playwright check
    ([quickstart.md](./quickstart.md) §§ 2–5).
  - The picture comparisons are listed for pre-merge manual verification (§ 7).
  - Every rule is verifiable from spec, plan and tasks.
- [x] **VIII. Design system conformance.**
  - Every screen change follows `docs/system-design/`: the pictures and sources for layout, and
    the numbered docs for rules.
  - Styles consume `--gr-*` tokens. The new token goes through `tokens.json` → `tokens.css`.
    Every rule of the screens this feature changes (including all sign-in and landing rules) sits
    in a `@tokens-only` block. The only literals left are the named layout measures (widths and
    heights, never font size, radius, spacing, colour or duration), a justified violation in
    Complexity Tracking.
  - The selected state is unified, and the accent fill is kept for primary actions. The overlay
    play button that FR-019 calls for is the one other accent fill, a justified violation in
    Complexity Tracking, also recorded in `06-screens.md`.
  - The new `/plans` screen and every deviation are recorded in `06-screens.md` and
    `03-domain-components.md` in this PR: the `/plans` deviations, the landing cuts, the
    Google-button and sign-in decisions, and the copy adaptations.
  - The Playwright layout specs automate the measurable parts.
- [x] **Technology Stack.**
  - Elixir + Phoenix, with plans kept in the `Plans` context.
  - LiveView for the CRUD screen `/plans`.
  - The practice engine stays a TypeScript LiveView hook with `phx-update="ignore"`.
  - Gettext plus the client catalog, in PT and EN.
  - PostgreSQL via compose.
  - Oban and OAuth are untouched.
  - No deviation and no amendment.
- [x] **Repository language.** All artifacts of this feature are in en-US. Portuguese appears
  only as catalog values and expected test strings.
- [x] **Quality gates: automated tests.** The server domain logic (`list_plan_rows/1`) and
  `PlansLive` have ExUnit tests. The client changes to the practice engine, the hooks and the
  plan render have Vitest tests that include the spec's acceptance scenarios. Playwright covers
  FR-024's measurable parts.
- [x] **Quality gates: PR review of accessibility, data exposure and design conformance.** The
  checklist is in [contracts/ui-contract.md](./contracts/ui-contract.md) § 12. The data-exposure
  review covers the `/plans` rows: name, summary and team provenance only.
- [x] **Timing/audio features demonstrate the Principle III limits.** N/A: no timing or audio
  behaviour changes (see III). The existing limit specs are rerun unchanged (quickstart § 6).
- [x] **Tooling declared in `.autonomous.toml`.** No new tool:
  - Elixir, Erlang and Node from `mise.toml`
  - PostgreSQL 18 from `compose.yaml`
  - Playwright 1.65.2 Chromium already declared
- [x] **Spec Kit / constitution integrity.** `specify init --force` is not run, and `.specify/`
  is untouched.
- [x] **Human-only verification kept out of task lists.** The 1440 picture comparison, the 320
  check, the light-theme spot check and the screen-reader listen go under
  `### Pre-merge manual verification` in `tasks.md`, with results recorded in the PR.
  Everything measurable is automated.
- [x] **Wave 006 gallery gate.** N/A: this feature changes only the gallery's header copy and
  empty-state styling. Nothing is published and there is no new public exposure.

## Project Structure

### Documentation (this feature)

```text
specs/019-design-system-conformance-fixes-across/
├── plan.md              # This file
├── research.md          # Phase 0: code facts + decisions R-01 – R-24
├── data-model.md        # Phase 1: the new token, the /plans read model, view states, category display
├── quickstart.md        # Phase 1: validation guide (ExUnit, Vitest, Playwright, unchanged-behaviour reruns, manual list)
├── contracts/
│   ├── ui-contract.md   # routes, DOM ids/classes/ARIA, layout measurements, stylesheet contract, a11y checklist
│   └── catalog-keys.md  # changed/new/removed Gettext ids and client keys, pt-BR and en
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks; not created here)
```

### Source Code (repository root)

```text
lib/guitar_ritual/
└── plans.ex                         # + list_plan_rows/1 (owner-scoped aggregate; reuses the list_plans sort)

lib/guitar_ritual_web/
├── router.ex                        # + live "/plans", PlansLive, :index in live_session :plan
├── navigation.ex                    # :plan destination live_views: [PlanLive, PlansLive]
├── live/
│   ├── plans_live.ex                # NEW: My plans (§23 rows, actions, two-press delete, empty state)
│   ├── plan_live.ex                 # sidebar/action row/delete dialog and their events removed; #plan-my-plans
│   ├── practice_live.ex             # heading copy; /plan#plan-list → /plans
│   ├── exercises_live.ex            # intro, one-row filters, sr-only search label, no category label
│   ├── exercise_editor_live.ex      # top back/cancel/save, section cards, field-label
│   └── gallery_live.ex              # intro subtitle
├── components/
│   ├── layouts.ex                   # public/1 drops the 1240 cap and centring for sign-in; landing nav #plans
│   ├── plan_components.ex           # plan_list/1 removed; plan_header stats/link/icon; name_form reused by /plans; library field-label
│   ├── exercise_components.ex       # category_chip marker attr; template_view classes; clip grid; steppers; summary block + material table
│   ├── gallery_components.ex        # empty-state pattern
│   └── landing_components.ex        # question/1 chevron icon
├── controllers/
│   ├── page_html.ex                 # agreement link styling hooks unchanged; feature icons
│   └── page_html/{landing,sign_in}.html.heex   # facts 4, #plans section, FAQ 5, closing CTA; sign-in layout/icons
└── landing_catalog.ex               # new landing msgids

assets/js/
├── two_press_delete.ts              # data-delete-event / payload generalisation (exercise default unchanged)
├── plan/render.ts                   # empty-day "Livre"; no markup change to block rows
├── practice/render.ts               # header meta + edit link + compact progress; hero icons; practice-button → outline
├── practice/engine.ts               # rest-day/choose-day buttons → secondary-button
├── practice/material.ts             # clip chip: name + interval only
├── clip_player/view.ts              # poster layer + accent play button (design layout)
└── i18n/locales/{pt-BR,en}.json     # category renames, plan.week.free, practice.header.edit_plan

assets/css/
├── app.css                          # container, selected rule, 6 new @tokens-only blocks, field-label, plans rows,
│                                    # landing/sign-in/plan/practice/exercises/gallery rules; .practice-button/.block-toggle/.plan-list-* removed
└── tokens.css                       # + --gr-size-button-provider (copy of docs/system-design/tokens.css)

docs/system-design/
├── tokens.json, tokens.css          # + size.button-provider
├── 01-foundations.md                # breakpoints note
├── 03-domain-components.md          # §19 Google neutral theme + layout; §23 deviation note
└── 06-screens.md                    # routes from router (2026-12-10), /plans built + deviations, landing cuts, decisions

priv/gettext/default.pot, {pt_BR,en}/LC_MESSAGES/default.po   # per contracts/catalog-keys.md

test/guitar_ritual/plans/management_test.exs                   # list_plan_rows/1 cases
test/guitar_ritual_web/
├── live/plans_live_test.exs         # NEW
├── live/{plan_live,exercises_live,exercise_editor_live,gallery_live}_test.exs   # updated
├── plans_logging_test.exs, landing_test.exs, controllers/page_controller_test.exs,
├── exercise_components_test.exs, catalog_test.exs, catalog_coverage_test.exs, navigation_test.exs
└── stylesheet_tokens_test.exs, design_tokens_test.exs          # new blocks, selected rule, practice-button, Google pair, token

assets/test/                         # two_press_delete, practice_render, practice_material, clip_view, plan_render, catalog

e2e/
├── support/container.ts             # NEW brand-x / content-box helpers
├── support/{plans,screens,inset}.ts # retargeted to /plans; /plans in SCREENS + isGated; practice-button scope
└── tests/
    ├── design-conformance-layout.spec.ts                       # NEW
    ├── plans-{a11y,create,delete,duplicate,leave,limits,list,performance,practice,two-tabs}.spec.ts   # moved to /plans
    └── {plan-screen,plan-a11y,landing,sign-in-screen,practice-screen,practice-midnight,practice-leave,
         exercises-list,exercises-editor,templates-readonly,gallery-copy-again,gallery-copy-resilience,
         gallery-copy-flow,theme,audit-label-inset}.spec.ts      # updated expectations
```

**Structure Decision**: The single Phoenix project at the repository root stays as it is.
- **Server:**
  - `lib/guitar_ritual/plans.ex` gets one read function.
  - The LiveViews are in `lib/guitar_ritual_web/live/`; one new one, `plans_live.ex`.
  - Components are in `lib/guitar_ritual_web/components/`.
  - Controllers and templates are in `lib/guitar_ritual_web/controllers/`.
- **Client code:** `assets/js/`, with tests in `assets/test/`.
- **Styles:**
  - `assets/css/app.css`
  - `assets/css/tokens.css`, a copy of `docs/system-design/tokens.css`
- **Catalogs:** `priv/gettext/` and `assets/js/i18n/locales/`.
- **Server tests:** `test/guitar_ritual/` and `test/guitar_ritual_web/`.
- **Browser tests:** `e2e/tests/` and `e2e/support/`.
- **Design docs:** `docs/system-design/`.
- **Not added:** a context, a migration or a dependency.

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| **VIII raw values outside `tokens.css`:** named layout measures declared as `px` custom properties in the commented "measures" declarations of `app.css` — `--exercise-search-measure` 420, `--practice-progress-measure` 240, the sign-in column widths 380 / 360 / 440, the landing measures (top-bar height, fret-line spacing) and the existing `--exercise-row-identity-basis` 240. | They are single-screen widths and heights taken from the screen sources. They are not on any token scale, and each is used by one rule. They are never used for font size, radius, spacing, colour or duration; the token test (T009) asserts this, and every rule that consumes them sits inside a `@tokens-only` block. | Adding each width to `tokens.json` would put one-screen layout values into the shared design token set, which the token docs reserve for reusable scales, and would bloat it with values no other screen can reuse. Snapping them to the nearest size token (e.g. `container-narrow`, `text-measure`) breaks the picture's layout (FR-020, FR-024). |
| **VIII accent fill on a non-primary control:** the circular play button on the practice video overlay (FR-019, R-17) is accent-filled, while the page's primary action is "Iniciar". | `Sessao.dc.html` draws it accent-filled, and it is the only action on the video poster that the user must find over arbitrary video imagery. It is not a selectable control, so the selected-state rule does not apply. Recorded in `06-screens.md` (T060). | An outline or selected-style button over the poster loses contrast against video thumbnails and diverges from the screen picture. Hiding the button and relying on "Iniciar" alone removes the in-player play affordance the design specifies. |

These other design choices go beyond the minimum, but none of them violates the constitution:

- **A new screen (`/plans`) inside a conformance fix.** Operator answer Q1 requires it. It reuses
  the 010 context functions, the `name_form/1` component and the two-press hook, so the only new
  server logic is `list_plan_rows/1`.
- **Generalising `two_press_delete.ts`** instead of keeping the plan `<dialog>`. §23 specifies
  the in-place pattern, and the spec adopts it. The exercise path keeps its default event and is
  covered by the existing Vitest.
- **Six new `@tokens-only` blocks, and stripping `@media` preludes in the token test.** This is
  what makes FR-004's "CI-runnable check" real. The `@media` preludes have to be stripped
  because breakpoints cannot be custom properties.
- **Named layout measures** instead of new design tokens: see the first Complexity Tracking row
  (R-03).
- **Existing test expectations change on purpose.** Each change traces to an FR through the
  research decision named:

  | Changed expectation | Decision |
  |---|---|
  | The "no `/plans` link" assertion | R-13 |
  | 3 facts and 4 FAQ items, no `#plans`, the forbidden "galeria" / "plano pronto" terms | R-09 |
  | The centred sign-in at ≤ 1120 px | R-10 |
  | The `#practice-day` date text | R-16 |
  | `.clip-pick-selected` | R-17 |
  | The `dl#summary-material` element | R-19 |
  | The sidebar selectors in the 010 specs | R-13 |
