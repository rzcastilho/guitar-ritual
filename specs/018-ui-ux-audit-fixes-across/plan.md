# Implementation Plan: UI/UX Audit Fixes Across Landing, Sign-in, Plan, Practice and Exercises

**Branch**: `feature/018-ui-ux-audit-fixes-across` (feature id `018-ui-ux-audit-fixes-across`; GitHub issue #29) | **Date**: 2026-12-09 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/018-ui-ux-audit-fixes-across/spec.md`

## Summary

This feature fixes the 30 findings of the UI/UX audit in issue #29 (P0 shared components, P1
layout, P2 polish). It changes presentation, copy and interaction layout only. There is no new
data, route, dependency or timing code. The work falls into these groups (decisions in
[research.md](./research.md)):

- **Shared CSS** (`assets/css/app.css`):
  - Pill buttons get inline padding and `nowrap` (R-01).
  - Compact chips draw their 36 px pill inside a 44 px box, so nothing overflows (R-02).
  - Destructive actions use the existing `.block-action-danger` (R-03).
  - Empty live regions collapse via `:not(:has(*))` but stay in the DOM (R-06).
  - `html { scrollbar-gutter: stable }` stops the account-menu shift (R-14).
  - `.gr-numeral` moves to the body font, so only the large timer readouts keep the display
    font (R-13).
  - A new `.inline-link` keeps 44 px hit areas without growing the line box (R-16).
- **Clip player** (`assets/js/clip_player/view.ts` + CSS, R-04):
  - Editor-only `#clip-preview-player-*` rules become `.clip-player-design` class rules, so
    practice and editor match.
  - Restart and loop use outline pills, the speeds become a segmented control, and "Abrir no
    YouTube" becomes a plain external link with an icon.
  - The "Tocar" button gets explicit token colours.
  - The time labels no longer wrap.
  - The loading overlay rule no longer captures the title, which fixes the overlap.
- **Account avatar** (R-05): a server-computed initials fallback and an `AvatarFallback` client
  hook that swaps in the initials on image error.
- **Header** (R-07): below 640 px, 2 rows (logo + avatar-only trigger, then a scrollable nav
  row).
- **Plan** (TS board, R-08 – R-11, R-13):
  - Week before library in the DOM, with a grid at ≥ 900 px.
  - Horizontal scroll to today on mount.
  - Clamped card titles without mid-word breaks.
  - A check-icon tool toggle.
  - Icon move buttons, a "Mais ações" disclosure for Duplicate, and a danger "Remover bloco".
  - "{h}h {mm}min" durations.
- **Practice** (R-12): a display-only "Próximo" status for the focused, unstarted block, and
  tools copy that explains video versus plan tools.
- **Landing, sign-in, legal** (R-15 – R-18):
  - Whitespace-free title and agreement rendering.
  - 3 facts, a 3-column bento, and an aligned FAQ.
  - The sign-in logo links to `/` and aligns with the landing header.
  - Static-page rhythm, and legal copy that states the real data handling.
- **Exercises** (R-19):
  - Top-aligned filters with a search icon and placeholder.
  - Intrinsic-width category chips.
  - A "min" unit.
  - One instructions label.
  - No duplicate clip chip.
  - A top-aligned clip form.
  - A 480 px editor preview.
- **Tests** (R-20): two new Playwright specs (label inset at 1440/390 × dark/light, and audit
  behaviours), new and updated ExUnit and Vitest cases, and updates to the existing specs that
  pinned the old order, labels and strings.

**Headless assumptions** (no human to ask; each records the rejected alternative):

- *Week-first is the DOM order at every width*, with a grid placing the library in the start
  column at ≥ 900 px. Rejected: library-first DOM plus a CSS `order` swap on phones. That breaks
  the spec's "DOM and visual order" clause and gives phones a focus order that does not match
  the visual order.
- *Large bpm readout keeps the display font* alongside the timer, as do the landing fact values
  and the landing demo timer. These are large display values, not the "small numerals" of
  finding 24. Rejected: switching them to the body font, which the spec does not ask for and
  which changes designed 015/016/017 visuals.
- *The "stray divider" is the broken image frame*: no separator element exists in the account
  trigger or panel. Hiding the failed image removes it. Rejected: adding CSS for a separator that
  does not exist.
