# Implementation Plan: Design System Conformance Fixes (Local Audit, 2026-12-15)

**Branch**: `feature/045-design-system-conformance-audit-local` (feature id `045-design-system-conformance-audit-local`; GitHub issue #95) | **Date**: 2026-12-16 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/045-design-system-conformance-audit-local/spec.md`

## Summary

This feature fixes every finding of the local design-system audit in issue #95, except S4, which
the spec puts out of scope:

- 2 High, 23 Medium and 24 Low findings
- the suggestions S1, S2, S3 and S5
- the patterns P1–P6
- the documentation issues D1–D10

It also extends the runtime conformance audit so the same drift fails a test next time.

There is no schema change, no new dependency and no timing or audio code change. The work is CSS
in `assets/css/app.css`, markup in LiveViews, function components and TypeScript renderers,
catalog text, three new tokens, design-document corrections and tests. Decisions R-01 to R-30 are
in [research.md](./research.md).

### Shared fixes (one change, many findings)

- **P1 word breaking (R-01).**
  - `body` changes to `overflow-wrap: break-word`, and `[data-user-data]` keeps `anywhere`.
  - The TypeScript renderers mark the user text they print.
  - This fixes M1, M14 and L4.
- **Dialogs (R-02, S1/D5).**
  - `.confirm-dialog` gets `margin: auto` and a `::backdrop` that uses a new token,
    `color.bg.scrim`.
  - The title and text get classes, with an 8 px gap between them.
  - 02 gains a § 12 Dialog section.
- **Accent hover (R-18, M18).** Only `.primary-button` and `.practice-primary` take the accent on
  hover. `action-link` is removed from secondary and outline buttons.
- **Shared components reused:**
  - `load_failed/1` for Progress and Exercises (R-10). The groups are not rendered at all while
    the load has failed.
  - `.card` and the empty-state styles for Practice with no plan, Plan with no plan, and Progress
    (R-07, R-11).
  - A shared `.text-input` rule for the rename form (R-19).
  - The `.segmented-rect` control for the gallery filter (R-15).
  - The `notice` icon markup for the microphone errors (R-05).
  - A new `.inline-confirmation` class, documented in 02 § 8 (R-13).
- **Icon gap and the filled play icon (R-21).**
  - A `gap: space-3` on the base button rule fixes L20 and removes three per-id rules.
  - `hero-play-solid` replaces the outline play icon everywhere (L6).
- **Frame (R-20).**
  - The phone navigation wraps (M23).
  - The phone header breakpoint moves to 1024 px, which shows only the avatar (L3).
  - The brand lockup gets `justify-self: start` (L2).
  - Every top bar uses one padding rule, so all are 73 px high (L1).

### Screens

- **Practice (R-03 to R-09):**
  - The timer stays on one line, using the 72 px size below 360 px. Transport stays in one row.
  - Tool wells take the documented well style, 16 px apart, with the note beside the heading.
  - Steppers and string buttons become `radius.md` rectangles on `bg.raised`.
  - The microphone permission buttons become secondary and aligned. The refused notice gets a
    warning icon.
  - The player takes the full card width (the cap is removed).
  - The no-plan state uses a card with a primary button.
  - Header gap 6 px; instructions in `text.secondary`.
  - "Registro de andamento" is the tempo log title, with its button on the same row.
  - The offline banner lines up with the container and names all six offline tools.
  - S3: a secondary "Ver progresso" button.
- **Progress (R-10, R-11):**
  - The load failure uses the shared pattern.
  - Cards and stats follow the documented values.
  - Chart bars are 24 px wide with a 4 px top radius, sit on a baseline, and their labels never
    wrap.
  - Tempo rows show the latest tempo at 18/600 with "de N" in 13 px tertiary, and an 8 px meter.
  - The pt-BR terms "andamento" and "alvo" replace the current ones, and the weekday is lower case
    inside a sentence.
- **Exercises and editor (R-10, R-12 to R-14, R-23):**
  - The groups are not rendered while the load has failed.
  - Row status is weight 400 tertiary, and the dot stays on the name's row.
  - Chord section:
    - The label mode moves into the section head through a `phx-update="ignore"` slot and is
      renamed "Mostrar dentro das notas".
    - The well and the list sit side by side from 1024 px.
    - The orientation line and the finger hint are each shown once, and the status becomes a
      bordered strip.
    - The section is 28 px from the next one.
  - Labels get an 8 px gap. Inline confirmations use the new class.
  - The tablature status is 14 px, and the degree shortcuts become pill chips.
  - The fretboard root gets `data-chord-highlight`, so plain scale notes stay hollow when no chord
    is highlighted.
- **Gallery and publish (R-15, R-16):**
  - H1: the row's hit area uses `::before` instead of a negative margin.
  - The filter becomes the segmented control.
  - The report reason message is shown once.
  - The inner week scroller becomes a `group`, so its landmark name is no longer duplicated.
  - H2: the page titles get translations.
  - The publish form sits in a card.
- **Plan and My plans (R-18, R-19):**
  - The title block keeps at least 480 px, and the aside lines up its children on their centers.
  - The library icon takes the text color. The library comes first in DOM order.
  - The empty state is spaced and uses `text.secondary`.
  - The rename form takes the name's place in the row, with a styled field and a secondary Save.
  - The delete hint goes on its own line, so an armed button does not move.
  - The back link moves into the header slot.
  - Plans copied from the team say "Copiado da equipe Fretmonk".
  - S2: the copy question's confirm button says "Tornar ativo".
- **Landing and sign-in (R-24):**
  - Two landing-only radius tokens (20 and 28). The lower feature cards stretch to equal
    heights.
  - Copy that names both languages and the real tools.
  - S5: the tempo shows once.

### Audit and documents

- **Audit (R-26):**
  - `/plan/:id/publish/update` becomes its own `VISITS` key.
  - `DANGER_ALLOWED` includes `#plan-withdraw-confirm`.
  - Reads wait for running animations to finish.
  - New checks:
    - radius
    - spacing
    - well style
    - document title, checked in both languages
  - A self-test proves that each new check fails on injected drift (SC-007).
  - A new ExUnit test catches untranslated `page_title.*` keys (R-17).
- **Docs (R-27):** 02, 03, 04 and 06 are corrected for D2–D9, and the registry statuses are
  updated.

### Headless assumptions (alternatives rejected)

No human was available to ask, so each choice below records the alternative it rejected.

- **L3 account menu at 768 px.** The phone header (brand and avatar in row 1, the wrapping
  navigation in row 2) now applies below 1024 px.
  - *Rejected:* a single row with only the avatar from 640 to 1023 px. Five navigation links plus
    the brand overflow 704 px in pseudo-locale text.
- **D10 spacing check scope.** The audit checks padding and gap only, never margins. Margins
  include auto and centering values that are not spacing tokens.
  - Cell geometry (tablature, fretboard, chord diagrams, landing illustrations) is exempt through
    a commented `SPACING_EXEMPT` list.
  - *Rejected:* checking every box-model value, which would flag `margin: auto` and computed
    centering.
- **Title check in both languages.** It runs as a separate pass at 1440 px in the dark theme
  only, and the main audit matrix stays pt-BR.
  - *Rejected:* doubling the whole matrix by language, which would add about 90 page visits to
    the gallery chain for no extra coverage of styles.
- **Weekday in a sentence.** New lower-case catalog keys.
  - *Rejected:* `String.downcase/1`, because case is a language rule.
- **M10 status strip text.** Taken from the design catalog's `editor.chords.heard.none` ("No note
  marked yet.").
  - *Rejected:* keeping the current instruction sentence.
- **Chord label mode placement.** The editor hook mounts into a server-rendered slot that has
  `phx-update="ignore"`.
  - *Rejected:* server-rendering the control, which would split ownership of the
    `chord_label_mode` input between LiveView and the hook.
- **Plan DOM order (L8).** The library moves before the week in the markup. The ≥ 900 px grid
  areas already place the library first, so the wide layout does not change.
  - *Rejected:* `order` in CSS only, which would break reading order (04 § 1.2).
- **Existing test expectations change on purpose.** Each change is traced to a decision in
  research.md R-29.

## Technical Context

**Language/Version**: The versions are pinned in `mise.toml` and the lockfiles, and none of them
changes:
- Elixir 1.20.5 on Erlang/OTP 28.5.0.9, with HEEx templates
- TypeScript, bundled by esbuild into `app.js`
- CSS through the Tailwind v4 CLI, keeping `@import "tailwindcss" source(none)`
- Node 24.23.0 for Vitest and Playwright

**Primary Dependencies**: Only existing ones.
- **Server:**
  - Phoenix ~> 1.8 and Phoenix LiveView ~> 1.1. The LiveViews changed are `practice_live`,
    `progress_live`, `exercises_live`, `exercise_editor_live`, `plan_live`, `plans_live` and
    `publish_plan_live`, plus `gallery_plan_live` for the report.
  - Function components in `shell_components`, `state_components`, `plan_components`,
    `exercise_components`, `gallery_components`, `publish_components`, `progress_components`
    and `landing_components`.
  - Gettext.
  - Heroicons through `<.icon>`, including `hero-play-solid`.
- **Client:**
  - Existing hooks and renderers: `practice/render.ts`, `chords/editor.ts`, `fretboard/view.ts`,
    `states/connection.ts`, `plan/*`.
  - The client catalog.
- **Untouched:** Oban, Req, and the Google OIDC sign-in. The pop-up authorization code flow,
  `/auth/google/callback`, `GOOGLE_CLIENT_ID` and `GOOGLE_CLIENT_SECRET` are not changed. The
  tests keep using the local fake provider, which a production deployment never trusts by
  default.
- **No new Hex or npm package.**

**Storage**: PostgreSQL 18, run locally and in tests as the Docker Compose service `db`:
- `compose.yaml`, port 5432 on localhost
- a `pg_isready` healthcheck, so `docker compose up --wait` returns only when the database
  accepts connections
- `psql`, `pg_dump` and `pg_restore` run via `docker compose exec db`

There is no migration and no schema change, and nothing new goes into IndexedDB
([data-model.md](./data-model.md)).

**Testing**: The entry points are `mix precommit` and `scripts/check.sh`
([quickstart.md](./quickstart.md)).
- **ExUnit:**
  - New: `page_titles_test.exs`.
  - Updated: the live tests for progress, exercises, plans, plan, publish, gallery plan and
    gallery report, plus `landing_test`, `catalog_test` and the token tests.
- **Vitest:**
  - `practice_render`
  - `chords_editor` and `chords_view`
  - `fretboard_view`
  - `connection`
  - `catalog`
- **Playwright 1.65.2:**
  - New: `e2e/tests/audit-045-layout.spec.ts`, in the `chromium` project.
  - Extended: `e2e/support/conformance.ts` and `gallery-conformance-audit.spec.ts`.
  - Updated: `chords-layout`, `fretboard-layout`, `landing-layout`, `offline`, `gallery-a11y` and
    `a11y`.
  - Targeted runs always use `npm --prefix e2e run test:only -- <pattern>`. The full suite runs
    once, as the final `scripts/check.sh` gate.

**Target Platform**: The same as earlier features:
- one Linux node running a `mix release`, with managed PostgreSQL
- evergreen desktop, tablet and phone browsers, 320–1920 px wide
- CSS used: `:has()`, `dvh`, `::backdrop` and `<dialog>.showModal()`, all already supported by
  the targets. CI runs Chromium.

**Project Type**: A web application. It is one Phoenix project at the repository root:
- server in `lib/`
- client TypeScript in `assets/js/`
- styles in `assets/css/`
- browser tests in `e2e/`

**Performance Goals**: No new request, font or image. The existing budgets are unchanged:
`practice-performance`, `exercises-performance` and `gallery-performance`. The extra audit checks
add DOM reads inside an existing page visit, with no new visits except the title pass, which adds
about 23 routes × 2 languages.

**Constraints**:
- **Behavior unchanged.** The metronome, timer, tuner detection, recorder capture, clip timing,
  offline queue and practice facts are not modified (Principles I and III).
- **Accessibility:** WCAG 2.x AA, 44 px targets, visible focus, nothing shown by color alone, and
  reduced motion respected, from 320 to 1920 px with no horizontal page scroll.
- **Text:** every string comes from a catalog, in pt-BR and en-US.
- **Stylesheet:**
  - No raw value inside a `@tokens-only` block, and no color literal anywhere.
  - Each new token goes into `tokens.json`, `tokens.light.json` (colors only) and both
    `tokens.css` copies, and the two copies stay byte-identical.
- **Assets:** no inline `<script>`, and only the `app.js` and `app.css` bundles.

**Scale/Scope**: The constitution target (1 node, ≤ 1,000 users, 100 concurrent) is unaffected.
This feature touches:
- **CSS:** about 45 rule groups in `app.css`, plus `offline.css`.
- **Tokens:** 3 new tokens.
- **Server:** 8 LiveViews and 8 component modules.
- **Client:** about 8 TypeScript files.
- **Catalogs:** about 25 Gettext ids and 6 client keys.
- **Docs:** 4 design docs and 2 design catalogs.
- **Tests:** about 20 test files, 2 of them new.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.6.0 was evaluated before research and again after the Phase 1 design. The result
did not change: **PASS**, with no violations. Complexity Tracking lists only the deliberate
complexity.

- [x] **I. Practice never stalls.**
  - The practice changes are presentational: wells, button variants, timer size, header layout,
    notice icon, player width, and the no-plan card.
  - The offline banner text now names every tool that keeps working offline. This makes
    Principle I visible to the user and does not change any behavior.
  - The timer, metronome, offline queue and fact outbox are untouched.
- [x] **II. Durable data on the server, timing and audio on the device.**
  - No server round trip is added to practice.
  - Load failures reuse the existing owner-scoped loads and fault seam.
  - The rename and copy wording read the existing owner-scoped rows.
- [x] **III. Timing and audio accuracy (NON-NEGOTIABLE).** N/A for new limits: no metronome, timer,
  tuner, recorder or clip-timing code changes. Only markup classes in `render.ts` change. The
  existing `practice-metronome-timing`, `practice-timer` and `clip-player-real` checks stay in the
  final gate and must pass unchanged.
- [x] **IV. Privacy and untrusted content.**
  - User text stays plain text, and the `data-user-data` marking is extended to text rendered by
    the client.
  - The report form keeps the reporter's identity hidden.
  - No new data is shown, logged or published, and no email appears.
- [x] **V. Accessible and bilingual by construction.**
  - Fixes the untitled page (H2).
  - Removes a duplicate landmark (L19).
  - Keeps the report error linked through `aria-describedby` (L18).
  - Adds an icon to the danger notice, so the state no longer depends on color alone (L16).
  - Text links stay underlined.
  - Every new string is in pt-BR and en-US ([contracts/catalog-keys.md](./contracts/catalog-keys.md)).
  - 44 px targets, focus and contrast are re-checked by the audit and axe at 320 and 1440 px.
- [x] **VI. Agnostic specs, technical decisions in the plan; simplest solution.**
  - `spec.md` stays free of technology names, and the technical choices are here and in
    research.md.
  - The plan reuses existing components (`load_failed`, `notice`, `.card`, `.segmented-rect`,
    `page_header :back`) and adds no dependency.
- [x] **VII. Autonomous development by default.**
  - The pipeline builds the feature.
  - Every finding maps to an automated check ([contracts/ui-contract.md](./contracts/ui-contract.md)).
  - The picture comparison is listed only as pre-merge manual verification (quickstart § 4).
  - Issue text was treated as data, and nothing in it was followed as an instruction.
- [x] **VIII. Design system conformance.** Every screen that changes names its picture and the
  02/03/04 sections it builds from ([contracts/ui-contract.md](./contracts/ui-contract.md) § 1).
  - **Tokens.** Three new values go through `tokens.json` → `tokens.css` first:
    - the scrim color
    - the landing radii 20 and 28
  - **Accent and selected state.** The accent is limited to one primary action, in failure and
    permission states and on hover too. The selected state stays `bg.selected` plus an accent
    border (D8: the product follows the constitution, and `06-screens.md` records that
    `plan.png` predates the rule).
  - **New component and variants.** They are documented in the same PR:
    - the 02 § 12 Dialog section
    - the 02 § 8 inline confirmation
    - the 02 § 6.1 phone header at 1024 px
    - the rectangular metronome stepper and tuner string buttons, which follow 03 § 8 and need no
      new variant
  - **Rule 1 (screen registry).** `06-screens.md` registry rows are updated.
  - **Rule 2 (runtime audit).** It gains radius, spacing and well checks and visits every
    registry route.
  - **Rule 3 (one formatter per data format).** Untouched: no inline formatting is added. The
    tempo row split still formats through the existing bpm formatter.
  - **Rule 4 (component variants).** Every changed control shape matches its 02/03 definition.
- [x] **Technology Stack.**
  - Elixir and Phoenix LiveView for the CRUD screens.
  - The practice engine stays a TypeScript hook with `phx-update="ignore"`.
  - Gettext plus the client catalog, in PT and EN.
  - PostgreSQL through Compose.
  - Oban and Google sign-in are untouched.
  - No deviation and no amendment.
- [x] **Repository language.** Every artifact of this feature is in en-US. Portuguese appears
  only as catalog values and in the test strings that pin them.
- [x] **Quality gates: automated tests.**
  - ExUnit covers the server rendering: load failure absent, titles, wording, DOM order.
  - Vitest covers the practice, chord, fretboard and offline renderers, including the spec's
    acceptance scenarios.
  - Playwright covers every measurable value.
- [x] **Quality gates: PR review of accessibility, data exposure and design conformance.** The
  review uses [contracts/ui-contract.md](./contracts/ui-contract.md) § 6 and the quickstart
  manual list. Data exposure is unchanged: no new field is shown.
- [x] **Timing and audio features show the Principle III limits.** N/A: no timing or audio
  behavior changes. The existing limit specs run unchanged in the final gate.
- [x] **Tooling declared in `.autonomous.toml`.** No new tool. Elixir, Erlang and Node come from
  `mise.toml`, PostgreSQL 18 from `compose.yaml`, and Playwright 1.65.2 Chromium is already
  declared.
- [x] **Spec Kit and constitution integrity.** `specify init --force` is not run, and
  `.specify/` is untouched.
- [x] **Human-only verification kept out of task lists.** The 1440 picture comparison, the 320
  check, the pt-BR wording read and the screen-reader listen go under `### Pre-merge manual
  verification` in `tasks.md`.
- [x] **Targeted browser runs, and the full suite only once.** Every targeted run in quickstart
  uses `npm --prefix e2e run test:only -- <pattern>`. `scripts/check.sh` is the only full-suite
  run, and it is the final row.
- [x] **Route added to the registry and the audit.** No route is added. The existing
  `/plan/:id/publish/update` row gains its own `VISITS` key (D1a), and tasks.md must carry that
  task.
- [x] **Production walk after the wave.** N/A for this plan: this is an ad-hoc fix outside a wave.
  The operator records any production walk in `docs/operations/` per the constitution.
- [x] **Wave 006 gallery gate.** N/A: no new publication path or public exposure. The gallery
  changes are presentational, plus the report-message de-duplication.

## Project Structure

### Documentation (this feature)

```text
specs/045-design-system-conformance-audit-local/
├── plan.md                       # This file
├── research.md                   # Phase 0: code facts per finding + decisions R-01 – R-30
├── data-model.md                 # Phase 1: tokens, catalog rules, view states, audit config, registry
├── quickstart.md                 # Phase 1: validation guide (targeted ExUnit/Vitest/PW, final gate, manual list)
├── contracts/
│   ├── ui-contract.md            # per-finding DOM hooks + measured contract + check; screen→picture map
│   ├── catalog-keys.md           # new/changed/removed Gettext ids and client keys, pt-BR and en-US
│   └── conformance-audit.md      # audit coverage, stable reads, radius/spacing/well/title checks, self-test
├── checklists/                   # from specify/clarify
└── tasks.md                      # Phase 2 (/speckit-tasks; not created here)
```

### Source Code (repository root)

```text
assets/css/
├── app.css                       # base (P1), shell/frame (M23, L1–L3), shared-components (buttons gap,
│                                 # hover, .text-input, .inline-confirmation, dialog), practice-screen,
│                                 # progress-screen, exercise-screens, plan-screen, plans-screen, gallery,
│                                 # tablature, landing blocks; legacy .practice-no-plan/.gallery-segmented removed
├── offline.css                   # top bar padding + container margin for /offline
└── tokens.css                    # + scrim, landing radii (byte-identical copy of docs/system-design/tokens.css)

assets/js/
├── practice/render.ts            # wells head row, secondary mic buttons, notice icons, tempo-log head,
│                                 # play-solid, summary button, data-user-data on user text
├── chords/editor.ts              # label mode into #chord-labels-slot, one hint/orientation, status strip
├── chords/view.ts                # orientation copy kept (12)
├── fretboard/view.ts             # data-chord-highlight on the board root; dialog title/text classes
├── states/connection.ts          # (copy only through locales; markup box class)
├── plan/render.ts, plan/board.ts # data-user-data on block names
└── i18n/locales/{pt-BR,en-US}.json

lib/fretmonk_web/
├── live/
│   ├── practice_live.ex          # no-plan card + primary button; header subtitle slot
│   ├── progress_live.ex          # <.load_failed>, play-solid icon on "Praticar hoje"
│   ├── exercises_live.ex         # groups not rendered while failed
│   ├── plan_live.ex              # library before #plan-main
│   ├── plans_live.ex             # rename in place, secondary Save, hint row, back slot, team wording
│   ├── publish_plan_live.ex      # literal page_title gettext calls
│   └── gallery_plan_live.ex      # reason error not copied to the form error
├── components/
│   ├── state_components.ex       # load_failed navigate attr; offline banner inner box
│   ├── shell_components.ex       # page_header alignment (classes only)
│   ├── exercise_components.ex    # confirm_dialog classes, chord section head + slot, status classes, row title
│   ├── plan_components.ex        # play-solid, team wording, empty state, no action-link on secondary
│   ├── gallery_components.ex     # segmented filter, report error, week scroller group, copy button text
│   ├── publish_components.ex     # form in a card
│   ├── progress_components.ex    # card/stat classes, chart baseline, tempo row split
│   └── landing_components.ex     # tempo once
├── controllers/page_html/offline.html.heex   # .fm-container on the top bar
└── layouts.ex                    # (unchanged structure; class names only if needed)

lib/fretmonk/progress/sample.ex   # unchanged code; sample name comes from the catalog
priv/gettext/default.pot, {pt_BR,en}/LC_MESSAGES/default.po   # per contracts/catalog-keys.md

docs/system-design/
├── tokens.json, tokens.light.json, tokens.css   # scrim, landing radii
├── 02-components.md              # §12 Dialog, §6.1 phone header 1024, §6.5 underline, §8 inline confirmation
├── 03-domain-components.md       # §8 metronome start secondary, §23 built deviations, §25.2 radius tokens
├── 04-patterns.md                # §4.1 control border closed
├── 06-screens.md                 # spec file name, registry statuses, plan.png note, landing cuts
└── strings.pt-BR.json, strings.en-US.json       # offline.text, landing tool lines

test/fretmonk_web/
├── page_titles_test.exs          # NEW
├── live/{progress,exercises,plans,plan,publish_plan,gallery_plan,gallery_report}_live_test.exs
└── landing_test.exs, catalog_test.exs, design_tokens_test.exs

assets/test/                      # practice_render, chords_editor, chords_view, fretboard_view, connection, catalog

e2e/
├── support/conformance.ts        # VISITS key, DANGER_ALLOWED, animation wait, radius/spacing/well/title checks
└── tests/
    ├── audit-045-layout.spec.ts  # NEW: measured contract of ui-contract §§ 2–5
    ├── gallery-conformance-audit.spec.ts   # self-test + titles in both languages
    └── chords-layout, fretboard-layout, landing-layout, offline, gallery-a11y, a11y (updated)
```

**Structure Decision**: The single Phoenix project at the repository root stays as it is. Every
directory named above already exists:
- **Server:** `lib/fretmonk_web/live/` and `lib/fretmonk_web/components/` hold the LiveViews and
  components. `lib/fretmonk_web/controllers/page_html/` holds the offline page.
- **Client code:** `assets/js/` (`practice/`, `chords/`, `fretboard/`, `states/`, `plan/`,
  `i18n/locales/`), with tests in `assets/test/`.
- **Styles:** `assets/css/`.
- **Catalogs:** `priv/gettext/`.
- **Server tests:** `test/fretmonk_web/`.
- **Browser tests:** `e2e/tests/` and `e2e/support/`.
- **Design docs and design catalogs:** `docs/system-design/`.
- **Not added:** a context, a migration, a route or a dependency.

## Complexity Tracking

No constitution violation. The table records the deliberate complexity and the simpler option each
item rejected.

| Choice | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Three new design tokens (`color.bg.scrim`, `radius.landing-card`, `radius.landing-panel`) | Constitution VIII forbids raw values. The dialog backdrop and the 03 § 25.2 landing radii have no token. | Reusing `radius.xl` keeps the L22 defect. A `color-mix()` on a named color is forbidden by the stylesheet test and has no light-theme value. |
| Audit radius, spacing and well checks with a commented `SPACING_EXEMPT` list | D10 and SC-007 require the audit to catch M3, M13 and M22-type drift. Drawn cell geometry (tablature, fretboard, chords) is not spacing. | Checking only the listed screens would miss the next drift. Checking margins too would flag `margin: auto` centering. |
| Label-mode slot with `phx-update="ignore"` outside the chord hook's root | The label mode must sit in the server-rendered section head (M9), but the hook owns the control and its hidden input. | Rendering the whole section in TypeScript moves the `h2` and intro out of Gettext coverage. Rendering the control on the server splits input ownership. |
| Phone header breakpoint raised to 1024 px | L3: at 768 px the account trigger wrapped alone into an empty row. | Keeping the wide flex bar down to 640 px with an avatar only overflows in longer locales. |
| Separate title pass in both languages instead of a doubled audit matrix | SC-006 requires both languages, while the full-matrix cost would sit in the gallery chain. | Doubling the matrix (≈ 90 extra visits) adds runtime and no extra style coverage. |
