# Tasks: Sign-in Screen

**Input**: Design documents from `/specs/013-sign-in-screen/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 – R-13), data-model.md, contracts/ui-sign-in.md, contracts/catalog-keys.md, quickstart.md

**Tests**: Included — plan.md and quickstart.md § 2–4 require ExUnit, Vitest and Playwright checks for every acceptance scenario.

**Organization**: Grouped by user story. No migration, route, dependency or sign-in/session/popup/`ReturnTo` behavior change (FR-015, R-13).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1–US5 from spec.md
- Constraint citations use `data-model.md` and its `Entity.field` (sections 1–5 there); contracts are cited as `contracts/ui-sign-in.md §n` and `contracts/catalog-keys.md §n`

## Path Conventions

Single Phoenix project at the repository root: `lib/guitar_ritual_web/`, `assets/{css,js,test}/`, `priv/gettext/`, `test/guitar_ritual_web/`, `e2e/{tests,support}/`, `docs/system-design/`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Confirm the baseline before editing.

- [X] T001 Run `docker compose up -d --wait db`, then `mix test` and `npm --prefix assets test` to record the green baseline for 001–012 suites (no file changes)
- [X] T002 [P] Create empty token-only stylesheet `assets/css/offline.css` with a header comment stating it may use only `var(--gr-*)` values (data-model.md § 5 "Compiled offline stylesheet")

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Catalog keys, shared notice component, centered layout and the shared CSS that every story uses.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete

- [X] T003 Add every `login.*` msgid and `sign_in.notice.blocked.{title,body}` en copy from contracts/catalog-keys.md § 1 to `priv/gettext/default.pot`, `priv/gettext/pt_BR/LC_MESSAGES/default.po` and `priv/gettext/en/LC_MESSAGES/default.po`; each msgid MUST satisfy data-model.md `Catalog string` (key pattern, non-empty pt_BR and en `msgstr`, no `!`); `login.agreement` keeps `%{terms}` and `%{privacy}` once each (R-07). Add en `msgstr`s for any other public-page id missing from the en catalog (contracts/catalog-keys.md § 2)
- [X] T004 [P] Add `login.feature.plan.title`, `login.feature.progress.title`, `login.restricted.title`, `login.restricted.text` to `docs/system-design/strings.pt-BR.json` and `docs/system-design/strings.en-US.json`, keeping the original `login.restricted` entry (contracts/catalog-keys.md § 1 Rules)
- [X] T005 [P] Implement `notice/1` in `lib/guitar_ritual_web/components/state_components.ex`: attrs `kind` (`:info | :neutral | :error`, per data-model.md `Notice.kind`), `id` (per data-model.md `Notice.id`), `hidden` (per data-model.md `Notice.hidden`: rendered as the `hidden` attribute, element stays in the DOM); slots `title` (required, per data-model.md `Notice.title slot`) and `inner_block` (per data-model.md `Notice.text`: catalog text, no codes, no `!`); decorative `<.icon>` with `aria-hidden="true"` for neutral (`hero-information-circle`) and error (`hero-exclamation-triangle`) only; markup per contracts/ui-sign-in.md § 3
- [X] T006 [P] Add `attr :centered, :boolean, default: false` to `public/1` in `lib/guitar_ritual_web/components/layouts.ex`: when true wrap top bar, banner and `<main>` in `div.public-page` and give `<main>` `page-main-centered` (R-01)
- [X] T007 Add shared CSS to `assets/css/app.css` inside token-only regions: `.public-page`, `.page-main-centered`, `.notice` + `.notice-info/-neutral/-error` + `.notice-icon/.notice-body/.notice-title` (contracts/ui-sign-in.md § 3 appearance), `.prose-page` (max `--gr-size-text-measure`, h1 `--gr-font-size-h1`; `#back-link` reaches a `--gr-size-target-min` (44px) target via padding-block, contracts/ui-sign-in.md § 5), and the empty-region rule `:not(:has(> :not([hidden]))) { display: none }` for `#sign-in-notice` / `#sign-in-alert`
- [X] T008 [P] Add `StateComponents.notice/1` tests to `test/guitar_ritual_web/state_components_test.exs`: each kind renders its class, icon (none / circled info / triangle) with `aria-hidden="true"`, and a `strong.notice-title`; `hidden` attribute honored
- [X] T009 [P] Extend `test/guitar_ritual_web/catalog_test.exs`: every key in contracts/catalog-keys.md § 1 exists in pt_BR and en, non-empty, no `!`; `login.agreement` has both placeholders exactly once in each locale; obsolete ids (contracts/catalog-keys.md § 3) are absent