- *`#exercise-alert` collapse uses `:not(:has(*))`, not `display: none`*, because the HEEx
  `cond` leaves whitespace that defeats `:empty`, and live regions must stay announceable.
  Rejected: reformatting the HEEx to emit nothing, which `mix format` can silently undo.
- *Inline links keep a 44 px hit area through inline vertical padding*, which does not affect
  line height. Rejected: exempting inline links from the 44 px rule, which constitution V does
  not allow.
- *The clip selector chip is hidden with one clip and kept with two or more.* Rejected: removing
  the selector, which is needed to switch clips.
- *The "Instruções" hint paragraph is removed*, leaving the single label. Rejected: renaming the
  label to the hint text, which loses the short label used by the read-only template view.
- *Tools copy branches on the block having clips* (new key `practice.tools.none_with_video`).
  Rejected: one sentence mentioning videos for blocks that have none.
- *Sign-in logo link uses a new `home_link` attr on `Layouts.public`*, so terms, privacy,
  offline and the popup keep the text lockup that their tests pin. Rejected: linking the lockup
  on every public page, which is out of scope and breaks the popup's "no links" contract.

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9, with HEEx templates. TypeScript
~5.9 bundled by esbuild into `app.js`. CSS through the Tailwind v4 CLI, keeping
`@import "tailwindcss" source(none)`. Node 24.23.0 for Vitest and Playwright. All versions are
pinned in `mise.toml` and the lockfiles, and none changes.

**Primary Dependencies**: Existing only.

- **Server:** Phoenix ~> 1.8 (function components, `Layouts`), Phoenix LiveView ~> 1.1 (plan,
  practice, exercises, editor, account menu; `phx-hook`, `phx-update="ignore"`), Gettext, and
  Heroicons through `<.icon>` and `hero-*` classes. Oban, Req and Ecto are untouched.
- **Client:** `matchMedia`, `Element.scrollTo` and image `error` events. Tests use happy-dom
  with Vitest.
- **Browser tests:** `@playwright/test` 1.65.2 and `@axe-core/playwright` in `e2e/`.
- No new Hex or npm package (R-21).

**Storage**: No schema change, no migration, nothing new persisted on the server or in
IndexedDB ([data-model.md](./data-model.md)). PostgreSQL 18 runs as the Docker Compose service
`db` for the test suites, as before:

- `compose.yaml`, `localhost:5432`
- `pg_isready` healthcheck, so `docker compose up --wait` returns only when it accepts
  connections
- `psql`, `pg_dump` and `pg_restore` run via `docker compose exec db`

**Testing**: The entry points are `scripts/check.sh` and `mix precommit`
([quickstart.md](./quickstart.md)).

- **ExUnit** (against compose `db`):
  - `shell_components_test`, `account_menu_test`, `landing_test`, `page_controller_test`,
    `public_pages_test`, `theme_pages_test`, `plan_live_test`, `exercises_live_test`,
    `exercise_editor_live_test`, `exercise_components_test`, `catalog_test`,
    `catalog_coverage_test`, `stylesheet_tokens_test`
  - new cases for `initials/1`, the avatar markup, whitespace, facts, FAQ, legal copy, lockup
    link and editor structure
- **Vitest:**
  - new `assets/test/avatar.test.ts`
  - updated `plan_model`, `plan_render`, `plan_board`, `practice_session`, `practice_render`,
    `practice_engine`, `clip_view`, `clip_preview`, `practice_material`, `catalog`
- **Playwright 1.65.2:**
  - new `e2e/tests/audit-label-inset.spec.ts`, `e2e/tests/audit-fixes.spec.ts` and the helper
    `e2e/support/inset.ts`
  - updates to `plan-screen`, `plan-a11y`, `plan-reorder`, `plan-limits`, `plan-block`,
    `practice-screen`, `sign-in-screen`, `shell`, `landing`

**Target Platform**: The same as 001–017: a Linux container (`mix release`) on one node with
managed PostgreSQL. It targets current desktop, tablet and phone browsers, 320–1920 px wide.
The CSS features used are `:has()`, `scrollbar-gutter`, `line-clamp`/`-webkit-line-clamp`,
`lh` units and CSS grid areas, all supported by the evergreen browsers the suite runs, with
Chromium in CI.

