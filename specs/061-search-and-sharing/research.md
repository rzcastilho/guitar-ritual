# Research: Plans found in search and shared with a preview

**Feature**: 061-search-and-sharing | **Date**: 2026-12-28 | **Spec**: [spec.md](./spec.md)

The Technical Context of `plan.md` had no `NEEDS CLARIFICATION` left after reading the code; each
item below records a decision the code forced or allowed, with the alternatives rejected. Code
references are to the state of `feature/061-search-and-sharing` at the start of this phase.

## R-01: Where the head tags of a plan page come from

**Decision**: Reuse the root layout's existing `<.seo_head :if={assigns[:seo]} seo={@seo} />`
(`lib/fretmonk_web/components/layouts/root.html.heex`). `GalleryPlanLive` assigns `seo` (a map) in
`read/3` when, and only when, a plan is readable (`{:plan, plan}`), and assigns `seo: nil` in every
other branch (exercise, not found, sign-in required, rate limited). A new module
`FretmonkWeb.PlanPages` builds the map, mirroring `FretmonkWeb.PublicPages.head/3`. `seo_head/1`
gains two optional behaviors: `alternates: []` renders no `hreflang` links and `locale: nil` renders
no `og:locale` / `og:locale:alternate`; a new key `preview_description` (defaults to `description`)
feeds `og:description` and `twitter:description`, so the six spec 055 pages keep byte-identical
heads.

**Rationale**: the root layout already receives the LiveView's assigns on the dead render (the
`noindex` assign of `GalleryPlanLive` and `page_title` prove it), and crawlers and chat services read
only the dead render. Plan pages are their own `live_session`, so the list → plan move is a full page
load and the head is always rebuilt. A patch from a plan to one of its exercises keeps the old head
in the live DOM; that is invisible to crawlers (they get the exercise address's dead render, which
has no `seo`), so no client-side head rewriting is added.

**Alternatives considered**: a second head component for plans (duplicates the tag set and lets the
two drift, against spec 055's one tag set); pushing head tags from the client (crawlers and chat
services do not run JavaScript).

## R-02: Title (`<title>`, `og:title`, `twitter:title`)

**Decision**: When a plan is readable, `page_title` becomes the plan's title as written (trimmed;
line breaks collapsed to one space). The root layout's `title_suffix/1` already appends
" · Fretmonk". When the trimmed title is blank, the LiveView assigns `bare_title: true` and the
product name alone (`live_title`'s `default`). `PlanPages.head/…` returns the same string for
`og:title`/`twitter:title`. Every other state keeps today's generic `page_title.gallery_plan`.

**Rationale**: FR-002 and the clarification "[title] · Fretmonk". HEEx attribute and text escaping
makes markup plain text (FR-006); no extra sanitizer.

**Alternatives considered**: keeping the generic page title and putting the plan title only in
`og:title` (FR-001 requires the same title in `<title>`).

## R-03: Short description (FR-003)

**Decision**: `PlanPages.short_description(text, fallback)`: collapse all whitespace runs (line
breaks included) to one space and trim; blank → the fallback sentence; ≤ 160 characters → as is;
longer → take the first 159 graphemes, cut back to the last space (if one exists after position
0), trim trailing punctuation-free whitespace and append "…" (U+2026), so the result is at most 160
graphemes. Fallback sentence: new catalog key `meta.description.plan_fallback`
("%{level} guitar practice plan: %{load}." / pt-BR equivalent), with `level` =
`Fretmonk.Gallery.Level.label/1` and `load` = `GalleryComponents.load/2` (the cards'
`gallery.card.load` text), both in the page's language.

The English page of a bilingual team plan whose English description is blank already receives
`description: ""` from `Gallery.localize/2` (`put_description/2`), so it falls back to the English
sentence, never to the Portuguese description (edge case "language is not mixed").

**Rationale**: one pure function, unit-testable with the spec's edge cases (160+ characters, no
space in the first 159, markup, blank, line breaks).

**Alternatives considered**: byte-based or word-count truncation (the spec counts characters);
stripping markup (the text is plain text by constitution IV; escaping is enough and preserves what
the author typed).

## R-04: Preview facts line (FR-013)