**Checkpoint**: Foundation ready — `mix gettext.extract --merge` clean, notice component and layout attr available.

---

## Phase 3: User Story 1 - Understand the product and sign in (Priority: P1) 🎯 MVP

**Goal**: Brand-only top bar, vertically centered two-column introduction + card, light Google button, privacy note, divider and agreement links, with all copy from `login.*`.

**Independent Test**: Signed out, open `/`; verify brand-only bar, three intro items, card children in contract order, and that Google sign-in still reaches the product; signed-in `/` still redirects.

### Tests for User Story 1

- [X] T010 [P] [US1] Update `test/guitar_ritual_web/controllers/page_controller_test.exs`: `#top-bar` holds only `#brand-lockup`; `#sign-in-features li` count 3; direct children of `#sign-in-card` in the order of contracts/ui-sign-in.md § 1; no visible notice on plain `GET /`; `#terms-link`/`#privacy-link` hrefs; signed-in `GET /` redirect unchanged
- [X] T011 [P] [US1] Create `e2e/tests/sign-in-screen.spec.ts` with structure checks: brand-only top bar, three items each with icon/title/text, card child order, Google button ≥ 44 tall and full card width, light button colors identical under emulated dark and light, no `!` in visible text
- [X] T012 [P] [US1] Update `e2e/tests/sign-in.spec.ts` (`#introduction` → `#sign-in-intro-text`, `#sign-in-header` gone; terms/privacy links open pages and back link returns to `/`) and `e2e/tests/google-sign-in.spec.ts` to copy-independent selectors

### Implementation for User Story 1

- [X] T013 [US1] Add `agreement/1` function component to `lib/guitar_ritual_web/controllers/page_html.ex` per R-07 (sentinel bindings, split, escaped text, `a#terms-link` / `a#privacy-link` via `~p"/terms"` / `~p"/privacy"`, no `raw/1`)
- [X] T014 [US1] Rewrite `lib/guitar_ritual_web/controllers/page_html/sign_in.html.heex` per contracts/ui-sign-in.md § 1: `Layouts.public centered`, `#sign-in-layout`, `#sign-in-intro` (headline, paragraph, three `li` with `<.icon>` `hero-calendar-days` / `hero-musical-note` / `hero-chart-bar`), `#sign-in-card` with both notice regions (notice contents wired in US3), title, explain, `#google-sign-in` (`data-label-initial`, `data-label-retry`, `data-outcome`, `data-return-to`; server renders retry label when `@outcome` is `:canceled`/`:failed`), data-use, divider, agreement; uses only `login.*` ids
- [X] T015 [US1] Add sign-in layout/intro/card CSS to `assets/css/app.css` per contracts/ui-sign-in.md § 1.1 and R-01 (`#sign-in-layout` flex-wrap, bases `min(380px,100%)` / `min(360px,100%)`, card max 440, gap `--gr-space-10`, padding `--gr-space-12`, intro list grid `22px 1fr`, type sizes via tokens; `#sign-in-agreement a` (`#terms-link`, `#privacy-link`) reach a `--gr-size-target-min` (44px) target via padding-block, contracts/ui-sign-in.md § 1.1 and § 5)
- [X] T016 [US1] Replace the Google button styling in `assets/css/app.css` per R-05 and contracts/ui-sign-in.md § 1.1: light variant (`#FFFFFF`, `#747775` border, `#1F1F1F` label), full width, `min-block-size: var(--gr-size-target-min)`, pill, hover overlay, focus ring, `aria-busy` cursor, reduced-motion; place the literals outside `@tokens-only` markers with an explanatory comment; remove the inverse-surface rule (~line 2309) and the legacy first `.google-button` block (~line 203)
- [X] T017 [US1] Remove obsolete ids from the three Gettext files (contracts/catalog-keys.md § 3) and run `mix gettext.extract --merge` so `.pot` is current (depends on T014)

**Checkpoint**: US1 complete — `mix test` for page/catalog files and `sign-in-screen`/`sign-in` specs pass.

---

## Phase 4: User Story 2 - Return to where I was after signing in (Priority: P1)

**Goal**: Restricted notice (informational, polite) on a redirected sign-in; return address kept after sign-in.

**Independent Test**: Signed out, open `/plan`; restricted notice shown in the status region; sign in; land on the requested address; `/` direct shows no restricted notice.

