# Research: Make fretmonk.app indexable by search engines

Feature 110 (`055-make-fretmonk-app-indexable-by`), GitHub issue #129. Every decision below was
taken from the current code (router, `PageController`, `FretmonkWeb.Plugs.Locale`,
`FretmonkWeb.UserAuth.put_locale/2`, `Layouts`, `root.html.heex`, `AuthController`,
`priv/static/robots.txt`, `FretmonkWeb.static_paths/0`, the screen registry test and the
conformance audit) and the spec's Clarifications. No item is left as NEEDS CLARIFICATION.

## R-01 Forcing Portuguese on `/pt-BR*`

- **Decision**: a new function plug `FretmonkWeb.Plugs.PageLanguage` (option: a language code)
  runs in a `:pt_br_page` router pipeline **after** `:browser`. It calls the existing
  `FretmonkWeb.Plugs.Locale.put_locale(conn, "pt-BR")` (sets the Gettext locale of the process and
  `conn.assigns.locale`) and assigns `:page_language` = `"pt-BR"`. It never touches the session or
  the account.
- **Rationale**: `:browser` already ends with `UserAuth.put_locale/2`, which keeps the session
  language in sync with a signed-in user's saved language (and deletes it for signed-out visitors);
  running the override afterwards leaves that behaviour exactly as today (FR-002, edge case "the
  page language wins for that response and does not change the saved preference") and only changes
  the language of this one response. `Locale.put_locale/2` already honours the test-only pseudo
  locale, so catalog tests keep working on the new routes.
- **Alternatives considered**: (a) writing `"locale"` into the session — rejected, it changes the
  visitor's language on later pages, against the spec; (b) a `?locale=` parameter — rejected by the
  Clarifications (no override parameter); (c) one wildcard `/:locale/*` scope — rejected, it would
  accept `/pt-br`, `/en` (spec: 404) and need validation code instead of three literal routes.

## R-02 Routes for the Portuguese pages

- **Decision**: three literal routes to the existing actions:
  `get "/pt-BR", PageController, :landing` in a scope piped through
  `[:browser, :pt_br_page, :redirect_if_authenticated]`, and `get "/pt-BR/terms", PageController,
  :terms`, `get "/pt-BR/privacy", PageController, :privacy` in a scope piped through
  `[:browser, :pt_br_page]`. The existing `landing/2` clause that forwards `?return_to=` runs
  unchanged for `/pt-BR?return_to=…`.
- **Rationale**: same actions means the same page, same templates and same tests; signed-in users
  hitting `/pt-BR` get `/plan` through `redirect_if_authenticated` exactly as `/` (FR-003). Other
  spellings fall through to the 404 page with no code.
- **Alternatives considered**: separate `pt_landing` actions — rejected, duplicates the controller.

## R-03 One source of truth for the six public addresses

- **Decision**: a new module `FretmonkWeb.PublicPages` (`lib/fretmonk_web/public_pages.ex`) owns
  the table `{page, language} → path` for `page ∈ [:landing, :terms, :privacy]` and
  `language ∈ ["en-US", "pt-BR"]`, and builds from it: the canonical address, the three alternates,
  the head tag map (`head/3`) and the sitemap list (`sitemap_urls/0`). Controller, layouts and the
  sitemap controller all read it. See `data-model.md`.
- **Rationale**: canonical, `og:url`, alternates and sitemap must be the same six strings
  (Clarifications); one table makes divergence impossible and keeps the routes and the head in one
  reviewable place.
- **Alternatives considered**: computing paths inline in templates — rejected, six copies of the
  same mapping.

## R-04 The site's configured public address

- **Decision**: every absolute address is `FretmonkWeb.Endpoint.url() <> path`
  (`Phoenix.VerifiedRoutes.url/1` semantics), i.e. scheme + host (+ port when not default) from
  `config :fretmonk, FretmonkWeb.Endpoint, url: …`. Production: `config/runtime.exs` sets
  `url: [host: PHX_HOST, port: 443, scheme: "https"]` → `https://fretmonk.app`. Test:
  `http://localhost:4002`. e2e: `https://localhost:<HTTPS_PORT>`. Root keeps its trailing slash
  (`<origin>/`), the others have none; query strings are never included because the path comes from
  the table, not from `conn.request_path`/`query_string`.
- **Rationale**: Clarification "every absolute address is built from the site's configured public
  address"; no markup hard-codes `fretmonk.app`. `FretmonkWeb.Plugs.CanonicalHost` keeps
  redirecting other hosts, unchanged.
- **Alternatives considered**: `conn.host` — rejected, a request on a non-canonical host (before
  redirect is enabled) would publish that host as canonical.

## R-05 Head tags in the root layout

- **Decision**: `PageController.render_page/3` assigns `:seo` (the map from
  `PublicPages.head/3`) only for the six public pages. `root.html.heex` renders
  `<Layouts.seo_head seo={@seo} />` inside `<head>` when `assigns[:seo]` is present; nothing is
  rendered otherwise (FR-005 — LiveView pages, sign-in, offline, errors never set `:seo`). The
  component emits `<meta name="description">`, one `<link rel="canonical">`, three
  `<link rel="alternate" hreflang>`, the Open Graph and Twitter tags listed in
  `contracts/head-tags.md`. All text comes from Gettext (FR-006); attribute values are escaped by
  HEEx.
- **Rationale**: the root layout is the only place that owns `<head>`; a nil-guarded assign keeps
  every other page byte-identical.
- **Alternatives considered**: a per-template `<:head>` slot — rejected, Phoenix controller
  templates have no head slot into the root layout.

## R-06 Landing title without the suffix

- **Decision**: `root.html.heex` passes `suffix={title_suffix(assigns)}` to `<.live_title>`, where
  `Layouts.title_suffix/1` returns `nil` when `assigns[:bare_title]` is true and
  `" · " <> gettext("app.name")` otherwise. `PageController.landing/2` assigns `bare_title: true`.
  `og:title` / `twitter:title` use the same full title string (`PublicPages.head/3` computes it with
  the same rule).
- **Rationale**: FR-007; the catalog title already starts with "Fretmonk —". Every other page keeps
  "[page] · Fretmonk" (`test/fretmonk_web/page_titles_test.exs` keeps passing).
- **Alternatives considered**: editing the catalog title to drop the brand — rejected, the spec
  fixes the exact title.

## R-07 Page language for links inside Portuguese pages

- **Decision**: `conn.assigns[:page_language]` is `"pt-BR"` on `/pt-BR*` and absent elsewhere.
  Templates take the landing/terms/privacy hrefs from `PublicPages.path(page, @page_language)`
  (`nil` → English path): `Layouts.landing` (top-bar lockup, footer lockup, footer terms/privacy
  links), `terms.html.heex` / `privacy.html.heex` back link. Sign-in links stay `~p"/sign-in"`.
  `Layouts.landing` and `Layouts.public` gain an optional `page_language` attr.
- **Rationale**: Clarification "Where do links inside a Portuguese public page point?".
- **Alternatives considered**: always link to English — rejected, drops the visitor out of the
  language they chose.

## R-08 Footer language links

- **Decision**: two `<a>` elements added inside the existing `.landing-footer-links` group of
  `Layouts.landing`: `#landing-language-en` → `/` (`lang="en-US" hreflang="en"`) and
  `#landing-language-pt-br` → `/pt-BR` (`lang="pt-BR" hreflang="pt-BR"`), labels from the catalog
  (`language_link.en` = "English", `language_link.pt_br` = "Português (Brasil)" in both catalogs),
  `aria-current="page"` on the link of the page's rendered language (on `/` that is the language
  selected for the response). Same footer link class and tokens; the existing footer link rule
  already provides focus ring and 44-point target (verified by `landing-layout.spec.ts` /
  `landing-a11y.spec.ts`; the new spec asserts them for the two links).
