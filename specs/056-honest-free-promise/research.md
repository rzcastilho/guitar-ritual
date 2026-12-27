# Research: Honest free promise on public pages

No item in Technical Context was left as NEEDS CLARIFICATION: the spec's Clarifications fix every
string, and the change is copy in the existing Gettext catalogs plus one paragraph in one template.
The decisions below record how the copy is changed and checked.

## R-1: Change the copy in place, keep the msgids

- **Decision**: Edit the `msgstr` of `landing.facts.free.label` and `landing.faq.free.a` in
  `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/pt_BR/LC_MESSAGES/default.po`. The
  msgids stay, so `landing.html.heex`, `FretmonkWeb.LandingCatalog` and `default.pot` do not change
  for these two strings.
- **Rationale**: the project uses semantic msgids (`landing.*`), so a wording change is a catalog
  edit only. The element ids (`#landing-facts`, `#landing-q-free`) and the selectors of existing
  checks keep working (spec Clarifications, last item).
- **Alternatives considered**: new msgids (`landing.facts.free_to_start.label`): rejected, it adds
  template and pot churn for no behavior gain and leaves an orphan key.

## R-2: Terms passage as a new msgid and a second paragraph

- **Decision**: Add the msgid `terms.paid_features` (via `gettext("terms.paid_features")` in
  `lib/fretmonk_web/controllers/page_html/terms.html.heex`, then `mix gettext.extract --merge`),
  rendered as `<p id="terms-paid-features">` directly after the existing `<p>{gettext("terms.body")}</p>`,
  inside the same `<article class="prose-page">`. No heading, no component.
- **Rationale**: FR-006 and FR-008 require the existing provisional notice and body to stay word for
  word; appending to `terms.body` would change that string. A separate key keeps both catalogs
  testable for the exact text (SC-002), and the id gives the tests a stable selector (AGENTS.md:
  test against element ids). `catalog_parity_test.exs` already fails if either locale misses the key.
- **Alternatives considered**: appending the sentence to `terms.body` (rejected: changes a string
  the spec says stays unchanged); a `<.notice>` or new heading (rejected: the clarification says no
  new heading and no new component, and a notice would compete with the provisional notice).

## R-3: Forbidden-phrase and no-purchase checks run in ExUnit on rendered HTML

- **Decision**: One new ExUnit file, `test/fretmonk_web/honest_free_promise_test.exs`, requests the
  six public addresses (`/`, `/pt-BR`, `/terms`, `/pt-BR/terms`, `/privacy`, `/pt-BR/privacy`) as a
  visitor, extracts the visible text of `<body>` plus the `content` of
  `meta[name=description]`, `meta[property="og:description"]` and `meta[name="twitter:description"]`
  (whichever exist), lowercases it, and asserts that none of the forbidden phrases of the spec
  Clarifications appears, that no currency amount other than `$0` / `R$ 0` appears, that no billing
  period word appears, that no link or button is labelled pricing/upgrade/buy/subscribe (or
  preços/assinar/comprar), and that the word "Pro" as a whole word does not appear. A signed-in
  `/terms` request asserts the passage too (edge case "signed-in users").
- **Rationale**: the pages are static controller renders (`PageController`), so a ConnCase test is
  fast, needs no browser and covers the head descriptions, which a Playwright text check would miss.
  This mirrors the existing `@forbidden ["gráfico", "chart"]` check in `landing_test.exs`.
- **Alternatives considered**: a Playwright-only check (rejected: slower and blind to `<meta>`
  unless written specially); grepping the `.po` files (rejected: misses text composed in templates
  and would not prove what a visitor sees).

## R-4: Exact strings pinned in `catalog_test.exs`

- **Decision**: Add `landing.facts.free.label` and `landing.faq.free.a` to the `@landing_interim`
  map in `test/fretmonk_web/catalog_test.exs` with the new `{pt, en}` pairs, and add a matching
  exact assertion for `terms.paid_features` in both locales.
- **Rationale**: the map already pins the badge (`landing.hero.badge`) exactly; extending it is the
  existing idiom and guards FR-001, FR-003, FR-004 and FR-006 against drift.
- **Alternatives considered**: asserting only in rendered HTML (rejected: the catalog test pinpoints
  which locale drifted).

## R-5: Browser coverage

- **Decision**: Add one small Playwright spec, `e2e/tests/landing-honest-free.spec.ts`. Its name
  matches the `landing.*` pattern of the `account` project in `e2e/playwright.config.ts`, so it
  runs in the `account` group of `e2e/groups.json` with no change to either file. It opens `/` and
  `/pt-BR`, reads the free fact label in `#landing-facts`, opens `#landing-q-free` and reads its
  answer, and opens `/terms` and `/pt-BR/terms` and reads `#terms-paid-features`. It runs with
  `npm --prefix e2e run test:only -- landing-honest-free`.
- **Rationale**: the FAQ answer sits in a closed `<details>`; the browser check proves the visitor
  actually sees it when opened (SC-003). A handful of tests keep the `account` group well under
  the ~400-test limit.
- **Alternatives considered**: no browser spec (rejected: no proof of the opened FAQ answer in a
  real browser); editing `landing.spec.ts` (acceptable, but a separate file keeps the feature's
  checks together and the existing spec untouched).

## R-6: Surfaces left unchanged

- **Decision**: `meta.description.landing` ("… Free." / "… Grátis."), `meta.description.terms`
  ("the free guitar practice planner"), `landing.hero.note`, `landing.hero.badge`,
  `landing.start_free`, the privacy page and `docs/system-design/` stay unchanged.
- **Rationale**: spec Clarifications and FR-010 say these already agree with the new wording. The
  terms page gains a paragraph of the same prose style already documented for it (`06-screens.md`
  section 8, "Terms and privacy"), so its composition and registry row do not change.
- **Alternatives considered**: rewording the meta descriptions to "Free to start" (rejected: out of
  scope per Clarifications).