### Tests for User Story 2

- [X] T018 [P] [US2] Add restricted cases to `test/guitar_ritual_web/controllers/page_controller_test.exs`: following `/?return_to=%2Fplan` with the flash renders `#notice-restricted` inside `#sign-in-notice[role=status]` with `data-return-to="/plan"` (per data-model.md `Return address.return_to`: sanitized same-site path, carried only in `data-return-to`, never displayed); the notice renders only on the flashed response (per data-model.md `Return address.restricted?`); plain `GET /` does not; restricted flash + `?outcome=` renders only the outcome notice
- [X] T019 [P] [US2] Update `e2e/tests/restricted.spec.ts`: signed out → `/practice` → `#notice-restricted` in `[role=status]` with a weight-600 title → sign in via the fake provider → URL is `/practice`

### Implementation for User Story 2

- [X] T020 [US2] In `lib/guitar_ritual_web/controllers/page_html/sign_in.html.heex` render `<.notice id="notice-restricted" kind={:info} :if={@restricted?}>` inside `#sign-in-notice` (condition per data-model.md `Return address.restricted?`; `data-return-to` keeps carrying data-model.md `Return address.return_to` unchanged) with `login.restricted.title` / `login.restricted.text`; confirm `lib/guitar_ritual_web/controllers/page_controller.ex` assigns are unchanged (FR-015); notice `kind` per data-model.md `Notice.kind`

**Checkpoint**: US1 + US2 work independently.

---

## Phase 5: User Story 3 - Recover from a cancelled or failed sign-in (Priority: P2)

**Goal**: Cancelled (neutral, polite), failed (error, assertive) and blocked (informational, polite) notices; at most one at a time; button usable with retry label.

**Independent Test**: Cancel at the fake provider → neutral notice + retry label; force failure → alert notice; click clears notices; stubbed blocked popup → blocked notice.

### Tests for User Story 3

- [X] T021 [P] [US3] Update `assets/test/sign_in.test.ts` for the two-region markup: every transition in data-model.md `Sign-in outcome` leaves ≤ 1 visible `.notice` in `#sign-in-card`; `notice-failed` visible only inside `#sign-in-alert`; restricted hidden on first click and never restored; retry label only after canceled/failed; blocked keeps the initial label
- [X] T022 [P] [US3] Add outcome cases to `test/guitar_ritual_web/controllers/page_controller_test.exs`: `?outcome=failed` → `#notice-failed` visible in `#sign-in-alert[role=alert]` and label `login.retry_with_google`; `?outcome=canceled` → `#notice-canceled` in the status region; `#sign-in-alert` contains no visible notice in other states
- [X] T023 [P] [US3] Extend `e2e/tests/sign-in-screen.spec.ts` and update `e2e/tests/sign-in-failures.spec.ts`: cancel → circled-info icon + "Tentar de novo com Google" + new popup opens; failure → notice inside `[role=alert]` with triangle; click with popup open → no visible `.notice`; `window.open` stubbed null → `#notice-blocked` in the status region with unchanged label; no `!` in any state

### Implementation for User Story 3

- [X] T024 [US3] In `lib/guitar_ritual_web/controllers/page_html/sign_in.html.heex` add `notice-canceled` (`:neutral`) and `notice-blocked` (`:info`, `sign_in.notice.blocked.*`) to `#sign-in-notice`, and `notice-failed` (`:error`) to `#sign-in-alert`; initial `hidden` from `@outcome` (outcome state per data-model.md `Sign-in outcome`); ids per data-model.md `Notice.id`
- [X] T025 [US3] Verify `assets/js/sign_in.ts` needs no behavioral change (R-04); update only comments/contract references if they name removed ids; run `npm --prefix assets test -- sign_in.test.ts` and `npm --prefix assets exec tsc` clean

**Checkpoint**: US1–US3 work independently.

---

## Phase 6: User Story 4 - Use the screen on a phone (Priority: P2)

**Goal**: Columns wrap with the card second, headline 28 below 640 and 44 otherwise, no horizontal scroll 320–1920.

**Independent Test**: Load `/` at 320/360/1440/1920 and check stacking, headline size, button width and overflow.

### Tests for User Story 4

