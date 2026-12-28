# Tasks: Plans found in search and shared with a preview

**Input**: Design documents from `specs/061-search-and-sharing/`

**Prerequisites**: plan.md, spec.md, research.md (R-01..R-12), data-model.md, contracts/ (`head-tags.md`,
`http-routes.md`, `ui-share.md`), quickstart.md

**Tests**: included. plan.md and research.md R-12 name the ExUnit and Playwright suites this feature
ships, and constitution VII requires automatable checks. Write each story's tests first and watch them fail.

**Organization**: grouped by user story. No migration, no new dependency, no Oban job.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an unfinished task)
- **[Story]**: US1..US5, as in spec.md
- Field constraints are cited as `data-model.md` + `Entity.field`, where the entities are the section
  names of data-model.md: `Findable plan`, `Page head`, `Short description`, `Facts line`,
  `Preferred address`, `Site map entry`, `Share payload`.

## Path Conventions

Phoenix monolith: `lib/fretmonk/` (contexts), `lib/fretmonk_web/` (router, LiveViews, components,
controllers), `test/`, `e2e/tests/`, `priv/gettext/`, `docs/system-design/`.

---

## Phase 1: Setup

**Purpose**: confirm the baseline the feature builds on.

- [X] T001 Run `mix test test/fretmonk_web/seo_head_test.exs test/fretmonk_web/plugs/public_plan_gate_test.exs test/fretmonk_web/live/gallery_visitor_live_test.exs` and `npm --prefix e2e run check:groups` on the untouched branch; note any pre-existing failure in the PR description, change no file.

---

## Phase 2: Foundational (blocking prerequisites)

**Purpose**: pieces every story reads: catalog texts, head renderer relaxations, the findable query, the
language-forcing route scope and the `PlanPages` skeleton.

**⚠️ CRITICAL**: no user story starts before this phase is complete.

- [X] T002 [P] Add the five catalog entries of contracts/head-tags.md § 4 (`meta.description.gallery`, `meta.description.plan_fallback`, `gallery.share.label`, `gallery.share.copied`, `gallery.share.failed`) to `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/pt_BR/LC_MESSAGES/default.po`, and add them to `priv/gettext/default.pot`; run `mix gettext.extract --merge` and confirm no other entry changes.
- [X] T003 [P] Extend `seo_head/1` in `lib/fretmonk_web/components/layouts.ex` (R-01): render no `hreflang` link when `alternates` is `[]`, no `og:locale`/`og:locale:alternate` when `locale` is `nil` (and no alternate when `locale_alternate` is `nil`), and feed `og:description`/`twitter:description` from `preview_description` defaulting to `description`; the six spec 055 pages must keep a byte-identical head.
- [X] T004 [P] Add `Fretmonk.Gallery.findable_plans/0` in `lib/fretmonk/gallery.ex` (R-08) returning `%{team: [%{key: key, languages: ["pt"] | ["en", "pt"]}], community: [id]}`: team plans with `listed = true` ordered by `team_key` with their text languages (`array_agg` over `gallery_plan_texts`), publications with `status = :published` and `reach = :public` ordered by `id`; the predicate is the one in data-model.md `Findable plan` (same as `Gallery.access(nil, target) == :readable`).
- [X] T005 Add `languages` (sorted content languages with a `gallery_plan_texts` row) to the plan map returned by `Gallery.get_plan/3` in `lib/fretmonk/gallery.ex`, per data-model.md `Findable plan.languages` (invariant: a listed team plan always has Portuguese text, so never English-only); `get_plan/2` callers keep working (depends on T004: same file).
- [X] T006 [P] Add the `on_mount` clause `{:page_language, code}` to `lib/fretmonk_web/user_auth.ex` (R-05): `Gettext.put_locale/2` to `pt_BR`, assign `locale: "pt-BR"` and `page_language: "pt-BR"`, never write the session or the account (same contract as `FretmonkWeb.Plugs.PageLanguage`).
- [X] T007 Add the `scope "/pt-BR"` with `live_session :gallery_plan_pt_br` and its two `GalleryPlanLive` routes (`:show`, `:exercise`) to `lib/fretmonk_web/router.ex` exactly as contracts/http-routes.md § 1 (pipes `[:browser, :pt_br_page, :public_plan]`, `visitor_session`); add no `/pt-BR/gallery/publications` route (FR-009) (depends on T006).
- [X] T008 Create `lib/fretmonk_web/plan_pages.ex` with the pure skeleton (R-03, R-06): `origin/0` from `FretmonkWeb.Endpoint.url()`, `paths/1` (`en_path`, `pt_path`, `pub_path` of data-model.md `Preferred address`), `short_description/2` (data-model.md `Short description`: whitespace collapsed, ≤ 160 graphemes, cut at a word, `…`, blank → fallback), `fallback/…` using `meta.description.plan_fallback`, `Level.label/1` and `GalleryComponents.load/2`, `facts_line/…` (data-model.md `Facts line`), `preferred_url/…`, `sitemap_urls/1`; no function touches the request host, query or fragment (FR-005) (depends on T005 for the `languages` shape).
- [X] T009 [P] Write `test/fretmonk_web/plan_pages_test.exs` (pure): description truncation (160+ characters, no space in the first 159, exactly 160, blank, line breaks, markup kept as text), fallback sentence in both languages, facts line, and every row of the preferred-address table in data-model.md `Preferred address` (cites `Preferred address` rows; a pseudo-locale counts as English); must pass against T008.
- [X] T010 [P] Write `test/fretmonk/gallery_findable_test.exs`: `findable_plans/0` over a seeded set (listed bilingual, listed pt-only, unlisted, public publication, signed-in-only publication, withdrawn by author, withdrawn by team, erased) asserting data-model.md `Findable plan` and that the set equals the targets with `Gallery.access(nil, target) == :readable`.

