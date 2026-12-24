---

description: "Task list for Make fretmonk.app indexable by search engines"
---

# Tasks: Make fretmonk.app indexable by search engines

**Input**: Design documents from `specs/055-make-fretmonk-app-indexable-by/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/ (`public-routes.md`, `head-tags.md`, `crawler-files.md`), quickstart.md

**Tests**: Required by FR-013 (ExUnit for routes, head tags, crawler files, headers, image size; one Playwright spec). Tests sit next to the code they cover inside each story.

**Organization**: Tasks are grouped by user story. `<origin>` is `FretmonkWeb.Endpoint.url()` (research R-04). The data model has no database fields; the only constrained values are the head-map and address-table fields in `data-model.md`, cited below as `data-model.md` `Entity.field`.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1 … US4 (spec.md user stories)
- Targeted browser runs use `npm --prefix e2e run test:only -- <pattern>`; never the full suite

## Path Conventions

Single Phoenix project: `lib/fretmonk_web/`, `priv/`, `test/fretmonk_web/`, `e2e/tests/`, `e2e/support/`, `e2e/scripts/`, `docs/system-design/`.

---

## Phase 1: Setup

**Purpose**: Working baseline before touching code.

- [X] T001 Start the database (`docker compose up -d --wait db`), run `mix deps.get`, and confirm `mix test test/fretmonk_web/controllers/page_controller_test.exs test/fretmonk_web/screen_registry_test.exs` passes untouched, so later failures are attributable to this feature

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: The single address table and the language-forcing plug that every story reads.

**⚠️ CRITICAL**: No user story starts before T002 and T004 are done.

- [X] T002 Create `lib/fretmonk_web/public_pages.ex` (`FretmonkWeb.PublicPages`) with the address table of `data-model.md` § 1 (`PublicPage.page`, `PublicPage.language`, `PublicPage.path`) and `pages/0`, `path/2` (`nil`/`"en-US"` give the English path), `canonical_url/2` (prefix `FretmonkWeb.Endpoint.url()`; no query or fragment), `alternates/1` (`en`, `pt-BR`, `x-default` in that order, identical for both language versions) and `sitemap_urls/0` in the sitemap order; no `head/3` yet (research R-03, R-04)
- [X] T003 [P] Create `test/fretmonk_web/public_pages_seo_test.exs` covering the address table: six distinct canonical URLs starting with the test origin, root keeps `/` and no other path ends in `/`, no `?` or `#` in any URL, `alternates/1` exact list for each of the six entries, `sitemap_urls/0` order
- [X] T004 [P] Create `lib/fretmonk_web/plugs/page_language.ex` (`FretmonkWeb.Plugs.PageLanguage`, `init/1` takes the language, `call/2`): set the response language with the existing `FretmonkWeb.Plugs.Locale.put_locale/2` (read `lib/fretmonk_web/plugs/locale.ex` first), assign `:page_language` and `:locale`; MUST NOT write the session or the account (research R-01, `data-model.md` § 3)

**Checkpoint**: address table and plug ready.

---

## Phase 3: User Story 1 - Portuguese-speaking visitor finds Fretmonk in search (Priority: P1) 🎯 MVP

**Goal**: `/pt-BR`, `/pt-BR/terms`, `/pt-BR/privacy` always answer in Portuguese; `/`, `/terms`, `/privacy` unchanged.

**Independent Test**: request the three Portuguese addresses with no and with an English `accept-language`: Portuguese both times; `/` with no preference stays English; signed-in `/pt-BR` redirects to the plan page; `/pt-br`, `/pt`, `/en` are 404.

- [X] T005 [US1] In `lib/fretmonk_web/router.ex` add the `:pt_br_page` pipeline (`plug FretmonkWeb.Plugs.PageLanguage, "pt-BR"`) and the literal routes `GET /pt-BR` (`:browser`, `:pt_br_page`, `:redirect_if_authenticated`, `PageController :landing`), `GET /pt-BR/terms` and `GET /pt-BR/privacy` (`:browser`, `:pt_br_page`) per `contracts/public-routes.md`; add no route for `/pt-br`, `/pt`, `/en`; keep the `/?return_to=…` forwarding working for `/pt-BR` through the same action
- [X] T006 [US1] Make the root document language follow the forced language: in `lib/fretmonk_web/components/layouts.ex` and `lib/fretmonk_web/components/layouts/root.html.heex` let `html_lang` use `assigns[:page_language]` (`pt-BR` on `/pt-BR*`, unchanged `html_lang/0` elsewhere); pass `page_language` from `lib/fretmonk_web/controllers/page_controller.ex` only if the layout cannot read the conn assign directly
- [X] T007 [US1] Extend `test/fretmonk_web/controllers/page_controller_test.exs`: the three `/pt-BR*` pages answer 200 in Portuguese with no `accept-language` and with `accept-language: en` and `<html lang="pt-BR">`; `/` with no preference stays English (FR-002); signed-in `/pt-BR` redirects to `/plan`; signed-in `/pt-BR/terms` renders Portuguese and leaves the session `"locale"` and the account `locale` unchanged; `/pt-BR?return_to=/plan` redirects like `/?return_to=/plan`; `/pt-br`, `/pt`, `/en` answer 404

