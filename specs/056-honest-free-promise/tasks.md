---

description: "Task list for feature 056-honest-free-promise"
---

# Tasks: Honest free promise on public pages

**Input**: Design documents from `/specs/056-honest-free-promise/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/public-copy.md, quickstart.md

**Tests**: Included. plan.md and research.md (R-3, R-4, R-5) call for ExUnit and Playwright checks that pin the exact strings and the forbidden content.

**Organization**: Tasks are grouped by user story. The feature is copy only: two `msgstr` edits and one new msgid in the Gettext catalogs, one template line, and tests. No schema, route, component or design-system change.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: User story the task belongs to (US1 to US4)
- Exact strings for every catalog entry are in `specs/056-honest-free-promise/contracts/public-copy.md`; never retype them from memory
- Catalog entries are the "Public price statement" entity of `data-model.md`; every catalog task below cites its fields (`Public price statement.msgid`, `.msgstr (pt_BR)`, `.msgstr (en)`, `.caller`) from `data-model.md` instead of repeating the rules

## Path Conventions

Phoenix monolith at the repository root: `lib/fretmonk_web/`, `priv/gettext/`, `test/fretmonk_web/`, `e2e/tests/`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Make the test environment ready and record the baseline.

- [X] T001 Start the database with `docker compose up --wait db`, then run `mix test test/fretmonk_web/catalog_test.exs test/fretmonk_web/catalog_parity_test.exs test/fretmonk_web/landing_test.exs test/fretmonk_web/public_pages_test.exs` and confirm they pass before any change (baseline; no file edited)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: None. The catalogs, controller, templates and element ids (`#landing-facts`, `#landing-q-free`, `#provisional-notice`) already exist; every story edits existing files. Go straight to Phase 3.

**Checkpoint**: Baseline green, user stories can start.

---

## Phase 3: User Story 1 - Landing page stops promising "no paid tier" (Priority: P1) 🎯 MVP

**Goal**: The free fact on the landing page keeps its value ("$0" / "R$ 0") and shows the label "Free to start" / "Gratuito para começar"; the badge and the "Start free" button are untouched.

**Independent Test**: Open `/` and `/pt-BR`; `#landing-facts` shows the value and new label; "no paid tier" and "sem plano pago" appear nowhere on the page; badge and "Start free" / "Começar grátis" are present.

### Tests for User Story 1

- [X] T002 [US1] Add `landing.facts.free.label` to the `@landing_interim` map in `test/fretmonk_web/catalog_test.exs` with the `{pt, en}` pair of `contracts/public-copy.md` §1 (cites `data-model.md` `Public price statement.msgstr (pt_BR)` and `Public price statement.msgstr (en)`); run it and confirm it fails before T004
- [X] T003 [US1] Create `test/fretmonk_web/honest_free_promise_test.exs` (ConnCase, `async: true` like `landing_test.exs`) with a describe block for the facts: GET `/` and `/pt-BR`, assert with `LazyHTML` on `#landing-facts` that the free fact has value `$0` / `R$ 0` and the label of `contracts/public-copy.md` §1; assert the hero badge (`landing.hero.badge`) and the `landing.start_free` button text are present unchanged (contract §2). Confirm it fails before T004

### Implementation for User Story 1

- [X] T004 [US1] Change the `msgstr` of `landing.facts.free.label` in `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/pt_BR/LC_MESSAGES/default.po` to the strings in `contracts/public-copy.md` §1; keep the msgid, `landing.facts.free.value` and `default.pot` unchanged (`data-model.md` `Public price statement.msgid`, `.msgstr (pt_BR)`, `.msgstr (en)`; research R-1)
- [X] T005 [US1] Create `e2e/tests/landing-honest-free.spec.ts` (Playwright; name matches the `account` project pattern `landing.*`, so `e2e/playwright.config.ts` and `e2e/groups.json` do not change) with one test per language: open `/` and `/pt-BR`, assert the free fact label inside `#landing-facts` and that the "Start free" / "Começar grátis" button and the badge are visible. Follow the structure of `e2e/tests/landing.spec.ts`
- [X] T006 [US1] Run `mix test test/fretmonk_web/catalog_test.exs test/fretmonk_web/honest_free_promise_test.exs` and `npm --prefix e2e run test:only -- landing-honest-free`; fix failures

**Checkpoint**: US1 works and is testable alone; MVP.

---

## Phase 4: User Story 2 - The price FAQ answers honestly (Priority: P1)

**Goal**: The answer in `details#landing-q-free` names the five free activities and says optional paid features may come later, with no price or date; the question text is unchanged.

