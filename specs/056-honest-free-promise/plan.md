# Implementation Plan: Honest free promise on public pages

**Branch**: `feature/056-honest-free-promise` | **Date**: 2026-12-27 | **Spec**: [spec.md](./spec.md)

**Note**: This template is filled in by the `/speckit-plan` command; its definition describes the execution workflow.

## Summary

The landing page and FAQ promise "no paid tier", which a planned paid tier will make untrue. This
feature changes copy only: the free fact label becomes "Free to start" / "Gratuito para começar"
(value `$0` / `R$ 0` unchanged), the price FAQ answer names the five free activities and says
optional paid features may come later, and the terms page gains one paragraph disclosing optional
paid features. Technically: two `msgstr` edits in the `en` and `pt_BR` Gettext catalogs (msgids
unchanged), one new msgid `terms.paid_features` rendered as `p#terms-paid-features` after the
existing terms body, and tests that pin the exact strings and prove that no retired claim, price,
billing period, purchase control or tier name appears on the six public addresses, including the
`<meta>` descriptions. No schema, route, component or design-system change.

Assumptions (from spec Clarifications, no question left open): the meta descriptions ("… Free.",
"the free guitar practice planner") stay unchanged; the rejected alternative was rewording them,
out of scope per FR-010. The terms passage is a separate key rather than an extension of
`terms.body`; the rejected alternative would have changed a string the spec says stays word for
word (research R-2).

## Technical Context

**Language/Version**: Elixir 1.20.5 / Erlang OTP 28.5 (pinned in `mise.toml`); TypeScript only in the Playwright spec; Node 24.23 (from `mise.toml`) for the browser tests