**Checkpoint**: foundation ready; stories can start.

---

## Phase 3: User Story 1 - A public plan is found in a search engine, in the right language (Priority: P1) 🎯 MVP

**Goal**: every readable plan page carries a title, a short description and one preferred address (with
language versions for bilingual team plans), has a Portuguese-prefix twin, and is in the site map.

**Independent Test**: seed a bilingual team plan, a Portuguese-only one and a public publication;
`GET /sitemap.xml` lists the five plan addresses; each plan address has the title, description, canonical
and alternates of contracts/head-tags.md § 1 and the `/pt-BR` twin shows Portuguese for a signed-in English account.

### Tests for User Story 1 ⚠️ (write first, see them fail)

- [X] T011 [P] [US1] Write `test/fretmonk_web/live/gallery_plan_seo_test.exs` (part 1): every row of the "Expected values" table in contracts/head-tags.md § 1 (`<html lang>`, canonical/`og:url`, 0 or 3 `hreflang` links, `og:locale`), exactly one `<title>`/canonical, no URL with a query, fragment or foreign host, blank title → `Fretmonk` alone, description fallback when the plan has none and when the English description is blank (language not mixed); account locale unchanged after `GET /pt-BR/...` for a signed-in `en-US` user, no redirect.
- [X] T012 [P] [US1] Extend `test/fretmonk_web/controllers/crawler_controller_test.exs`: seven fixed entries on an empty gallery (valid XML), bilingual team plan adds `/gallery/plans/k` then `/pt-BR/gallery/plans/k`, pt-only adds only the `/pt-BR` entry, public publication adds its address, order (six, gallery list, team by key, community by id), no repeats, no `lastmod`/`changefreq`/`priority`/`xhtml:link`, no exercise or filtered address; load/update/make-public show on the next request.
- [X] T013 [P] [US1] Write `e2e/tests/gallery-seo.spec.ts` (project `gallery-write`, matches `gallerySpecs`): `/pt-BR/gallery/plans/:key` shows Portuguese for a signed-in English account and for a visitor without changing the account language; exercise and sign-in-return links on the prefixed page stay under `/pt-BR`; `/pt-BR/gallery/publications/:id` is 404; the existing address of a pre-feature link still opens as before.

### Implementation for User Story 1