- [X] T026 [P] [US4] Extend `e2e/tests/sign-in-screen.spec.ts`: at 360 card below intro, headline computed 28px, button width = card content width, height ≥ 44; at 1440 headline 44px, intro and card on one row (equal `top` ±1), `#sign-in-layout` ≤ 1120 and centered ±1; `scrollWidth ≤ clientWidth` at 320/360/1440/1920 on `/`, `/terms`, `/privacy`, `/offline`, 404, 500
- [X] T027 [P] [US4] Update `e2e/tests/layout.spec.ts`: header entry for `/` becomes `#sign-in-layout`

### Implementation for User Story 4

- [X] T028 [US4] Add `#sign-in-headline` rules to `assets/css/app.css`: tokens for 44/bold/display line height; the `@media (max-width: 639.98px) { font-size: 28px }` override in a block outside `@tokens-only` with a comment citing `05-brand.md` §1.1 (R-02)
- [X] T029 [US4] Update `test/guitar_ritual_web/stylesheet_tokens_test.exs`: allow only the Google colors and the 28px headline literals outside `@tokens-only`; `offline.css` uses only `var(--gr-*)`

**Checkpoint**: US1–US4 work independently.

---

## Phase 7: User Story 5 - No page keeps the old look (Priority: P3)

**Goal**: Terms, privacy, 404, 500, popup outcome and offline pages use the shell, tokens and type; legacy selectors deleted.

**Independent Test**: Open each page in dark and light; no legacy class or selector remains; offline page self-contained with top bar.

### Tests for User Story 5

- [X] T030 [P] [US5] Create `test/guitar_ritual_web/public_pages_test.exs`: `@legacy_classes ~w(container provisional-notice legal-links sign-in-notice sign-in-notice-title)` absent from `/`, `/terms`, `/privacy`, `/offline`, 404, 500 and the popup outcome page (R-10); popup page has brand-only `#top-bar` and no user data
- [X] T031 [P] [US5] Update `test/guitar_ritual_web/controllers/offline_test.exs`: self-contained (no script, stylesheet link, `[src]`, absolute URL), has `#top-bar`, single `<style>` equals `PageHTML.offline_css/0`, none of the old hand-copied hex values outside it
- [X] T032 [P] [US5] Update `test/guitar_ritual_web/controllers/error_html_test.exs`, `test/guitar_ritual_web/controllers/auth_controller_test.exs` (outcome page) and `test/guitar_ritual_web/theme_pages_test.exs` for `article.prose-page`, popup top bar and unchanged theme resolution (R-11); extend `test/guitar_ritual_web/stylesheet_tokens_test.exs` to assert no legacy selector remains in `assets/css/app.css`
- [X] T033 [P] [US5] Update `e2e/tests/offline.spec.ts`, `e2e/tests/theme.spec.ts` (signed-out pages follow emulated `prefers-color-scheme`) and `e2e/support/screens.ts` (add `/offline` to the signed-out sweep); add the no-legacy-class assertion on the six pages to `e2e/tests/sign-in-screen.spec.ts`

### Implementation for User Story 5

- [X] T034 [P] [US5] Restyle `lib/guitar_ritual_web/controllers/page_html/terms.html.heex` and `privacy.html.heex`: wrap in `article.prose-page`, provisional note → `<.notice kind={:info} id="provisional-notice">` inside a `role="note"` wrapper, back link `#back-link` with shell link styles; content unchanged
- [X] T035 [P] [US5] Wrap content of `lib/guitar_ritual_web/controllers/error_html/404.html.heex` and `500.html.heex` in `article.prose-page`
- [X] T036 [P] [US5] Update `Layouts.popup/1` in `lib/guitar_ritual_web/components/layouts.ex`: brand-only top bar (`brand_lockup mode={:text}`) and `<main id="main" class="gr-container page-main page-main-centered">`; keep ids in `lib/guitar_ritual_web/controllers/auth_html/outcome.html.heex`
- [X] T037 [P] [US5] Write `assets/css/offline.css` with only `var(--gr-*)` rules: body, top bar, lockup, centered main, `h1`, pill `#try-again` link with `min-block-size: var(--gr-size-target-min)` (44px, contracts/ui-sign-in.md § 5) (R-09)
- [X] T038 [US5] In `lib/guitar_ritual_web/controllers/page_html.ex` add `offline_css/0` compiled from `assets/css/tokens.css` ⧺ `assets/css/fonts.css` ⧺ `assets/css/offline.css` with `@external_resource` on each (data-model.md § 5); rewrite `lib/guitar_ritual_web/controllers/page_html/offline.html.heex` to add the brand-only top bar (inline `pick_symbol` SVG + text wordmark, no `src`), use `<style>{offline_css()}</style>`, and delete the hand-copied token block (depends on T037)
- [X] T039 [US5] Delete legacy rules from `assets/css/app.css`: `.container` and its two dead `.container:has(...)` selectors, `.provisional-notice`, `.legal-links`, `.sign-in-notice*`, `#sign-in-outcome` text-align (R-09)