**Checkpoint**: US1 works alone — MVP.

---

## Phase 4: User Story 2 - Search results show a proper title, description and preview (Priority: P1)

**Goal**: each of the six pages carries description, one canonical, three alternates and full Open Graph / Twitter tags; landing title has no suffix; the preview image exists; no other page carries these tags.

**Independent Test**: fetch the six pages and compare the head with `contracts/head-tags.md`; fetch `/sign-in`, `/offline`, a 404 and a signed-in LiveView page and find none of the tags; fetch `/images/og-image.png` and read 1200x630.

- [X] T008 [US2] Add the four catalog ids `meta.description.landing`, `meta.description.terms`, `meta.description.privacy`, `meta.preview_image.alt` with the texts of `contracts/head-tags.md` (each description 50–160 characters, per `data-model.md` `SeoHead.description`) to `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/pt_BR/LC_MESSAGES/default.po`, referenced from `lib/fretmonk_web/public_pages.ex` so `mix gettext.extract --merge` keeps them (T009 adds the calls; run the extract after T009)
- [X] T009 [US2] Add `head/3` (`page`, `url_language`, `rendered_locale`) to `lib/fretmonk_web/public_pages.ex` returning the head map of `data-model.md` § 2 (`SeoHead.title`, `description`, `canonical`, `alternates`, `image`, `image_alt`, `locale`, `locale_alternate`, `site_name`): canonical and alternates from the address, text and `og:locale` from the rendered language, `image` = `url(~p"/images/og-image.png")` style absolute address on `<origin>`; then run `mix gettext.extract --merge` and fill the `pt_BR` and `en` entries of T008
- [X] T010 [US2] In `lib/fretmonk_web/components/layouts.ex` add `seo_head/1` rendering exactly the tags of `contracts/head-tags.md` (one `description`, one `canonical`, three `alternate` links, the Open Graph and Twitter set), and `title_suffix/1` so the landing `<title>` is the catalog title alone (research R-05, R-06); in `lib/fretmonk_web/components/layouts/root.html.heex` render `seo_head` only when `@seo` is assigned and use `title_suffix` for the title (FR-005, FR-007)
- [X] T011 [US2] In `lib/fretmonk_web/controllers/page_controller.ex` assign `:seo` from `PublicPages.head/3` in `landing`, `terms` and `privacy` (address language = `"pt-BR"` when `conn.assigns[:page_language] == "pt-BR"`, else `"en-US"`; rendered language from the active locale) and the bare-title flag for the landing page; no other controller assigns `:seo`
- [X] T012 [P] [US2] Create `e2e/scripts/render-preview-image.mjs`: render `priv/static/images/icon.svg` plus the "Fretmonk" wordmark on the dark background token at 1200x630 with Playwright Chromium (`@playwright/test` from `e2e/node_modules`) into `priv/static/images/og-image.png` (research R-12, `data-model.md` § 5)
- [X] T013 [US2] Run `node e2e/scripts/render-preview-image.mjs` once and commit the resulting `priv/static/images/og-image.png` (1200x630 PNG)
- [X] T014 [P] [US2] Create `test/fretmonk_web/static_preview_image_test.exs` reading the IHDR chunk of `priv/static/images/og-image.png` and asserting width 1200, height 630 (FR-012, SC-006)
- [X] T015 [US2] Create `test/fretmonk_web/seo_head_test.exs` with `LazyHTML`: for each of the six addresses, exactly one canonical, three alternates, one of each tag, values from the table in `contracts/head-tags.md` and `<html lang>`; landing title contains the product name once in both languages; `/?utm_source=x` and `/terms?a=1` keep query out of every URL; `/` with `accept-language: pt-BR` renders Portuguese and `og:locale` `pt_BR` but canonical `<origin>/`; no `description`, canonical, alternates or preview tags on `/sign-in`, `/offline`, a 404 and a signed-in `/plan` and `/gallery`
- [X] T016 [US2] Extend `test/fretmonk_web/public_pages_seo_test.exs` with `head/3`: every description is 50–160 characters in both catalogs, has no markup, and the three page descriptions differ per language (`data-model.md` `SeoHead.description`); every URL starts with the origin; then run `mix test test/fretmonk_web/catalog_parity_test.exs test/fretmonk_web/catalog_coverage_test.exs test/fretmonk_web/page_titles_test.exs` and fix any page-title test the landing title change affects