- [X] T014 [US1] Teach `lib/fretmonk_web/live/gallery_plan_live.ex` the prefix (R-05): `path_prefix` assign (`""` or `"/pt-BR"`) threaded into `open_href/2`, `exercise_back/2` and the exercise links; when `page_language` is set, fetch through `Gallery.get_plan/3` and `Gallery.get_plan_exercise/4` with `Languages.content("pt-BR")` for visitor and signed-in reader alike; "back to the gallery" stays `/gallery`; confirm `FretmonkWeb.ReturnTo.sanitize/1` in `lib/fretmonk_web/return_to.ex` accepts the `/pt-BR` plan paths (fix it and add a test line to T011 if not).
- [X] T015 [US1] Build the head for a readable plan in `PlanPages` (`lib/fretmonk_web/plan_pages.ex`) and wire it: `head/…` returning the `@seo` map of data-model.md `Page head` (`title`, `description`, `canonical`, `alternates`, `locale`, `locale_alternate`, spec 055 image keys; community pages: no alternates, no locale per FR-009; pt-only team plan: head in Portuguese whatever the chrome language, per plan.md assumption 1); in `GalleryPlanLive.read/3` assign `seo` and `page_title` (plan title as written, `bare_title: true` when blank, R-02) only for `{:plan, plan}`.
- [X] T016 [US1] Append the plan addresses to the site map in `lib/fretmonk_web/controllers/crawler_controller.ex` (R-08): after `PublicPages.sitemap_urls/0` add `Endpoint.url() <> "/gallery"`, then `PlanPages.sitemap_urls/1` per team plan from `Gallery.findable_plans/0`, then each publication address, every `<loc>` through the existing `xml_escape/1`; no cache (data-model.md `Site map entry`).
- [X] T017 [US1] Run `mix test test/fretmonk_web/plan_pages_test.exs test/fretmonk/gallery_findable_test.exs test/fretmonk_web/live/gallery_plan_seo_test.exs test/fretmonk_web/controllers/crawler_controller_test.exs` and `npm --prefix e2e run test:only -- gallery-seo`; fix until green.

**Checkpoint**: US1 works alone: plans are described, addressed in two languages and in the site map.

---

## Phase 4: User Story 2 - A plan that is withdrawn or not public leaves search (Priority: P1)

**Goal**: a plan nobody may read is never in the site map, and its page carries nothing of the plan.

**Independent Test**: publish a public plan (listed in the site map), withdraw it, and see it leave the map
and answer 404 with `x-robots-tag: noindex` and no plan data; a signed-in-only publication is never listed.

### Tests for User Story 2 ⚠️

- [X] T018 [P] [US2] Extend `test/fretmonk_web/controllers/crawler_controller_test.exs` with the leaving cases: withdraw by author and by team removes the entry on the next request, a `:signed_in` publication is never listed and is listed after its author makes it public, unlist removes both team addresses and restore adds them back, the plan-URL set equals the `Gallery.access(nil, target) == :readable` set over one seeded plan of each state (separate `describe`, same file as T012: write after T012).
- [X] T019 [P] [US2] Extend `test/fretmonk_web/live/gallery_plan_seo_test.exs` (part 2, after T011) with contracts/head-tags.md § 2: unknown/malformed key or id, unlisted plan, withdrawn and erased publication, signed-in-only publication without a session, the 429 answer, any exercise address and `/pt-BR/gallery/publications/:id` carry no `description`, canonical, `hreflang`, `og:*` or `twitter:*` tag, a generic `<title>`, none of the plan's title, description, level, days, minutes or author name in the body, and `x-robots-tag: noindex` on 404, sign-in-required and 429.

### Implementation for User Story 2

- [X] T020 [US2] In `lib/fretmonk_web/live/gallery_plan_live.ex` make every branch other than `{:plan, plan}` (exercise, not found, sign-in required, rate limited) assign `seo: nil`, `bare_title: false` and today's generic `page_title`, so the head carries no plan data and no `og:*` tags (R-11, plan.md assumption 2); leave `FretmonkWeb.PublicPlanGate` and `PublicPlanHTML.reject_rate_limited/2` untouched.
- [X] T021 [US2] Run `mix test test/fretmonk_web/live/gallery_plan_seo_test.exs test/fretmonk_web/controllers/crawler_controller_test.exs test/fretmonk_web/plugs/public_plan_gate_test.exs`; fix until green.

**Checkpoint**: US1 and US2 work: only readable plans are found, and leaving is immediate.

---

## Phase 5: User Story 3 - A plan shared in a chat shows a preview (Priority: P1)

**Goal**: a readable plan's preview data is its title, level, study days, weekly minutes, preferred
address and the Fretmonk image, in the language shown, with nothing identifying anyone.