- **Rationale**: FR-008, Principle V and VIII (no new variant). `aria-current` styling, if any, is
  the existing link style (no visual selected state required by the spec).
- **Alternatives considered**: a language `<select>` — rejected, the spec asks for links, and a
  select is not crawlable.

## R-09 `robots.txt` becomes dynamic

- **Decision**: delete `priv/static/robots.txt`, remove `robots.txt` from
  `FretmonkWeb.static_paths/0`, and add `get "/robots.txt", CrawlerController, :robots` answering
  `text/plain`:

  ```text
  User-agent: *

  Sitemap: <origin>/sitemap.xml
  ```

- **Rationale**: the `Sitemap:` line must be absolute and built from the configured public
  address (FR-010, Clarifications); a static file cannot know the host. `Plug.Static` runs before
  the router, so the static file must go or it would shadow the route.
- **Alternatives considered**: generating the file at release build time — rejected, the host is a
  runtime value (`PHX_HOST`).

## R-10 Sitemap

- **Decision**: `get "/sitemap.xml", CrawlerController, :sitemap`, content type
  `application/xml; charset=utf-8`, body built from `PublicPages.sitemap_urls/0` (English landing,
  terms, privacy, then Portuguese landing, terms, privacy), each `<loc>` escaped with
  `Phoenix.HTML.html_escape/1`. No `lastmod`/`changefreq`/`priority`. Both crawler routes sit in a
  scope piped through a new `:crawler` pipeline with **no** `accepts`, session, CSRF, auth or
  locale plug, so signed-in and signed-out requests get the same body and any `Accept` header is
  served (crawlers send `*/*` or `text/html`).