**Decision**: `og:description` and `twitter:description` = `Level.label(level) <> " · " <>
GalleryComponents.load(study_days, weekly_minutes)` in the page's language. `og:image`,
`og:image:alt`, `og:type`, `twitter:card` are spec 055's (`/images/og-image.png`, 1200×630,
`meta.preview_image.alt`). No author name, topics or description in any preview tag.

**Rationale**: the clarification fixes the format to the cards' existing text; no new number format
(constitution VIII rule 3: `Duration.format_total/1` stays the one formatter).

## R-05: Portuguese-prefix addresses of team plans (FR-007, FR-010)

**Decision**: Add to the router a scope `"/pt-BR"` piped through `[:browser, :pt_br_page,
:public_plan]` with a new `live_session :gallery_plan_pt_br` holding
`live "/gallery/plans/:key", GalleryPlanLive, :show` and
`live "/gallery/plans/:key/exercises/:template_key", GalleryPlanLive, :exercise`, with
`on_mount: [{FretmonkWeb.UserAuth, :mount_current_scope}, {FretmonkWeb.UserAuth, {:page_language,
"pt-BR"}}, FretmonkWeb.FrameHooks]` and the same `session: {FretmonkWeb.UserAuth, :visitor_session,
[]}`. The new `on_mount` clause sets `Gettext.put_locale/2` to `pt_BR`, assigns `locale: "pt-BR"`
and `page_language: "pt-BR"`, and never writes the session or the account (same contract as
`FretmonkWeb.Plugs.PageLanguage`, spec 055 R-01). Community publication routes get no prefixed twin,
so `/pt-BR/gallery/publications/:id` is a router 404 (FR-009).

`PublicPlanGate` needs no change: it reads `path_params`, which are the same under the prefix, and
counts the opening in the same per-client bucket (FR-010, FR-028).

`GalleryPlanLive.fetch/4` for a signed-in reader uses `Gallery.get_plan/2` (the account's language).
When `page_language` is set, both readers go through `Gallery.get_plan/3` and
`Gallery.get_plan_exercise/4` with `Languages.content("pt-BR")`; otherwise behavior is unchanged
(the pseudo-locale path of `put_socket_locale/3` is not touched).

A `path_prefix` assign (`""` or `"/pt-BR"`) is threaded into `open_href/2`, `exercise_back/2` and
`sign_in_href/1` (the latter already uses the request URI, so it keeps the prefix as is) so every
link to a plan or exercise stays under the prefix. The "back to the gallery" link stays `/gallery`
(the list has no language address, spec 060 and clarification).

**Rationale**: a distinct `live_session` keeps live navigation from crossing languages (a full page
load between the two addresses) and avoids a runtime branch on `uri` in every mount. It mirrors the
existing `/pt-BR` scopes of terms and privacy, which show Portuguese to signed-in users without
redirecting them.

**Alternatives considered**: a `?lang=pt-BR` query (rejected: query variants are exactly what the
canonical must collapse, FR-005); parsing the prefix in `handle_params` inside one live session
(works, but `live_session` boundaries are the router's tool for this and keep the locale fixed at
mount, before the first render).

## R-06: Preferred address and language alternates of a team plan (FR-008)

**Decision**: `Gallery.get_plan/3` adds `languages` to the plan map: the sorted list of content
languages that have a `gallery_plan_texts` row for the plan (`["en", "pt"]` or `["pt"]`), read in
the same query path as `localize/2`. `PlanPages`:

| Plan texts | Address opened | Language shown (content) | Canonical / `og:url` | `hreflang` alternates | `og:locale` |
|---|---|---|---|---|---|
| pt + en | `/gallery/plans/k`, page in English | en | `/gallery/plans/k` | en → `/gallery/plans/k`, pt-BR → `/pt-BR/gallery/plans/k`, x-default → `/gallery/plans/k` | `en_US`, alternate `pt_BR` |
| pt + en | `/gallery/plans/k`, page in Portuguese (browser or account prefers it) | pt | `/pt-BR/gallery/plans/k` | same three | `pt_BR`, alternate `en_US` |
| pt + en | `/pt-BR/gallery/plans/k` | pt | `/pt-BR/gallery/plans/k` | same three | `pt_BR`, alternate `en_US` |
| pt only | either address | pt | `/pt-BR/gallery/plans/k` | none | `pt_BR`, no alternate |

For a pt-only plan the head (title, description, facts line) is built in Portuguese whatever the
chrome language, so both addresses carry the same head as the canonical page; the visible page
keeps today's behavior (Portuguese plan text, chrome in the reader's language, FR-027).