**Independent Test**: fetch the dead render of a public plan and read `og:*`/`twitter:*`: facts line in the
page's language, no author, topic or description text, identical across visitor, Free and Pro.

### Tests for User Story 3 ⚠️

- [X] T022 [P] [US3] Extend `test/fretmonk_web/live/gallery_plan_seo_test.exs` (part 3, after T019): `og:description`/`twitter:description` equal the facts line of data-model.md `Facts line` in English on the existing address with no `accept-language` and in Portuguese on `/pt-BR`; `og:image` is spec 055's with its alt; no author name, topic, description or exercise text in any preview tag; head byte-identical for a visitor, a Free user and a Pro user (excluding the `csrf-token` meta and the body); a title `<b>x</b> "q" & 'a' >` and description `<script>alert(1)</script>` appear only as escaped text (`LazyHTML` finds no `head b` and no extra `head script`, attribute values equal the raw strings); the sitemap entry for a plan whose key or id would need escaping stays valid XML.

### Implementation for User Story 3

- [X] T023 [US3] Make `PlanPages.head/…` (`lib/fretmonk_web/plan_pages.ex`) return `preview_description` = the facts line for plan pages (data-model.md `Page head.preview_description`), built from `Level.label/1` and `GalleryComponents.load/2` in the head language, and confirm no preview key reads author, topics, description or exercise text (FR-013).
- [X] T024 [US3] Run `mix test test/fretmonk_web/live/gallery_plan_seo_test.exs test/fretmonk_web/seo_head_test.exs test/fretmonk_web/public_pages_seo_test.exs`; the six spec 055 heads must stay unchanged.

**Checkpoint**: US1-US3 work: search and chat previews are complete.

---

## Phase 6: User Story 4 - "Share" on the plan page copies or opens the share menu (Priority: P2)

**Goal**: one secondary "Share" button on a readable plan page that opens the device's share menu or
copies the preferred address, entirely client-side.

**Independent Test**: press Share with and without a share menu and with clipboard permission denied;
see the menu data, the confirmation or the manual-copy field; the address has no query.

### Tests for User Story 4 ⚠️

- [X] T025 [P] [US4] Write `e2e/tests/gallery-share.spec.ts` (project `gallery-write`): clipboard path with permission granted (confirmation in `#plan-share-status`, clipboard holds the preferred address, replaced not stacked on a second press, cleared after 4 s), denied permission shows `#plan-share-fallback` with the focused and selected `#plan-share-url`, `navigator.share` stubbed through `page.addInitScript` (called with `{title, url}` and no `text`; resolve → no message; `AbortError` → no message and no copy; other error → copy; `canShare` false → copy), page opened from a filtered list yields an address with no query, visitor and signed-in alike, no button on "plan not available", keyboard operation with visible focus, target ≥ 44 points at 320 and 1440 wide with no horizontal overflow, no request to the server on press.
- [X] T026 [P] [US4] Add Share assertions to `test/fretmonk_web/live/gallery_plan_seo_test.exs` (part 4, after T022): `#plan-share` with `data-url` equal to the preferred URL and `data-title` the title as written appears for a readable plan for visitor and signed-in user, and is absent on unavailable, sign-in-required, rate-limited and exercise pages; `data-url` has no query, `return_to` or filter.

### Implementation for User Story 4

- [X] T027 [US4] Add `share_button/1` to `lib/fretmonk_web/components/gallery_components.ex` per contracts/ui-share.md § 1: `#plan-share` container (`phx-hook=".SharePlan"`, `phx-update="ignore"`, `data-url` = preferred URL from `PlanPages` per data-model.md `Share payload.url`, `data-title` = plan title as written per `Share payload.title`, `data-copied`), secondary button `#plan-share-button` with `hero-share` icon `aria-hidden`, `#plan-share-status` (`role="status"`, `aria-live="polite"`), hidden `#plan-share-fallback` with the label and read-only `#plan-share-url`; documented secondary button and text-field classes, `--fm-*` tokens only, ≥ 44-point target, text from the `gallery.share.*` catalog.
- [X] T028 [US4] Add the colocated hook `.SharePlan` (`<script :type={Phoenix.LiveView.ColocatedHook} name=".SharePlan">`) in `lib/fretmonk_web/components/gallery_components.ex` implementing the behavior table of contracts/ui-share.md § 2 (`navigator.share`/`canShare` with `{title, url}` only; `AbortError` silent; other error → copy; Async Clipboard; fallback block with focus and select; 4-second status timer reset on each press; listener in `mounted()`, timer cleared in `destroyed()`); no `pushEvent`, no storage write (FR-026).
- [X] T029 [US4] Render `<.share_button>` in the readable-plan branch only (`<.week>` path) of `lib/fretmonk_web/live/gallery_plan_live.ex`, passing the share URL computed by `PlanPages` (T015); nothing in the unavailable, sign-in-required, rate-limited or exercise branches.
- [X] T030 [US4] Run `mix test test/fretmonk_web/live/gallery_plan_seo_test.exs` and `npm --prefix e2e run test:only -- gallery-share`; fix until green.

