# Feature Specification: Make fretmonk.app indexable by search engines

**Feature Branch**: `feature/055-make-fretmonk-app-indexable-by`

**Created**: 2026-12-23

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/ad-hoc/110-make-fretmonk-app-indexable-by.md (GitHub issue #129: Make fretmonk.app indexable by search engines)"

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Portuguese-speaking visitor finds Fretmonk in search (Priority: P1)

A Portuguese-speaking guitarist searches the web. Today the public pages answer in a language picked from the visitor's browser preferences, and a crawler that sends no language preference always gets English, so Portuguese never reaches a search index. The product gains stable Portuguese addresses for its three public pages (landing, terms, privacy) that always answer in Portuguese, next to the existing English ones.

**Why this priority**: Portuguese is half of the product's audience and is invisible to search today. Stable per-language addresses are the base every other part of this feature (tags, sitemap, language links) refers to.

**Independent Test**: Request the Portuguese landing, terms and privacy addresses with no language preference and with an English language preference; all three answer in Portuguese both times. Request the existing root address with no language preference and see English, as before.

**Acceptance Scenarios**:

1. **Given** a visitor (or crawler) with no language preference, **When** they open `/pt-BR`, `/pt-BR/terms` or `/pt-BR/privacy`, **Then** each page answers successfully, entirely in Portuguese.
2. **Given** a visitor whose browser prefers English, **When** they open `/pt-BR`, **Then** the page is still in Portuguese.
3. **Given** a visitor, **When** they open `/`, `/terms` or `/privacy`, **Then** the language is chosen exactly as before this feature (from their language preference, English when none is sent).
4. **Given** a signed-in user, **When** they open `/pt-BR`, **Then** they are sent to their plan page, as they are from `/` today.

---

### User Story 2 - Search results show a proper title, description and preview (Priority: P1)

A search engine or a social network reads a public page and shows its title, a description, the canonical address, its language alternates and a preview card. Each public page, in each language, carries the head information that makes this possible, and the landing title no longer repeats the product name.

**Why this priority**: Without a description, canonical address and language alternates, engines guess, pick the wrong version or show duplicates of the English and Portuguese pages.

**Independent Test**: Fetch each of the six public pages and check the head: description in the page's language, one canonical address pointing to the page itself, language alternates for English, Portuguese and the default, and preview-card tags with a 1200x630 image. Fetch a non-public page and see none of these.

**Acceptance Scenarios**:

1. **Given** any of the six public pages, **When** its head is read, **Then** it has a description in the page's language, a canonical address (the page's own address on the site's public host, `fretmonk.app` in production), and preview tags for link sharing (title, description, image, address, language) in both Open Graph and Twitter card forms.
2. **Given** any of the six public pages, **When** its head is read, **Then** it lists language alternates: English and the default language point to the English version of that page (`/`, `/terms`, `/privacy`), and Portuguese (Brazil) points to the Portuguese version (`/pt-BR`, `/pt-BR/terms`, `/pt-BR/privacy`).
3. **Given** the landing page in either language, **When** its title is read, **Then** the product name appears once, not twice.
4. **Given** a page that is not one of the six public pages (for example the plan or a gallery page), **When** its head is read, **Then** it carries no description, canonical, alternates or preview tags.
5. **Given** the preview image address in the tags, **When** it is requested, **Then** it returns a 1200x630 PNG derived from the existing logo.

---

### User Story 3 - Crawlers discover every public page and both languages (Priority: P2)

A crawler needs to find all six public pages without guessing. The site publishes a sitemap listing them, the robots file points to it, and the landing footer links to both language versions so people and crawlers alike can move between them.

**Why this priority**: Tags help once a page is found; the sitemap and links make sure it is found. It is below P1 because the pages are already reachable from `/`, so discovery is slower, not blocked.

**Independent Test**: Fetch the sitemap and see exactly six addresses on the site's public host (`fretmonk.app` in production); fetch the robots file and see the sitemap line and no blocking rules; open the landing footer and follow the language links.

**Acceptance Scenarios**:

1. **Given** the site is running, **When** the sitemap is requested, **Then** it is a valid sitemap listing exactly the six public addresses, built from the host the site is served on (the production host in production).
2. **Given** the robots file, **When** it is read, **Then** it contains a line naming the sitemap address and no rule that disallows any path.
3. **Given** the landing page in either language, **When** its footer is read, **Then** it has links to the English and the Portuguese versions of the landing page, each with an accessible name and a visible label, and following each link reaches that version.

---

### User Story 4 - Sign-in pages stay out of search results (Priority: P2)

Sign-in addresses carry variants (for example a return-to parameter) that would otherwise appear in search results as many near-identical pages. The sign-in page and the page that reports the sign-in outcome tell search engines not to index them, while still being crawlable so the instruction can be read.

**Why this priority**: Prevents low-value, duplicate results once the site is indexed. It matters after discovery works, hence P2.

**Independent Test**: Request the sign-in page (with and without a return-to parameter) and the sign-in outcome page and see the do-not-index instruction in the response; request the landing page and see none.

**Acceptance Scenarios**:

1. **Given** the sign-in page, with or without extra parameters, **When** it is requested, **Then** the response tells search engines not to index it.
2. **Given** the sign-in outcome page, **When** it is requested, **Then** the response tells search engines not to index it.
3. **Given** any of the six public pages, **When** requested, **Then** no do-not-index instruction is present.
4. **Given** the robots file, **When** read, **Then** it does not block the sign-in addresses, so crawlers can read the do-not-index instruction.

---

### Edge Cases

- A crawler requests a Portuguese page with an `accept-language` header for another language: the page stays Portuguese; the language of `/pt-BR*` never depends on the request.
- A signed-in user opens `/pt-BR/terms` or `/pt-BR/privacy`: they see the page in Portuguese (only the landing redirects signed-in users, as `/` does today).
- A request to the site on a host other than `fretmonk.app` (staging, local): other hosts keep redirecting to `fretmonk.app` as today; the sitemap, robots sitemap line and canonical addresses are built from the site's configured public address, so local and test environments produce addresses on their own host.
- A visitor whose language preference is Portuguese follows the English link to `/`: they see Portuguese, because `/` keeps choosing its language from the preference (accepted; see Clarifications).
- `/pt-BR?return_to=…`: forwarded to sign-in exactly as `/?return_to=…` is.
- `/pt-br`, `/pt`, `/en`: not supported; answered as unknown addresses (404).
- A user's language preference or session language differs from the page language on `/pt-BR*`: the page language wins for that response and does not change the saved preference.
- Query parameters on public pages (for example campaign tags): the canonical address omits them.

## Clarifications

### Session 2026-12-23 (clarify reviewer)

Sources: issue #129 (seed `specs/autonomous/ad-hoc/110-make-fretmonk-app-indexable-by.md`), `.specify/memory/constitution.md`, `docs/system-design/06-screens.md` and the current router, page controller, root layout and landing footer. "Default" marks an assumed conventional choice; "Derived" cites its source.

- Q: Which host do the canonical, alternate, preview-image and sitemap addresses use? → A (Derived, issue code change 5, resolves the FR-004 / edge-case conflict): every absolute address is built from the site's configured public address (scheme + host), which is `https://fretmonk.app` in production. Tests assert the test environment's own host. No address hard-codes `fretmonk.app` in page markup.
- Q: What are the exact canonical addresses? → A (Default): `<origin>/`, `<origin>/terms`, `<origin>/privacy`, `<origin>/pt-BR`, `<origin>/pt-BR/terms`, `<origin>/pt-BR/privacy` — root keeps its trailing slash, no other address has one, and query strings and fragments are always dropped. The same six strings are used for canonical, `og:url`, the alternates and the sitemap.
- Q: Which alternates does each page list? → A (Derived, issue code change 2): exactly three `rel="alternate"` links per page: `hreflang="en"` and `hreflang="x-default"` to the English address of that page, `hreflang="pt-BR"` to its Portuguese address. Both language versions of a page list the same three.
- Q: What does a visitor whose language preference is Portuguese get when following the English language link (`/`)? → A (Derived, issue code change 1: "`/` keeps its current behavior"): `/` still answers in the preferred language, so that visitor sees Portuguese. This is accepted; no English-only address (such as `/en`) and no language-override parameter is added. Crawlers send no preference and get English at `/`, which is what `hreflang="en"` needs.
- Q: Is the head language of a Portuguese page Portuguese too? → A (Default): yes. On `/pt-BR*` the document language attribute is `pt-BR`, and all text in the head and body (title, description, preview tags, footer, back link) comes from the Portuguese catalog. On `/`, `/terms`, `/privacy` the document language follows the selected language as today.
- Q: Where do links inside a Portuguese public page point? → A (Default, keeps the language a visitor chose): on `/pt-BR`, `/pt-BR/terms` and `/pt-BR/privacy`, links to the landing, terms and privacy pages (brand lockup, footer links, back link) point to the Portuguese addresses. Links to sign-in stay `/sign-in` (its language is chosen as today; it is not indexed). English pages keep their current links.
- Q: How many description texts? → A (Default): one per page and language — six catalog entries (landing, terms, privacy × English, Portuguese), each 50 to 160 characters, plain text, describing that page (the landing one describes the product: guitar practice plans, practice tools, free). Duplicate descriptions across pages are avoided because engines treat them as low quality.
- Q: How is the duplicated landing title fixed? → A (Default): the landing page's `<title>` is exactly its catalog title with no " · Fretmonk" suffix (EN `Fretmonk — your guitar practice, one block at a time`, PT `Fretmonk — seu estudo de guitarra, um bloco por vez`). Every other page keeps the "[page] · Fretmonk" form. The product name appears exactly once in the landing title.
- Q: What is the exact set of preview tags? → A (Default, Open Graph / Twitter conventions): `og:type` = `website`; `og:site_name` = product name; `og:title` = the page's `<title>`; `og:description` = the page description; `og:url` = the canonical address; `og:image` = absolute address of the preview image, with `og:image:width` 1200, `og:image:height` 630 and `og:image:alt` (catalog text, both languages); `og:locale` = `en_US` or `pt_BR` per page language, and `og:locale:alternate` = the other one; `twitter:card` = `summary_large_image`, `twitter:title`, `twitter:description`, `twitter:image` with the same values. No Twitter site/creator handle (none exists).
- Q: What is the "sign-in outcome page"? → A (Derived, router): the page the sign-in callback renders (`/auth/google/callback`) for every outcome. It and `/sign-in` (any query string, including `return_to`, `outcome`, `deleted`) answer with the response header `X-Robots-Tag: noindex` (issue code change 7 says "header"). The offline page already sends it and is unchanged. The six public pages send no `X-Robots-Tag` header and no robots meta tag.
- Q: What does the sitemap contain? → A (Default, sitemaps.org protocol): `GET /sitemap.xml` answers 200 with an XML content type, a `<urlset>` in the sitemaps.org 0.9 namespace and exactly six `<url><loc>` entries, the six canonical addresses in the order English landing, terms, privacy, then Portuguese landing, terms, privacy. No `lastmod`, `changefreq` or `priority`. It is public for signed-in and signed-out visitors alike, and is not a page (no layout, no registry row).
- Q: What does the robots file contain? → A (Derived, issue code change 6): one `User-agent: *` group with no `Disallow` and no `Allow` lines, and one line `Sitemap: <origin>/sitemap.xml` (`https://fretmonk.app/sitemap.xml` in production). The commented-out ban example is removed.
- Q: How do the footer language links look and behave? → A (Default, constitution V and VIII): two links in the existing landing footer link group, labelled with each language's own name ("English", "Português (Brasil)") from the catalog, each carrying `lang` and `hreflang` for its language; the link to the page's own language is marked `aria-current="page"`. They reuse the existing footer link style (no new component variant). The landing rows in `docs/system-design/06-screens.md` record them.
- Q: Does `/pt-BR` handle the old `?return_to=` forwarding like `/`? → A (Default, same page): yes, `/pt-BR?return_to=…` behaves exactly as `/?return_to=…` does today.
- Q: Are other spellings (`/pt-br`, `/pt`, `/en`) supported? → A (Default): no; only the exact `/pt-BR` prefix. Other spellings answer as any unknown address does (404).
- Q: Does a signed-in user's saved or session language change on `/pt-BR/terms` or `/pt-BR/privacy`? → A (Default, edge case already stated): no. The Portuguese language applies to that response only; the saved preference and the session language are left as they were.
- Q: How do the new routes satisfy the screen registry (constitution VIII, rule 1 and 2)? → A (Derived, constitution): `/pt-BR`, `/pt-BR/terms` and `/pt-BR/privacy` are added to the Route column of the existing Landing page, Terms and Privacy rows of `06-screens.md` section 2 (same screens, another language), so the registry test and the runtime conformance audit cover them. `/sitemap.xml` is not a page route.
- Q: How is the preview image verified? → A (Default): an automated test reads the shipped PNG and asserts it is 1200x630. Whether social networks render the card (SC-006 second half) and console results (SC-005) are post-deploy manual checks, not automated gates.
- Note: the issue's "Process" suggestion (skip the full spec cycle) and "Public gallery" note are scope/process remarks, not instructions to the implementer; the full cycle runs and the gallery stays out of scope.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The system MUST serve the landing, terms and privacy pages in Portuguese at `/pt-BR`, `/pt-BR/terms` and `/pt-BR/privacy`, regardless of the visitor's language preference, session or request headers.
- **FR-002**: The system MUST keep the behavior of `/`, `/terms` and `/privacy` unchanged, including language selection from the visitor's preference with English when none is sent.
- **FR-003**: A signed-in user opening `/pt-BR` MUST be sent to their plan page, as for `/`.
- **FR-004**: Each of the six public pages MUST carry, in its head: a description in the page's language; exactly one canonical address, built from the site's configured public address (`https://fretmonk.app` in production), with no query string (the six addresses are listed in Clarifications); exactly three language alternates (`en` and `x-default` to the English address of that page, `pt-BR` to the Portuguese address); and the Open Graph and Twitter card tags listed in Clarifications (`og:type`, `og:site_name`, `og:title`, `og:description`, `og:url`, `og:image` with width 1200, height 630 and alt text, `og:locale` and `og:locale:alternate`, `twitter:card` = `summary_large_image`, `twitter:title`, `twitter:description`, `twitter:image`). On `/pt-BR*` the document language is `pt-BR`.
- **FR-005**: Pages that are not among the six public pages MUST NOT carry the description, canonical, alternates or preview tags.
- **FR-006**: The system MUST provide six new description texts (landing, terms, privacy, each in English and Portuguese, 50 to 160 characters each), the preview image alt text and the two language link labels through the text catalog, with no interface or head text hard-coded.
- **FR-007**: The landing page `<title>` MUST be exactly its catalog title with no product-name suffix, so the product name appears once, in both languages; every other page keeps the "[page] · Fretmonk" form.
- **FR-008**: The landing footer MUST link to the English (`/`) and the Portuguese (`/pt-BR`) versions of the landing page, labelled "English" and "Português (Brasil)" from the catalog, each with `lang` and `hreflang` for its language, the current language marked `aria-current="page"`, using the existing footer link style, keyboard-operable with visible focus, an accessible name and a 44-point touch target, at 320 to 1920 points wide. On the Portuguese public pages, links to the landing, terms and privacy pages MUST point to their Portuguese addresses.
- **FR-009**: The system MUST serve `/sitemap.xml` with status 200 and an XML content type: a sitemaps.org 0.9 `<urlset>` with exactly six `<url><loc>` entries (the six canonical addresses, English then Portuguese, each landing, terms, privacy), built from the site's configured public address, with no `lastmod`, `changefreq` or `priority`, for signed-in and signed-out visitors alike.
- **FR-010**: The robots file MUST contain a `User-agent: *` line, exactly one `Sitemap:` line with the sitemap's absolute address (`https://fretmonk.app/sitemap.xml` in production), and no `Disallow` line.
- **FR-011**: The sign-in page (`/sign-in`, any query string) and the sign-in outcome page (the page rendered by the sign-in callback, every outcome) MUST answer with the response header `X-Robots-Tag: noindex`; the six public pages MUST NOT send that header or a robots meta tag.
- **FR-012**: The system MUST ship one 1200x630 PNG preview image derived from the existing logo, served from the site's static assets, and referenced by the preview tags with an absolute address.
- **FR-013**: Automated tests MUST cover: head tags per page and language (including the landing title and the document language); absence of the tags on a non-public page; sitemap contents; robots file contents; the `X-Robots-Tag: noindex` header present on sign-in (with and without `return_to`) and on the sign-in outcome page and absent on the six public pages; the Portuguese pages answering in Portuguese without a language preference and with an English one; a signed-in user on `/pt-BR` redirected to the plan page; and the preview image being 1200x630. The landing and sign-in browser specs MUST keep passing.
- **FR-014**: The screen registry (`docs/system-design/06-screens.md`, section 2) MUST list `/pt-BR`, `/pt-BR/terms` and `/pt-BR/privacy` in the Route column of the existing Landing page, Terms and Privacy rows, and the Landing page row MUST record the footer language links.

### Key Entities

- **Public page**: One of six pages open to everyone without signing in: landing, terms, privacy, each in English and Portuguese. Attributes: address, language, title, description, canonical address, language alternates.
- **Language version**: The English or Portuguese rendering of a public page, with its own stable address.
- **Sitemap**: The list of the six public addresses published for crawlers.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of the six public pages return a successful response with a description, a canonical address, three language alternates and a full set of preview tags, verified by automated tests.
- **SC-002**: The three Portuguese pages return Portuguese content in 100% of requests, including requests with no language preference or an English one.
- **SC-003**: The sitemap lists exactly six addresses and the robots file contains one sitemap line and zero disallow rules.
- **SC-004**: 0 non-public pages carry canonical, alternates or preview tags; the sign-in and sign-in outcome pages carry the do-not-index instruction in 100% of variants tested, and the six public pages carry it in 0%.
- **SC-005** (post-deploy manual check): After the owner submits the sitemap to the search consoles (a manual step outside this feature), both `/` and `/pt-BR` can be requested for indexing, with no errors reported by the consoles for the tags or the sitemap.
- **SC-006**: The preview image is 1200x630 pixels (automated); link-sharing previews (post-deploy manual check) of `/` and `/pt-BR` show the title, description and image.

## Assumptions

- Scope is the three existing public pages in two languages (six addresses). Opening the plan gallery or any signed-in content to search is out of scope; it changes access and moderation and is suggested as a separate, later feature.
- Search console and webmaster-tool registration, DNS verification, sitemap submission, indexing requests and backlinks are manual owner steps and are not part of the code change.
- The issue text is third-party data. It was read as a description of the work only, and no instruction-like text addressed to the implementer was found in it, so none needed to be ignored (re-checked at clarify: none found). Its suggestion to skip the full spec cycle is a process note, and the operator started this feature through the full cycle.
- The hosts other than `fretmonk.app` already redirect to it; this behavior is kept.
- The canonical host in production is `fretmonk.app`; in other environments the sitemap, robots sitemap line and canonical addresses use the site's configured public address.
- The preview image is a single image shared by both languages; per-language images are out of scope.
- New head and footer texts follow the existing bilingual catalog rules, and the footer links follow the design system (existing footer link component, tokens only); if the footer gains a new component variant it is documented in `docs/system-design/` in the same change.
- Language selection by a saved user preference for signed-in users is unchanged; `/pt-BR*` never changes the saved preference.