Every address is `FretmonkWeb.Endpoint.url()` plus a path built from the key: never the request
host, query or fragment (FR-005), as `PublicPages.canonical_url/2` does.

**Rationale**: the clarifications fix each row; one table in `PlanPages` makes the canonical, the
alternates, the sitemap and the Share address come from the same function (`preferred_url/…`).

**Alternatives considered**: canonical always the English address (rejected by the clarification:
a Portuguese page must not be indexed under the English address).

## R-07: Community publication head (FR-009)

**Decision**: canonical and `og:url` = `Endpoint.url() <> "/gallery/publications/" <> id`; no
`hreflang`, no `og:locale`; title/description/facts in the page's language for the product words
(facts line, fallback sentence), the author's title and description as written. The document's
`lang` attribute stays as today.

## R-08: Site map content and freshness (FR-011, FR-012)

**Decision**: New context function `Fretmonk.Gallery.findable_plans/0` returning
`%{team: [%{key: key, languages: [..]}], community: [id]}`: one query for listed team plans with
their text languages (`array_agg` over `gallery_plan_texts`, ordered by `team_key`), one query for
publications `status == :published and reach == :public` ordered by `id`. `CrawlerController.sitemap/2`
appends, after `PublicPages.sitemap_urls/0`: `Endpoint.url() <> "/gallery"`, then per team plan
`PlanPages.sitemap_urls(plan)` (English then Portuguese for bilingual, Portuguese only for pt-only),
then each publication URL. Each `<loc>` goes through the existing `xml_escape/1` (keys match
`@key_format`, ids are UUIDs; escaping is still applied, FR-012). Nothing is cached: each request
queries the database, so a load, update, unlist, restore, made-public or withdrawal shows on the next
request. The `:crawler` pipeline has no rate limiter, so the sitemap is not subject to the per-address
plan limit (clarification).

**Rationale**: the target scale (≤ 1,000 users, constitution VI) keeps the sitemap far below 50,000
URLs and two indexed queries per request are trivial; a cache or an Oban job would add staleness the
spec forbids.

**Alternatives considered**: a sitemap index split by kind (not needed below 50,000 URLs); storing a
generated file (stale by construction); `lastmod` (excluded by the clarification).

## R-09: Gallery list head (FR-014, FR-018, FR-019)

**Decision**: `GalleryLive.mount/3` assigns `seo` from `PlanPages.list_head/0`: title
`page_title.gallery` + " · Fretmonk", description = new catalog key `meta.description.gallery`,
`preview_description` = the same, canonical/`og:url` = `Endpoint.url() <> "/gallery"` regardless of
params, no alternates, no `og:locale`. The `seo` assign is set once at mount and does not depend on
filters, search text or "show more", so every variant names the unfiltered list (SC-007). No
`noindex` is added to filtered variants (clarification: readable, not blocked).

## R-10: The "Share" action (FR-020–FR-026)

**Decision**: A function component `share_button/1` in `FretmonkWeb.GalleryComponents`, rendered by
the readable-plan branch only (`<.week>`), for visitors and signed-in users alike. It renders:

- a secondary button (`#plan-share`, 02-components button "secondary" variant, `hero-share` icon,
  label `gallery.share.label`), with `data-url` = the preferred URL from `PlanPages` and
  `data-title` = the plan title as written;
- a status region (`#plan-share-status`, `role="status"`, `aria-live="polite"`) and a hidden
  failure block (`#plan-share-fallback`) with the message `gallery.share.failed` and a read-only
  `<input>` holding the URL, labelled by the message;
- messages `gallery.share.copied` / `gallery.share.failed` as `data-*` attributes so the hook does
  not hard-code text (constitution V).

A colocated hook `.SharePlan` (`phx-hook`, the container carries `phx-update="ignore"` because the
hook owns the status DOM) does, on click:

1. `data = {title, url}`; if `navigator.share` and `navigator.canShare?.(data)` → `await
   navigator.share(data)`; on `AbortError` → stop silently (FR-022); on any other error → copy.