**Checkpoint**: US4 works; Share adds nothing to any recorded data.

---

## Phase 7: User Story 5 - The gallery list is described, and variations do not compete (Priority: P2)

**Goal**: the gallery list has a fixed title, description and the unfiltered list as preferred address on
every variant, and is listed once in the site map.

**Independent Test**: open `/gallery` and `/gallery?level=…&q=…`: same title/description, canonical
`<origin>/gallery` in both, only the unfiltered address in the site map.

### Tests for User Story 5 ⚠️

- [X] T031 [P] [US5] Write `test/fretmonk_web/live/gallery_list_seo_test.exs`: head of contracts/head-tags.md § 3 on `/gallery` and on variants with `level`, `topic`, `source`, `q` and `limit`; canonical and `og:url` are `<origin>/gallery` in all; no `hreflang`, no `og:locale`, no `meta[name=robots]`; no plan title in any head tag; the list stays usable with filters.
- [X] T032 [P] [US5] Update `test/fretmonk_web/seo_head_test.exs`: replace spec 055's "no tags on `/gallery`" assertion for that one path with the head of contracts/head-tags.md § 3 (plan.md assumption 4); `/sign-in`, callback, `/offline`, 404 and `/plan` keep their "none" assertions.

### Implementation for User Story 5

- [X] T033 [US5] Add `PlanPages.list_head/0` to `lib/fretmonk_web/plan_pages.ex` (title `page_title.gallery` + " · Fretmonk", `description` and `preview_description` = `meta.description.gallery`, canonical `Endpoint.url() <> "/gallery"`, no alternates, no locale) and assign it once as `seo` in `GalleryLive.mount/3` in `lib/fretmonk_web/live/gallery_live.ex`, independent of params (R-09); add no `noindex` to variants.
- [X] T034 [US5] Run `mix test test/fretmonk_web/live/gallery_list_seo_test.exs test/fretmonk_web/seo_head_test.exs test/fretmonk_web/live/gallery_visitor_live_test.exs test/fretmonk_web/controllers/crawler_controller_test.exs`; fix until green.

**Checkpoint**: all five stories work independently.

---

## Phase 8: Polish & Cross-Cutting Concerns

**Purpose**: design-system conformance (constitution VIII), regression checks and the final gate.

- [X] T035 [P] Update `docs/system-design/06-screens.md`: add `/pt-BR/gallery/plans/:key` to the "Published plan" row and `/pt-BR/gallery/plans/:key/exercises/:template_key` to the "Gallery exercise" row, and record the Share deviation from `published-plan.png` (FR-030), keeping the registry's existing column shape.
- [X] T036 [P] Update `docs/system-design/03-domain-components.md` §21 (Published plan view) to name the Share action (secondary button, status line, manual-copy field) and its placement; cite `02-components.md` §1 Button, §3 Text field, §8 Notices.
- [X] T037 [P] Add the two `/pt-BR` plan routes to the route list of `e2e/tests/gallery-conformance-audit.spec.ts` (both themes, 1440 and 320 points) and make `test/fretmonk_web/screen_registry_test.exs` cover them; run both `mix test test/fretmonk_web/screen_registry_test.exs` and `npm --prefix e2e run test:only -- gallery-conformance-audit`.
- [X] T038 Regression targeted runs from quickstart.md: `npm --prefix e2e run test:only -- gallery-visitor-read` and `npm --prefix e2e run test:only -- landing-seo`; `npm --prefix e2e run check:groups` must show `gallery-share` and `gallery-seo` in the `gallery-write` project.
- [X] T039 Final gate: `mix precommit` then `scripts/check.sh fast`; fix every finding. Do **not** run the full browser suite (AGENTS.md).
- [X] T040 Walk quickstart.md "Manual walkthrough" steps 2-5 with `curl` against a dev server (sitemap entries, `/pt-BR` head, `accept-language` canonical, filtered list canonical) and record any mismatch as a fix, not a note.