**Checkpoint**: US1 and US2 work; head complete for six pages.

---

## Phase 5: User Story 3 - Crawlers discover every public page and both languages (Priority: P2)

**Goal**: dynamic `/robots.txt` and `/sitemap.xml`; landing footer language links; links inside Portuguese pages stay Portuguese.

**Independent Test**: sitemap has exactly six `<loc>` in order; robots has one `Sitemap:` line and no `Disallow`; landing footer has English and Português (Brasil) links that reach each version.

- [X] T017 [US3] Create `lib/fretmonk_web/controllers/crawler_controller.ex` with `robots/2` (200, `text/plain; charset=utf-8`, body exactly as in `contracts/crawler-files.md`) and `sitemap/2` (200, `application/xml; charset=utf-8`, six XML-escaped `<loc>` from `PublicPages.sitemap_urls/0`, no `lastmod`, `changefreq` or `priority`); add the `:crawler` pipeline (no `accepts`, session, CSRF, auth or locale) and `GET /robots.txt`, `GET /sitemap.xml` in `lib/fretmonk_web/router.ex`
- [X] T018 [US3] Delete `priv/static/robots.txt` and remove `robots.txt` from `static_paths/0` in `lib/fretmonk_web.ex` so `Plug.Static` does not shadow the route (research R-09)
- [X] T019 [P] [US3] Create `test/fretmonk_web/controllers/crawler_controller_test.exs`: status, content types, exact robots body (one `Sitemap:` line with the test origin, zero `Disallow`), sitemap with six `loc` in order starting with the test origin, same body when signed in, served with `Accept: text/html`
- [X] T020 [US3] Add the catalog ids `language_link.en` ("English") and `language_link.pt_br` ("Português (Brasil)") to `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/pt_BR/LC_MESSAGES/default.po` (texts in `contracts/head-tags.md`), used by T021
- [X] T021 [US3] In `lib/fretmonk_web/components/layouts.ex` (`Layouts.landing`, inside `.landing-footer-links`) add the footer language links `#landing-language-en` (`/`, `lang="en-US"`, `hreflang="en"`) and `#landing-language-pt-br` (`/pt-BR`, `lang="pt-BR"`, `hreflang="pt-BR"`) with the existing footer link class and tokens, `aria-current="page"` on the link of the rendered language, accessible name and visible label from the catalog, 44-point target (no new component variant; research R-08); run `mix gettext.extract --merge` afterwards
- [X] T022 [US3] Keep links in Portuguese pages Portuguese per the table of `contracts/public-routes.md` ("Internal links on Portuguese pages"): landing top-bar lockup, `#landing-footer-lockup`, footer terms/privacy links in `lib/fretmonk_web/components/layouts.ex`, and `#back-link` in `lib/fretmonk_web/controllers/page_html/terms.html.heex` and `lib/fretmonk_web/controllers/page_html/privacy.html.heex`, all built through `PublicPages.path/2` with `assigns[:page_language]`; sign-in links stay `/sign-in` (research R-07)
- [X] T023 [US3] Extend `test/fretmonk_web/controllers/page_controller_test.exs` (or `seo_head_test.exs`): landing footer has both language links with `lang`, `hreflang`, hrefs, catalog labels and `aria-current` on the current one in each language; on `/pt-BR*` the lockups, footer terms/privacy links and back links point to `/pt-BR*` addresses while `#landing-sign-in` stays `/sign-in`; English pages keep their current links

**Checkpoint**: US3 works alone on top of the foundation.

---

## Phase 6: User Story 4 - Sign-in pages stay out of search results (Priority: P2)

**Goal**: `/sign-in` (any query) and `/auth/google/callback` (every outcome) answer `X-Robots-Tag: noindex`; the six public pages and the robots file do not block them.

**Independent Test**: `curl -I` the sign-in page with and without `return_to`, and the callback: header present; the six public pages: header absent.

- [X] T024 [US4] Add `put_resp_header("x-robots-tag", "noindex")` to `sign_in/2` in `lib/fretmonk_web/controllers/page_controller.ex` and as a plug on the callback action in `lib/fretmonk_web/controllers/auth_controller.ex`, so every outcome (success, redirect, error render) carries it (research R-11); leave `/offline` unchanged
- [X] T025 [P] [US4] Add header tests to `test/fretmonk_web/controllers/page_controller_test.exs` (`/sign-in` with and without `return_to`, `outcome`, `deleted`: present; the six public pages: absent and no `meta[name=robots]`)
- [X] T026 [P] [US4] Add header tests to `test/fretmonk_web/controllers/auth_controller_test.exs` for `/auth/google/callback` on every outcome the existing tests cover, and add to `crawler_controller_test.exs` an assertion that robots does not disallow `/sign-in` or `/auth`