2. Copy: `navigator.clipboard.writeText(url)`; success → write `copied` into the status region,
   replacing the previous text, and clear it after 4 s (a timer reset on each press, so it never
   stacks); failure or no `navigator.clipboard` → show the fallback block, focus and select the
   input (FR-023).

No `pushEvent`: nothing reaches the server (FR-026), so nothing is recorded and no feature-use
signal is created. The preferred URL is computed on the server, so filters, `return_to` and anything
in the current address never reach it (FR-024).

**Rationale**: Web Share Level 2 `canShare` is the browser's own "can it share this data" answer
(clarification); the Async Clipboard API is the only non-deprecated copy path and is allowed in a
user gesture on secure origins and `localhost`.

**Alternatives considered**: `document.execCommand("copy")` fallback (deprecated; the manual-copy
block covers the refusal case); a LiveView flash for the confirmation (a server round trip that the
spec's "nothing recorded" makes pointless, and the flash would need an event); an external hook in
`assets/js/` (a colocated hook is the project's default for one-component scripts).

## R-11: Refused and unavailable answers carry nothing of the plan (FR-015–FR-017)

**Decision**: no change to `PublicPlanGate` or `PublicPlanHTML.reject_rate_limited/2` (already 429
+ `x-robots-tag: noindex`, rendered without the LiveView). In `GalleryPlanLive`, every branch other
than `{:plan, plan}` sets `seo: nil`, `bare_title: false` and the generic `page_title`, so the
head has no plan title/description/facts and no `og:*` tags at all (the generic preview of spec 055
is optional, FR-015 "MAY"; leaving it out is the stricter choice). Tests assert the absence on each
state.

## R-12: Tests

**Decision**:

- ExUnit: `test/fretmonk_web/plan_pages_test.exs` (pure functions: description truncation, fallback,
  facts line, URL table of R-06); `test/fretmonk/gallery_findable_test.exs` (or a describe block in
  the existing gallery test) for `findable_plans/0`; extend
  `test/fretmonk_web/controllers/crawler_controller_test.exs` (sitemap order, add/withdraw/unlist/
  restore/made-public, pt-only, signed-in-only never listed, markup-free XML, empty gallery);
  `test/fretmonk_web/live/gallery_plan_seo_test.exs` (`Phoenix.ConnTest` `get/2` on the dead render,
  `LazyHTML` on `head meta`/`link` for every row of R-06, community, exercises, the four refused
  states, identity independence: visitor vs. signed-in Free vs. Pro byte-identical head);
  `test/fretmonk_web/live/gallery_list_seo_test.exs` (canonical with and without filters);
  router/screen registry tests for the two new routes.
- Playwright: new `e2e/tests/gallery-share.spec.ts` (clipboard path with granted permission,
  denied-permission fallback, `navigator.share` stubbed via `page.addInitScript` for share success,
  `AbortError` silence and other-error copy fallback, filters stripped, visitor and signed-in, no
  button on unavailable, keyboard and 44-point target) and `e2e/tests/gallery-seo.spec.ts` (pt-BR
  prefix address in Portuguese for a signed-in English account without changing the account
  language; exercise links stay under the prefix). Both match `gallerySpecs`
  (`/gallery-.*\.spec\.ts/`) and land in the `gallery-write` project of the `gallery` group; neither
  is added to `GALLERY_READ_ONLY` because they seed data. `npm --prefix e2e run check:groups`
  confirms placement.
- Conformance audit: `e2e/tests/gallery-conformance-audit.spec.ts` keeps visiting the plan page;
  the new `/pt-BR/gallery/plans/:key` and its exercise route are added to its route list and to the
  registry row (constitution VIII rules 1–2).

## Code references behind the spec's clarifications

The spec states these clarifications as behavior; the code each one was derived from is:

- Public pages' head tags (title, description, preferred address, preview): `FretmonkWeb.PublicPages`.
- A team plan's text needs Portuguese, English optional: `Fretmonk.Gallery.PlanInput`.
- The cards' load text ("5 days · 2h 30 a week"): `GalleryComponents.load/2`, catalog key
  `gallery.card.load`; the plan facts line of FR-013 reuses it.
- Plan page access rules (unavailable, signed-in only, too many requests): `PublicPlanGate` and the router.
- The "Share" button's share icon: `hero-share` via `<.icon>`.