**Independent Test**: Open the price question in each language; the answer equals the contract string and has no currency amount, billing period or date.

### Tests for User Story 2

- [X] T007 [US2] Add `landing.faq.free.a` to the `@landing_interim` map in `test/fretmonk_web/catalog_test.exs` with the `{pt, en}` pair of `contracts/public-copy.md` §1 (cites `data-model.md` `Public price statement.msgstr (pt_BR)` and `Public price statement.msgstr (en)`); confirm it fails before T009
- [X] T008 [US2] In `test/fretmonk_web/honest_free_promise_test.exs` add a describe block for the FAQ: GET `/` and `/pt-BR`, assert that `#landing-q-free` contains the exact answer of `contracts/public-copy.md` §1 and that the question text (`landing.faq.free.q`) is unchanged; assert the answer has no currency amount, billing period or date (definitions in spec Clarifications). Confirm it fails before T009

### Implementation for User Story 2

- [X] T009 [US2] Change the `msgstr` of `landing.faq.free.a` in `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/pt_BR/LC_MESSAGES/default.po` to the strings in `contracts/public-copy.md` §1; keep the msgid and `landing.faq.free.q` unchanged (`data-model.md` `Public price statement.msgid`, `.msgstr (pt_BR)`, `.msgstr (en)`)
- [X] T010 [US2] Extend `e2e/tests/landing-honest-free.spec.ts`: in each language open `#landing-q-free` (click its summary) and assert the answer text is visible and equals the contract string
- [X] T011 [US2] Run `mix test test/fretmonk_web/catalog_test.exs test/fretmonk_web/honest_free_promise_test.exs` and `npm --prefix e2e run test:only -- landing-honest-free`; fix failures

**Checkpoint**: US1 and US2 work independently.

---

## Phase 5: User Story 3 - Terms of use disclose optional paid features (Priority: P2)

**Goal**: `/terms` and `/pt-BR/terms` show one new paragraph (`p#terms-paid-features`) after the existing body, for visitors and signed-in users; the provisional notice and body stay word for word.

**Independent Test**: Open `/terms` and `/pt-BR/terms`; the new paragraph holds the three statements and follows the unchanged `terms.body` paragraph.

### Tests for User Story 3

- [X] T012 [US3] Add an exact assertion for `terms.paid_features` in both locales to `test/fretmonk_web/catalog_test.exs`, next to the existing terms/legal checks (strings in `contracts/public-copy.md` §1; cites `data-model.md` `Public price statement.msgid`, `.msgstr (pt_BR)`, `.msgstr (en)`); confirm it fails before T015
- [X] T013 [US3] In `test/fretmonk_web/honest_free_promise_test.exs` add a describe block for terms: GET `/terms` and `/pt-BR/terms` as a visitor and as a signed-in user (reuse the ConnCase sign-in helper the existing account tests use), assert `p#terms-paid-features` holds the contract text, is the next sibling of the `terms.body` paragraph inside `article.prose-page`, and that `#provisional-notice` and the `terms.body` text are unchanged (contract §3). Confirm it fails before T015

### Implementation for User Story 3

- [X] T014 [US3] Add `<p id="terms-paid-features">{gettext("terms.paid_features")}</p>` directly after the `terms.body` paragraph in `lib/fretmonk_web/controllers/page_html/terms.html.heex`; no heading, no component (`data-model.md` `Public price statement.caller`; research R-2)
- [X] T015 [US3] Run `mix gettext.extract --merge` so `priv/gettext/default.pot` gains `terms.paid_features`, then set its `msgstr` in `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/pt_BR/LC_MESSAGES/default.po` to the strings in `contracts/public-copy.md` §1 (`data-model.md` `Public price statement.msgid`, `.msgstr (pt_BR)`, `.msgstr (en)`); confirm the diff touches no other entry and that `mix test test/fretmonk_web/catalog_parity_test.exs` passes
- [X] T016 [US3] Extend `e2e/tests/landing-honest-free.spec.ts`: open `/terms` and `/pt-BR/terms` and assert `#terms-paid-features` is visible with the contract text and `#provisional-notice` is still visible
- [X] T017 [US3] Run `mix test test/fretmonk_web/catalog_test.exs test/fretmonk_web/catalog_parity_test.exs test/fretmonk_web/honest_free_promise_test.exs test/fretmonk_web/public_pages_test.exs` and `npm --prefix e2e run test:only -- landing-honest-free`; fix failures

**Checkpoint**: US1 to US3 work independently.

---

## Phase 6: User Story 4 - No hint of prices or a way to buy (Priority: P3)