**Checkpoint**: all four stories independently functional.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [X] T027 [P] Update `docs/system-design/06-screens.md` § 2: add `/pt-BR`, `/pt-BR/terms`, `/pt-BR/privacy` to the Route column of the existing Landing page, Terms and Privacy rows, and record the landing footer language links in the Landing page row (FR-014); run `mix test test/fretmonk_web/screen_registry_test.exs`
- [X] T028 [P] Add `/pt-BR`, `/pt-BR/terms`, `/pt-BR/privacy` to `VISITS` in `e2e/support/conformance.ts` (constitution VIII rule 2)
- [X] T029 Create `e2e/tests/landing-seo.spec.ts` (lands in the `account` group via `landing.*`, about 8 tests): `/pt-BR` Portuguese with no language preference; head of `/` and `/pt-BR` through the e2e host; footer language links follow-through, `aria-current`, keyboard focus, 44-point target and no horizontal overflow at 320 and 1440 widths; `/robots.txt` and `/sitemap.xml` use the e2e origin; `X-Robots-Tag` on `/sign-in?return_to=/plan` and absent on `/`
- [X] T030 Run, in order, `npm --prefix e2e run test:only -- landing-seo`, `… -- landing`, `… -- sign-in`, `… -- gallery-conformance-audit`, then `npm --prefix e2e run check:groups -- --union` (account group ≤ 400 tests); fix regressions (the landing title change and footer links may affect `landing.spec.ts` and `landing-a11y.spec.ts`)
- [X] T031 Run `mix format`, `mix precommit` and `scripts/check.sh fast`; fix every pending issue (including `gettext.extract --check-up-to-date`); never run the full browser suite

---

## Dependencies & Execution Order

- Phase 1 → Phase 2 → stories. T002 blocks T003, T005, T009, T017; T004 blocks T005.
- **US1** (T005–T007) needs only Phase 2. **MVP stops here.**
- **US2** (T008–T016) needs Phase 2 and T006 (document language) for the `pt-BR` head tests; T009 needs T008, T010 needs T009, T011 needs T010, T013 needs T012, T015 needs T011 and T013.
- **US3** (T017–T023) needs Phase 2; T021–T023 touch `layouts.ex` and the page templates, so they follow US2's edits of the same files (T010, T011); T022 needs T021's markup. T017 and T018 are independent of US1/US2.
- **US4** (T024–T026) needs only Phase 2; T024 shares `page_controller.ex` with T011 and T026 shares `crawler_controller_test.exs` with T019, so run them after those.
- **Polish** needs all stories; T027 needs T005 (routes), T029 needs T021 and T017, T030 after T029, T031 last.
- Tasks that edit the same file are never marked [P]: `router.ex` (T005, T017), `layouts.ex` (T006, T010, T021, T022), `page_controller.ex` (T006, T011, T024), `page_controller_test.exs` (T007, T023, T025), the three catalog files (T008, T020).

## Parallel Execution Examples

- **Foundational**: T003 (`public_pages_seo_test.exs`) and T004 (`plugs/page_language.ex`) after T002.
- **US2**: T012 (image script) and T014 (image test) alongside T008–T011.
- **US3**: T019 (crawler tests) alongside T020.
- **US4**: T025 and T026 together.
- **Polish**: T027 and T028 together.
- Different stories can run in parallel by separate developers after Phase 2 only if the shared-file ordering above is respected; one developer should go US1 → US2 → US3 → US4.

## Implementation Strategy

- **MVP**: Phase 1, Phase 2, US1 (stable Portuguese addresses). Add US2 next: both are P1, and without the head tags engines still guess languages.
- **Incremental delivery**: US1 → US2 → US3 → US4 → Polish; run the story's ExUnit file after each story and `mix test` of touched files before moving on.
- **Final gate**: T030 targeted browser runs plus `scripts/check.sh fast` (T031).
- **Manual checks (not tasks)**: see "Pre-merge manual verification" below.

### Pre-merge manual verification

These steps need a person judging the page by eye or the live production site with search-console
and link-preview accounts, which no headless session has. They are performed by the operator and
are deliberately NOT checkbox tasks: do not re-add them as tasks and do not record a "pending" result.

- Compare the landing footer (`/` and `/pt-BR`) with `docs/system-design/screens/landing.png` at
  1440 px wide and check it at 320 px (no overflow, both links reachable); record the result in the
  pull request description.
- After deploy, submit `https://fretmonk.app/sitemap.xml` to Google Search Console and Bing Webmaster
  Tools and request indexing of `/` and `/pt-BR` (quickstart "Post-deploy"); record date and console
  results, with any reported tag or sitemap errors, in `docs/operations/go-live-log.md` (SC-005).
- After deploy, share `/` and `/pt-BR` in a link-preview debugger and confirm title, description and
  image; record date, tool and outcome in `docs/operations/go-live-log.md` (SC-006).