**Checkpoint**: All five stories complete.

---

## Phase 8: Polish & Cross-Cutting Concerns

- [X] T040 [P] Update `e2e/tests/a11y.spec.ts`: axe no critical violations on the six pages in dark and light and on `/` in each notice state (none, restricted, canceled, failed, blocked); keyboard checks (FR-014, contracts/ui-sign-in.md § 5): on `/` repeated `Tab` from page start focuses the skip link → `#google-sign-in` → `#terms-link` → `#privacy-link` in that order, and each focused element has a non-`none` computed `outline-style` (visible focus ring); 44px targets: bounding-box height ≥ 44 for `#terms-link` and `#privacy-link` on `/`, `#back-link` on `/terms` and `/privacy`, `#try-again` on `/offline`
- [X] T041 [P] Confirm `test/guitar_ritual_web/catalog_coverage_test.exs` passes with the `xx` locale showing only keys on the public pages; adjust expected list if needed
- [X] T042 Run `mix gettext.extract --merge --check-up-to-date`, `mix format`, then `mix precommit` and fix every pending issue
- [X] T043 Run `scripts/check.sh` (format, warnings-as-errors, ExUnit, tsc, Vitest, Playwright) and confirm all pre-existing 001–012 suites pass
- [X] T044 Walk through quickstart.md §§ 2–4 and confirm each listed outcome is covered by a passing test

### Pre-merge manual verification

Human-only checks (not tasks); record results in the PR description (quickstart.md § 5):

- SC-005: side-by-side comparison of `/` (each notice state), terms, privacy, offline, 404, 500 and the popup page against `docs/system-design/screens/sign-in.png`, `sign-in-error.png` and `themes.png` in dark and light at 1440 and 360.
- Real Google: one sign-in with real credentials in staging confirms the light button and popup flow.
- SC-001 is a post-release usability outcome, not a merge gate.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (1)** → **Foundational (2)** → user stories → **Polish (8)**
- US1 (P1) first: it creates `sign_in.html.heex`, the card and the regions. US2, US3 edit the same template after T014 (T020, T024 depend on T014).
- US4 CSS (T028) can start after T015. US5 is independent of US1–US4 except shared `app.css` edits (serialize T039 after T015/T016/T028) and `layouts.ex` (T036 after T006).

### Within Each Story

- Tests are written first and should fail before implementation.
- Same-file tasks are sequential: `sign_in.html.heex` (T014 → T020 → T024), `app.css` (T007 → T015 → T016 → T028 → T039), `page_html.ex` (T013 → T038), `layouts.ex` (T006 → T036), `e2e/tests/sign-in-screen.spec.ts` (T011 → T023 → T026 → T033), `page_controller_test.exs` (T010 → T018 → T022), `stylesheet_tokens_test.exs` (T029 → T032).

### Parallel Opportunities

- Phase 2: T004, T005, T006, T008, T009 in parallel after T003 where they don't share files.
- US5 implementation T034–T037 are all different files and run in parallel.
- Test tasks marked [P] in different files run in parallel with each other.

## Parallel Example: User Story 5

```text
Task: "Restyle terms/privacy templates (T034)"
Task: "Wrap 404/500 templates (T035)"
Task: "Update Layouts.popup/1 (T036)"
Task: "Write assets/css/offline.css (T037)"
```

## Implementation Strategy

### MVP First (User Story 1)

1. Phase 1 → Phase 2 → Phase 3.
2. **STOP and VALIDATE**: `/` renders the new screen and Google sign-in completes.

### Incremental Delivery

1. Add US2 (restricted notice) → test.
2. Add US3 (cancel/fail/blocked notices) → test.
3. Add US4 (responsive headline, overflow checks) → test.
4. Add US5 (remaining public pages, legacy cleanup) → test.
5. Polish gate: `mix precommit` and `scripts/check.sh`.

## Notes

- [P] = different files, no dependencies on incomplete tasks.
- Keep FR-015: do not touch routes, `PageController` behavior, `ReturnTo`, COOP header or the popup protocol.
- Commit after each task or logical group.