- **Rationale**: FR-009 / sitemaps.org 0.9. `CrawlerController` is not `PageController`, so the
  registry test does not count these as page routes (Clarification: "not a page").
- **Alternatives considered**: an XML library — rejected, six fixed lines; a `.xml.eex` template —
  acceptable but more moving parts than a small iodata builder.

## R-11 `X-Robots-Tag: noindex` on sign-in pages

- **Decision**: `PageController.sign_in/2` adds `put_resp_header("x-robots-tag", "noindex")`
  (any query string). `AuthController` adds `plug :noindex when action in [:callback]`, so every
  outcome of `/auth/google/callback` (rendered outcome page and any redirect) carries the header.
  The offline page already sends it, unchanged. The six public pages send neither the header nor a
  robots meta tag; `robots.txt` blocks nothing, so crawlers can read the header (FR-010, FR-011).
- **Rationale**: Clarification picks the header form (issue code change 7).
- **Alternatives considered**: `<meta name="robots">` — rejected by the Clarifications.

## R-12 Preview image

- **Decision**: ship `priv/static/images/og-image.png`, 1200×630, made once by a committed script
  `e2e/scripts/render-preview-image.mjs` that uses the pinned Playwright Chromium (already in the
  image, `.autonomous.toml` `web = { playwright = "1.65.2" }`): it opens a 1200×630 page that loads
  `assets/css/tokens.css`, paints the dark background token and the logo from
  `priv/static/images/icon.svg` with the "Fretmonk" wordmark in the brand font, and writes a PNG
  screenshot. The image has no translatable text other than the product name (shared by both
  languages, spec Assumptions). An ExUnit test (`test/fretmonk_web/static_preview_image_test.exs`)
  reads the PNG signature and the IHDR chunk (bytes 16–23) and asserts width 1200 and height 630.
  `images` is already in `static_paths`, so it is served at `/images/og-image.png` and digested in
  releases; the head uses the absolute `url(~p"/images/og-image.png")`.
- **Rationale**: no image tool (ImageMagick, rsvg) is in the image and sessions must not install
  tools; Playwright is declared and renders SVG + fonts exactly as the site does. Committing the
  PNG keeps the build free of a render step.
- **Alternatives considered**: hand-written PNG encoder in Elixir — rejected, cannot rasterize the
  SVG logo; adding `image`/`vix` — rejected, a native dependency for one static file.

## R-13 Catalog keys

- **Decision**: new Gettext ids in `priv/gettext/default.pot`, `pt_BR` and `en` catalogs:
  `meta.description.landing`, `meta.description.terms`, `meta.description.privacy`,
  `meta.preview_image.alt`, `language_link.en`, `language_link.pt_br`. Exact texts in
  `contracts/catalog-keys.md` (each description 50–160 characters, checked by a unit test).
- **Rationale**: FR-006, Principle V; the parity and coverage tests (`catalog_parity_test.exs`,
  `catalog_coverage_test.exs`) pick them up.

## R-14 Screen registry and conformance audit

- **Decision**: `docs/system-design/06-screens.md` § 2 — Route column of the Landing page row
  becomes `` `/`, `/pt-BR` `` and records the footer language links in its notes; Terms becomes
  `` `/terms`, `/pt-BR/terms` ``; Privacy `` `/privacy`, `/pt-BR/privacy` ``. `e2e/support/conformance.ts`
  `VISITS` gains `"/pt-BR"`, `"/pt-BR/terms"`, `"/pt-BR/privacy"` (signed out), so the audit visits
  them in both themes at 1440 and 320. The registry test's backtick regex already reads several
  routes per row.
- **Rationale**: constitution VIII rules 1 and 2, task-list rule "every route added goes into the
  registry and the audit".

## R-15 Browser tests and group budget

- **Decision**: one new spec `e2e/tests/landing-seo.spec.ts` (Playwright project/group matched by
  `landing.*` → `account` group): Portuguese pages with `en` and no `Accept-Language`, footer
  language links (keyboard, focus, 44-point target, 320 and 1440 widths, following each link), head
  tags in the rendered DOM, `/robots.txt` and `/sitemap.xml` through the e2e host. About 8 tests; the
  `account` group stays under 400 (`npm --prefix e2e run check:groups -- --union` verifies). Existing
  `landing*.spec.ts`, `sign-in*.spec.ts` and the conformance audit spec are re-run with
  `test:only`.
- **Rationale**: constitution workflow rules (targeted runs only, no full suite in sessions).