**Primary Dependencies**: Phoenix 1.8 controllers and HEEx templates (`FretmonkWeb.PageController`, `page_html/`), Gettext (`FretmonkWeb.Gettext`), LazyHTML for ExUnit assertions, Expo for catalog parsing in tests; Playwright 1.65.2 (`@playwright/test` pinned to the image's version)

**Storage**: N/A for this feature (no table or migration). PostgreSQL 18 runs as the Docker Compose service `db` (`docker compose up --wait db`) only because the ExUnit suite and the e2e server need it, e.g. for the signed-in `/terms` check

**Testing**: ExUnit (`mix test`, ConnCase) for rendered copy and catalog strings; Playwright targeted run (`npm --prefix e2e run test:only -- landing-honest-free`); `scripts/check.sh fast` as the final gate

**Target Platform**: Web server (one Phoenix node) serving static public pages to any modern browser, 320 to 1920 points wide

**Project Type**: Web application (Phoenix monolith with LiveView and TypeScript client)

**Performance Goals**: N/A, no runtime cost change (two strings swapped, one paragraph added to a static page)

**Constraints**: Copy must match the exact strings of the spec in both languages; no price, date, purchase path or "Pro" tier name on public pages; existing element ids (`#landing-facts`, `#landing-q-free`, `#provisional-notice`) and their tests keep working

**Scale/Scope**: 3 catalog entries × 2 locales, 1 template line, 6 public addresses checked, 1 new ExUnit file, 1 new Playwright spec, 1 extended ExUnit file (`catalog_test.exs`)

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- [x] **I. Practice never stalls**: N/A, the feature changes copy on public signed-out pages; the practice session, offline queue and failure messages are untouched.
- [x] **II. Durable data on the server, timing and audio on the device**: N/A, no data is stored or read; the terms page is still rendered by the same controller for visitors and signed-in users with no ownership check involved.
- [x] **III. Timing and audio accuracy**: N/A, no timer, metronome, tuner, video or recorder code is touched.
- [x] **IV. Privacy and untrusted content**: Pass. No user data is shown or collected; the new text is static catalog copy, and the existing privacy statements in `terms.body` and `privacy.body` stay word for word.
- [x] **V. Accessible and bilingual by construction**: Pass. Every new or changed string lives in the Gettext catalog in both `pt_BR` and `en` (`catalog_parity_test.exs` fails on a missing one); the new paragraph is a plain `<p>` in the existing prose article, so heading order, contrast and focus are unchanged; the `/pt-BR/terms` address renders the Portuguese passage.
- [x] **VI. Agnostic specs, technical decisions in the plan**: Pass. `spec.md` names no framework; Gettext keys, ids and test files are decided here; the solution is the simplest possible (catalog edit plus one template line).
- [x] **VII. Autonomous development by default**: Pass. The spec fixes every string and test definition, so tasks are verifiable from `spec.md`, this plan and `tasks.md` without outside context.
- [x] **VIII. Design system conformance**: Pass. Screens touched: Landing page (picture `docs/system-design/screens/landing.png`, built from `03-domain-components.md` §25 and the landing composition in `06-screens.md` section 8) and Terms (no picture; composition in `06-screens.md` section 8, built from `02-components.md` §6.4 notice and §8). No new component, token, variant or layout: the facts label and FAQ answer change text only, and the terms paragraph uses the same `prose-page` paragraph style as `terms.body`, so the registry rows (status "Deviations recorded") and the conformance audit entries for `/`, `/pt-BR`, `/terms`, `/pt-BR/terms` stay valid; no route is added, so no registry task is needed.
- [x] **Technology Stack**: Pass. Elixir + Phoenix, Gettext for PT and EN, PostgreSQL via Docker Compose for tests; nothing added or replaced.
- [x] **Repository language**: Pass. All artifacts are in en-US; Portuguese appears only as catalog values quoted from the spec.
- [x] **Quality gates**: Pass. Server behavior has ExUnit tests; browser checks use `test:only`; the new spec lands in the `account` group (matches `landing.*`), adding a handful of tests to a group well under ~400; the final gate is `scripts/check.sh fast` plus targeted `test:only` runs; no full-suite run is scheduled; no manual step is a checkbox task (the 1440/320 comparison of the terms page goes under "Pre-merge manual verification").

**Post-design re-check (after Phase 1)**: unchanged, all gates pass. The design adds one msgid and one `<p id>` and no structure the gates above did not already cover.

## Project Structure

### Documentation (this feature)

```text
specs/056-honest-free-promise/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-1 to R-6
├── data-model.md        # Phase 1: catalog entries (no database change)
├── quickstart.md        # Phase 1: validation guide
├── contracts/
│   └── public-copy.md   # Phase 1: exact strings, terms structure, forbidden content
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
lib/fretmonk_web/controllers/page_html/
├── landing.html.heex          # unchanged (renders the changed msgids)
└── terms.html.heex            # + <p id="terms-paid-features">{gettext("terms.paid_features")}</p>

priv/gettext/
├── default.pot                # + terms.paid_features (mix gettext.extract --merge)
├── en/LC_MESSAGES/default.po  # landing.facts.free.label, landing.faq.free.a changed; + terms.paid_features
└── pt_BR/LC_MESSAGES/default.po  # same three entries in Portuguese

test/fretmonk_web/
├── catalog_test.exs           # @landing_interim gains the two changed strings; exact terms.paid_features check
└── honest_free_promise_test.exs  # new: six public addresses, forbidden phrases, price/buy/Pro guard, signed-in terms

e2e/tests/
└── landing-honest-free.spec.ts   # new: fact label, opened FAQ answer, terms passage, both languages (account group)
```

**Structure Decision**: Phoenix monolith, existing layout. Copy lives in `priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po`; the only template change is in `lib/fretmonk_web/controllers/page_html/terms.html.heex`; server tests in `test/fretmonk_web/`; the browser spec in `e2e/tests/`, picked up by the existing `account` project of `e2e/playwright.config.ts` and its group in `e2e/groups.json` (neither file changes). `docs/system-design/` does not change because no composition, component or token changes.

## Complexity Tracking

No constitution violations; nothing to justify.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| None | N/A | N/A |