**Goal**: Prove that no retired claim, price, billing period, purchase control or tier name appears on the six public addresses, including the `<meta>` descriptions.

**Independent Test**: `mix test test/fretmonk_web/honest_free_promise_test.exs` passes the guard block for `/`, `/pt-BR`, `/terms`, `/pt-BR/terms`, `/privacy`, `/pt-BR/privacy`.

### Tests for User Story 4

- [X] T018 [US4] In `test/fretmonk_web/honest_free_promise_test.exs` add a guard describe block that, for each of the six addresses as a visitor, collects the visible `<body>` text plus the `content` of `meta[name=description]`, `meta[property="og:description"]` and `meta[name="twitter:description"]` (those that exist), lowercases it and asserts none of the forbidden content of `contracts/public-copy.md` §4 appears: retired-claim phrases, currency amounts other than `$0` / `R$ 0`, billing-period words, `a`/`button` elements labelled pricing/upgrade/buy/subscribe/preços/assinar/comprar or with `href` containing `pricing`/`upgrade`/`checkout`, and the case-sensitive whole word `Pro`. Generate one `test` per address with `for` so a failure names the address (research R-3)
- [X] T019 [US4] Run `mix test test/fretmonk_web/honest_free_promise_test.exs`; if the guard flags existing copy that spec Clarifications say must stay (hero note, page-head descriptions), narrow the check to the spec's definition rather than editing that copy; fix any real hit

**Checkpoint**: All four stories pass independently.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [X] T020 [P] Run `npm --prefix e2e run test:only -- landing.spec` to confirm the existing landing spec still passes
- [X] T021 Run `mix test test/fretmonk_web/landing_test.exs test/fretmonk_web/controllers/page_controller_test.exs test/fretmonk_web/public_pages_seo_test.exs` to confirm the public pages are otherwise unchanged
- [X] T022 Run `npm --prefix e2e run check:groups` to confirm the new spec runs in exactly one group (expected: `account`)
- [X] T023 Run `mix precommit` and `scripts/check.sh fast`; fix every issue. Do not run the full browser suite

---

## Dependencies & Execution Order

### Phase dependencies

- Setup (T001) first; Foundational is empty
- US1 to US4 follow in priority order. The stories touch the same three files (`default.po` x2, `catalog_test.exs`, `honest_free_promise_test.exs`, `landing-honest-free.spec.ts`), so they are sequential in one session; logically they are independent, and each can be checked alone
- US4 (T018) is best run last, after US1 to US3 have changed the copy it guards
- Polish after all stories

### Within each story

- Test tasks first and failing, then the catalog/template edit, then the browser spec, then the run task

### Parallel opportunities

- Little: every story edits the same files, so almost nothing is `[P]`. If two people work at once, split by file: one on `priv/gettext/**` and `terms.html.heex` (T004, T009, T014, T015), one on tests (T002, T003, T007, T008, T012, T013, T018) and the Playwright spec (T005, T010, T016)
- T020 can run next to T021 to T022 (read-only runs, but share one server port, so run the browser run alone)

### Parallel example (two people)

```text
Person A: T004 -> T009 -> T014 -> T015      (catalogs and template)
Person B: T002, T003 -> T007, T008 -> T012, T013 -> T018   (ExUnit), then T005, T010, T016 (Playwright)
Join:     T006, T011, T017, T019, then Phase 7
```

---

## Implementation Strategy

### MVP first (User Story 1)

1. T001 baseline
2. US1 (T002 to T006): the facts label no longer says "no paid tier"
3. Stop and check: `/` and `/pt-BR` in a browser

### Incremental delivery

1. US1: facts label (the claim that must change first)
2. US2: FAQ answer (the other place the claim appears)
3. US3: terms passage (the commitment behind the wording)
4. US4: guard test over all six public addresses
5. Polish: gates, then the pre-merge manual verification below

### Notes

- Out of scope by plan: `docs/system-design/strings.*.json` and `docs/system-design/screens/source/Landing.dc.html` still carry the retired strings. Nothing in `lib`, `test`, `scripts` or `e2e/tests` reads them, and plan.md states `docs/system-design/` does not change. Raise it in the pull request description so a later design-system pass can refresh them
- Repository artifacts stay in en-US; Portuguese appears only as catalog values quoted from the contract

### Pre-merge manual verification

- Walk through the manual scenarios of `specs/056-honest-free-promise/quickstart.md`; record any deviation in the pull request description
- Open `/terms` and `/pt-BR/terms` at 1440 and 320 points wide: the new paid-features paragraph follows the unchanged body and fits the layout at both widths
- Sign in and open `/terms` again: the same paragraph appears