**Project Type**: Web application. It is a single Phoenix project at the repository root, with
server code in `lib/`, client code in `assets/js/`, styles in `assets/css/` and browser tests
in `e2e/`.

**Performance Goals**: No new request, font or image. The external-link and check icons come
from the Heroicons CSS that is already bundled. The only new runtime work is:

- one `scrollTo` per plan mount
- one `error` listener per avatar
- one `displayStatus` comparison per block per render

The practice render budget (`practice-performance.spec.ts`) and plan render budget are
unchanged.

**Constraints**:

- **Behaviour unchanged:** no change to timer, metronome, clip control timing, the offline
  queue or recorded facts (constitution I, III; FR-026). `data-status` and every id that tests
  use are kept unless listed in [contracts/ui-contract.md](./contracts/ui-contract.md).
- **Accessibility and language:** WCAG 2.x AA, 44 px targets, visible focus, state not shown by
  colour alone, reduced motion, 320–1920 px with no horizontal page scroll. Every string comes
  from Gettext or the JSON catalogs in pt-BR and en (FR-028).
- **Stylesheet:** no colour literals, and no raw units inside `@tokens-only` blocks. Literal
  breakpoints (640 / 900 px) and measures (480 / 1240 px) go in commented blocks outside, per
  `stylesheet_tokens_test.exs`.
- **Assets:** no inline `<script>`, and only the `app.js`/`app.css` bundles.

**Scale/Scope**: The constitution target (1 node, ≤ 1,000 users, 100 concurrent) is unaffected.
This feature touches:

- about 8 server files:
  - `shell_components.ex`, `account_menu.ex`, `layouts.ex`, `landing_components.ex`,
    `page_html.ex`, `exercise_components.ex`
  - the `plan_live.ex`, `exercises_live.ex` and `exercise_editor_live.ex` LiveViews
  - the `sign_in`, `landing`, `terms` and `privacy` templates
- about 8 TS files: `clip_player/view.ts`, `clip_preview.ts`, `plan/render.ts`,
  `plan/board.ts`, `practice/session.ts`, `practice/render.ts`, `practice/engine.ts`, and the
  new `avatar.ts` wired in `app.ts`
- about 25 CSS rule groups in `app.css`
- about 10 Gettext ids and 4 client keys in 2 locales
- 1 new and about 10 updated Vitest files, about 12 updated ExUnit files, and 2 new and about
  9 updated Playwright specs

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.3.0. Evaluated before research and re-evaluated after Phase 1 design. The
result did not change: **PASS**, with no violations (Complexity Tracking lists none).

- [x] **I. Practice never stalls**: The practice changes are display only: the status text, the
  tools copy, the clip-player classes and the loading overlay selector. Timer, metronome, clip
  control and offline queue code are untouched. Section 5 of [quickstart.md](./quickstart.md)
  reruns the timer, metronome, offline and clip specs.
- [x] **II. Durable data on the server, timing and audio on the device**: No endpoint, fact,
  ownership rule or server round trip is added. The avatar fallback, the today scroll and the
  disclosure state live only in the browser.
- [x] **III. Timing and audio accuracy**: N/A for new limits. No timing or audio code changes,
  and `displayStatus` only reads the timer state. The existing automated checks for metronome
  interval/drift and clip start/stop/loop stay in the gate and must pass unchanged.
- [x] **IV. Privacy and untrusted content**: The name and initials are rendered as plain text
  and `aria-hidden`. The email is not shown in any new place. The legal copy now states the
  principle accurately: only name, email and photo are stored, the email is not shown to other
  users, and practice audio stays on the device (FR-024).
- [x] **V. Accessible and bilingual by construction**: This feature improves Principle V
  compliance:
  - every new control has a catalog accessible name and a ≥ 44 px target
  - inline links keep a 44 px hit area through padding
  - pressed and selected states have non-colour cues (check icon, filled segment, weight)
  - the category label stays visible on plan cards
  - the today scroll is instant under reduced motion
  - every string is in pt-BR and en ([contracts/catalog-keys.md](./contracts/catalog-keys.md),
    [contracts/ui-contract.md](./contracts/ui-contract.md) § 10)