---

## Dependencies & Execution Order

### Phase Dependencies

- Setup (Phase 1): none.
- Foundational (Phase 2): after Setup; blocks all stories. Internal order: T004 → T005 → T008 (same file / shape); T006 → T007; T002, T003, T006, T009, T010 are parallel once their subject exists (T009 needs T008, T010 needs T004).
- US1 (P1) → needs Phase 2. US2, US3, US5 need Phase 2 and US1's `GalleryPlanLive` head wiring (T015) for the plan-page tests; US5 touches only the list and can start right after Phase 2.
- US4 needs T015 (share URL) and T029 touches the same LiveView as T014/T015/T020.
- Polish: after the stories wanted.

### User Story Dependencies

- **US1**: after Foundational; no other story.
- **US2**: after US1 (reads the same pages; T020 edits the branches T015 wires).
- **US3**: after US1 (adds `preview_description` to the same head map).
- **US4**: after US1 (needs the readable-plan branch and the preferred URL).
- **US5**: after Foundational only (list page, own files).

### Same-file ordering (do not mark parallel)

- `lib/fretmonk_web/live/gallery_plan_live.ex`: T014 → T015 → T020 → T029.
- `lib/fretmonk_web/plan_pages.ex`: T008 → T015 → T023 → T033.
- `test/fretmonk_web/live/gallery_plan_seo_test.exs`: T011 → T019 → T022 → T026.
- `test/fretmonk_web/controllers/crawler_controller_test.exs`: T012 → T018.
- `lib/fretmonk/gallery.ex`: T004 → T005. `lib/fretmonk_web/components/gallery_components.ex`: T027 → T028.

### Parallel Opportunities

- Phase 2: T002, T003, T006 together; then T009, T010 together.
- US1 tests: T011, T012, T013 together (different files).
- After US1: US2/US3 test tasks and the whole of US5 (T031-T033) and US4's T025 in parallel by different people.
- Polish: T035, T036, T037 together.

### Parallel Example: User Story 1

```text
Task: "Write plan head tests in test/fretmonk_web/live/gallery_plan_seo_test.exs"        (T011)
Task: "Extend site map tests in test/fretmonk_web/controllers/crawler_controller_test.exs" (T012)
Task: "Write e2e/tests/gallery-seo.spec.ts"                                              (T013)
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Phase 1 and Phase 2.
2. Phase 3 (US1): plans described, in two languages, in the site map.
3. **Stop and validate**: T017, then quickstart steps 2-4.

Because the sitemap would then list plans, ship US2 (nothing unreadable leaves a trace) before enabling the
site map in production: US1 + US2 is the real deployable minimum, as constitution IV makes leaving as
important as being found. Add US3 (preview), then US4 and US5 independently.

### Incremental Delivery

1. Setup + Foundational → foundation.
2. US1 → US2 → US3 (all P1), each tested alone, then deployable together.
3. US4 (Share) and US5 (list head) in either order; neither breaks earlier stories.
4. Polish; final gate `scripts/check.sh fast`.

## Notes

- [P] = different files and no dependency on an unfinished task.
- Texts only from Gettext (PT and EN); tokens only in CSS; every URL from `Endpoint.url()` plus a path.
- Nothing about a reader, a share or a fetch is stored; no feature-use signal.
- Wave 010 launch gates (report response time, rights of commercially named team content) apply before
  deploy, not before build.

### Pre-merge manual verification

- Paste a production plan URL (bilingual team plan, Portuguese address, and a public community plan) into a
  chat app and a social network preview debugger; record title, facts line and image in `docs/operations/`
  with the wave 010 audit.
- Press "Share" on a phone with a native share menu (iOS Safari, Android Chrome); confirm the menu shows the
  plan title and preferred address, and that closing it shows nothing; record results in the PR description.
- Compare the Published plan screen with `published-plan.png` at 1440 points and check it at 320 points
  (constitution VIII); record results in the PR description.