- [x] **VI. Agnostic specs, technical decisions in the plan; simplest solution**: `spec.md`
  stays technology-free, and the decisions live here and in `research.md`. Each fix is the
  smallest change at its root cause: a shared CSS rule, an existing danger class, an existing
  catalog key. No new framework, component library or dependency.
- [x] **VII. Autonomous development by default**: Built by the autonomous pipeline. Every
  acceptance scenario maps to an ExUnit, Vitest or Playwright check in
  [quickstart.md](./quickstart.md) §§ 2–5. The visual walkthrough (SC-004), the screen-reader
  listen and the copy review are listed for `### Pre-merge manual verification` (§ 6).
- [x] **Technology Stack**: Elixir + Phoenix function components and LiveView, Gettext PT/EN
  plus the client catalog, and TypeScript bundled into `app.js` (the new `AvatarFallback` is a
  LiveView hook like the others). The practice engine stays a LiveView hook with
  `phx-update="ignore"`. PostgreSQL via compose is unchanged, and Oban and OAuth are untouched.
  No deviation, no amendment.
- [x] **Repository language**: All artifacts of this feature are en-US. Portuguese appears only
  as catalog values and expected test strings.
- [x] **Quality gates: automated tests**: The server rendering changes have ExUnit tests. The
  practice-engine and plan client changes have Vitest tests, including the spec's acceptance
  scenarios (unstarted status, duration format, disclosure, tool state). Playwright covers
  FR-027 at 1440 and 390 px in both themes.
- [x] **Quality gates: PR review of accessibility and data exposure**: The checklist is in
  [contracts/ui-contract.md](./contracts/ui-contract.md) § 10. The data exposure review is
  limited to the initials, which are derived from the name the user already sees.
- [x] **Timing/audio features demonstrate Principle III limits**: N/A. No timing or audio
  behaviour changes (see III). The existing limit specs are rerun unchanged
  ([quickstart.md](./quickstart.md) § 5).
- [x] **Tooling declared in `.autonomous.toml`**: No new tool. Elixir, Erlang and Node come from
  `mise.toml`, PostgreSQL from `compose.yaml`, and Playwright 1.65.2 Chromium is already
  declared.
- [x] **Spec Kit / constitution integrity**: `specify init --force` is not run, and `.specify/`
  is untouched.
- [x] **Human-only verification kept out of task lists (v1.3.0)**: The SC-004 walkthrough,
  screen-reader listen and copy review are bullets for `### Pre-merge manual verification`, not
  tasks. Everything measurable is automated.
- [x] **Wave 006 gallery gate**: N/A. The feature touches no gallery or publication code.

## Project Structure

### Documentation (this feature)

```text
specs/018-ui-ux-audit-fixes-across/
├── plan.md              # This file
├── research.md          # Phase 0: code facts + decisions R-01 – R-21 mapped to the 30 findings
├── data-model.md        # Phase 1: view-state models (initials, avatar state, display status, duration, disclosure, toggle, segmented, facts, week-first)
├── quickstart.md        # Phase 1: validation guide (ExUnit, Vitest, Playwright, behaviour-unchanged reruns, manual pre-merge list)
├── contracts/
│   ├── ui-contract.md       # DOM ids/classes/ARIA and measurable layout rules per screen; a11y checklist
│   └── catalog-keys.md      # new/changed/removed Gettext ids and client keys, pt-BR and en values
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks — not created here)
```

### Source Code (repository root)

```text
lib/guitar_ritual_web/
├── components/
│   ├── shell_components.ex        # initials/1 (new); avatar/1 → frame + initials span + AvatarFallback hook; brand_lockup aria_label attr
│   ├── account_menu.ex            # theme options get segmented classes
│   ├── layouts.ex                 # public/1 home_link attr → linked lockup + wide bar modifier (sign-in only)
│   ├── landing_components.ex      # hero_title/1 one-line :for over title_part/1
│   └── exercise_components.ex     # two_press_delete_button → block-action-danger; clip_field hint after input; row buttons compact
├── controllers/
│   ├── page_html.ex                    # agreement/1 whitespace fix; inline-link class on terms/privacy links
│   └── page_html/{landing,sign_in}.html.heex   # facts (3), FAQ eyebrow; home_link on sign-in
├── live/
│   ├── plan_live.ex               # #plan-main before library
│   ├── exercises_live.ex          # #exercise-toolbar, search field icon + placeholder
│   └── exercise_editor_live.ex    # single instructions label; delete at inline-end
└── landing_catalog.ex             # facts ids updated

assets/js/
├── avatar.ts                      # NEW AvatarFallback hook
├── app.ts                         # registers AvatarFallback
├── clip_player/view.ts            # outline/segmented/external-link/loading classes, icon
├── clip_preview.ts                # selector only with ≥ 2 clips
├── plan/render.ts                 # icon move buttons, #block-more + menu, danger remove, tool check icon
├── plan/board.ts                  # disclosure handling, today horizontal scroll on mount
├── practice/session.ts            # displayStatus()
├── practice/render.ts             # meta uses display status; tools copy variant; inline-link
├── practice/engine.ts             # passes timer facts and has-clips to render
└── i18n/locales/{pt-BR,en}.json   # plan.duration.hours, plan.block.more_actions, practice.state.up_next, practice.tools.none_with_video
assets/css/app.css                 # shared buttons, chips, danger, empty regions, header <640, plan layout ≥900, cards, toggles,
                                   # segmented, clip player, numerals, inline-link, prose-page, landing bento/FAQ, exercises filters/editor

priv/gettext/default.pot, {pt_BR,en}/LC_MESSAGES/default.po   # keys per contracts/catalog-keys.md

test/guitar_ritual_web/            # shell_components, live/account_menu, landing, controllers/page_controller, public_pages,
                                   # theme_pages, live/plan_live, live/exercises_live, live/exercise_editor_live,
                                   # exercise_components, catalog, catalog_coverage, stylesheet_tokens (updated)
assets/test/                       # avatar.test.ts (NEW); plan_*, practice_*, clip_*, catalog (updated)
e2e/
├── support/inset.ts               # NEW label-inset + header-height measurement
├── tests/audit-label-inset.spec.ts, audit-fixes.spec.ts                       # NEW
└── tests/{plan-screen,plan-a11y,plan-reorder,plan-limits,plan-block,practice-screen,
          sign-in-screen,shell,landing}.spec.ts                                  # updated
```

**Structure Decision**: The single Phoenix project at the repository root is unchanged.

- **Server rendering:** existing `lib/guitar_ritual_web/components/`, `controllers/` and
  `live/` modules.
- **Client code:** `assets/js/` (one new hook module, `avatar.ts`), with tests in
  `assets/test/`.
- **Styles:** `assets/css/app.css`. `tokens.css` is unchanged because no new token is needed.
- **Catalogs:** `priv/gettext/` and `assets/js/i18n/locales/`.
- **Server tests:** `test/guitar_ritual_web/`.
- **Browser tests:** `e2e/tests/` and `e2e/support/`.
- No new context, route, LiveView, migration or dependency.

## Complexity Tracking

There are no Constitution Check violations, so nothing needs justifying.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| — | — | — |

Recorded design choices beyond the minimum (not constitution violations):

- **New literal breakpoints and measures outside the tokens blocks:** the header at 640 px, the
  plan grid at 900 px, the 1240 px public bar width and the 480 px editor preview. They follow
  the sign-in, landing and exercise precedents, and `stylesheet_tokens_test.exs` forbids raw
  units inside the blocks. They are not promoted to tokens, because each is a single-screen
  layout measure.
- **A new client hook (`AvatarFallback`)** instead of a server check: only the browser sees an
  image load failure (R-05).
- **A small disclosure controller in `board.ts`** instead of reusing the account menu's
  `Phoenix.LiveView.JS` commands: the plan board is `phx-update="ignore"` and rendered in TS, so
  JS commands cannot be attached there (R-11).
- **Existing test expectations change on purpose:**
  - library-first order
  - "Em andamento" on a fresh session
  - "4h 05"
  - 4 facts
  - the plain-text sign-in lockup
  - action button classes
  Each change is listed in research R-08, R-11, R-12, R-13, R-15 and R-17, so the analyze gate
  can trace it to a spec requirement.
