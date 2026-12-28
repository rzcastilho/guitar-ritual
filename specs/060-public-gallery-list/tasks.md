---

description: "Task list for 060 Browse the gallery without an account"
---

# Tasks: Browse the gallery without an account

**Input**: Design documents from `/specs/060-public-gallery-list/`

**Prerequisites**: plan.md, spec.md, research.md (R-01..R-11), data-model.md, contracts/ (http-routes, contexts, ui), quickstart.md

**Tests**: Included. The plan (Technical Context, R-11) and the quickstart name the ExUnit and Playwright files this feature adds or changes, and the constitution's workflow gates require them. Test tasks come before the implementation they cover in each story.

**Organization**: Tasks are grouped by user story (US1..US6) so each story can be built and checked on its own.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1..US6, from spec.md
- Paths are relative to the repository root

## Notes that apply to every task

- No migration, no new table, no new column, no new dependency (data-model.md, plan.md). `data-model.md` defines no new constrained field; the existing fields it lists are read as they are. Where a task reads `Publication.reach`, `Publication.status` or `ReadyPlan.listed`, the rule is the one in data-model.md § 1 and the reader-visible set `R(reader)` of § 2.
- Browser specs: run only with `npm --prefix e2e run test:only -- <pattern>`. **Never** run the full suite or plain `npm --prefix e2e test` (AGENTS.md).
- Repository artifacts in en-US; Portuguese only in `priv/gettext` and the catalog JSON.

---

## Phase 1: Setup

**Purpose**: confirm the base before changing it.

- [X] T001 Confirm the baseline: run `mix test test/fretmonk/gallery_test.exs test/fretmonk_web/live/gallery_live_test.exs test/fretmonk_web/public_plan_limiter_test.exs test/fretmonk_web/plugs/public_plan_gate_test.exs test/fretmonk_web/landing_test.exs test/fretmonk_web/controllers/page_controller_test.exs` and note any pre-existing failure before editing; confirm `docker compose up --wait db` is running.
- [X] T002 [P] Find every browser spec and ExUnit test that asserts the old visitor redirect from `/gallery` to `/sign-in` or the landing CTA `href="/sign-in"` for `#landing-plans-cta` (`grep -rn "gallery" e2e/tests/gallery-entry.spec.ts e2e/tests/landing*.spec.ts test/fretmonk_web`); keep the hits as a working note (not committed) to drive T010, T017 and T022.

---

## Phase 2: Foundational (blocking prerequisites)

**Purpose**: the reader-aware context, the bucketed limiter and the shared 429 answer. Every story depends on them.

**⚠️ CRITICAL**: no user story work can start until this phase is complete.

### Tests first

- [X] T003 [P] Extend `test/fretmonk/gallery_test.exs` with `nil`-reader cases for `list_plans/4`, `count_plans/3`, `any_plans?/1`: a `:published` + `:signed_in` publication is absent from cards, count, and search (a word only in its description yields `[]` / `0`); a `:public` one is present; withdrawn is absent; `own?` is always `false`; `any_plans?(nil)` is `false` when the only publications are `:signed_in` and no team plan is listed; a `%Scope{}` reader still gets both reaches and `own?` marks (contracts/contexts.md, data-model.md § 2, FR-002, FR-007, FR-009).
- [X] T004 [P] Extend `test/fretmonk_web/public_plan_limiter_test.exs`: `hit(:gallery_list, addr)` and `hit(:plan_page, addr)` are independent buckets (exhausting one leaves the other `:ok`); `hit/1` equals `hit(:plan_page, addr)`; the 61st hit in the window returns `{:limited, s}` with `1 <= s <= 60`; a refused hit is not recorded; `exhaust/2` and `reset/0` and the sweep cover both buckets (contracts/contexts.md, data-model.md § 3, FR-021).

### Implementation

- [X] T005 Add reader-aware reads to `lib/fretmonk/gallery.ex`: `list_plans(reader, filters, offset, language)`, `count_plans(reader, filters, language)`, `any_plans?(reader)` with `reader :: Scope.t() | nil`; build the community side from one query builder so `nil` adds `where: p.reach == :public` (and `status == :published`) for cards, count, search and `any_plans?` alike; `own?: false` and `author_name: nil` rules per data-model.md § 2; for `%Scope{}` ignore the language argument and keep today's result; keep `list_plans/3` and `count_plans/2` as `%Scope{}`-only wrappers. Order, page size 20, 200-character search cut and tsquery sanitizing unchanged (R-02, R-03). Makes T003 pass.
- [X] T006 [P] Add `Gallery.landing_plans(language, limit \\ 3)` in `lib/fretmonk/gallery.ex`: listed team plans ordered `published_at DESC, title_key, id`, `limit`, localized with the existing all-or-nothing Portuguese fallback, returned as cards with `kind: :team`, `author_name: nil`, `own?: false` (R-09, FR-018, FR-019, FR-017). Same file as T005: do after T005.
- [X] T007 Generalize `lib/fretmonk_web/public_plan_limiter.ex` to `hit(bucket, address)` with buckets `:plan_page` and `:gallery_list`: ETS key `{{bucket, address}, monotonic_us, unique}`, `hit/1` kept as `hit(:plan_page, address)`, `exhaust/2` for tests, the single config row (`limit: 60, window_s: 60`) applied per bucket, `reset/0` and the 10 s sweep cover both buckets; no logging, no persistence (R-04, FR-021, FR-022). Makes T004 pass.
- [X] T008 Extract the 429 rendering (status 429, `retry-after`, `cache-control: no-store, private`, `x-robots-tag: noindex`, `PublicPlanHTML :rate_limited`, halt) into one shared function in `lib/fretmonk_web/controllers/public_plan_html.ex` (or a small helper module beside it) and make `lib/fretmonk_web/plugs/public_plan_gate.ex` call `hit(:plan_page, …)` and the shared function; behavior unchanged (contracts/contexts.md § GalleryListGate). Run `mix test test/fretmonk_web/plugs/public_plan_gate_test.exs` to prove no regression.

**Checkpoint**: context, limiter and shared 429 answer ready; story work can start.

---

## Phase 3: User Story 1 — A visitor browses and filters the public gallery (Priority: P1) 🎯 MVP

**Goal**: `/gallery` opens with no session, same address and filters, cards of R(nil), count, "show more", filtered addresses shareable, Back restores filters.

**Independent Test**: in a browser with no session open `/gallery`; list, count and filters appear; choose level "beginner" and topic "chords": every card matches, the count matches, the same address in another session shows the same; Back returns to the previous filters.

### Tests for US1

- [X] T009 [P] [US1] Create `test/fretmonk_web/live/gallery_visitor_live_test.exs`: a visitor (`build_conn()` with no session) gets `200` on `/gallery` with `#gallery-heading`, the filter form, `#gallery-count`, `#gallery_plans` cards; level+topic+source filters combine and reduce cards and count; unknown filter values are ignored; the card shows origin line (team label on team cards, display name on community cards), no `Yours` tag, no copy/activate/report control; `#gallery-show-more` adds the next 20 and disappears at the end; a card href carries the filters; a filter change patches the address (use `assert_patch`), level/topic/source change adds a history entry (`replace: false`) while a text-only change uses `replace: true` (R-08); `<script>`-looking title/author/search text is escaped as plain text (FR-025). Use `has_element?/2` with the ids of contracts/ui.md.
- [X] T010 [P] [US1] Replace the "redirects a signed-out visitor" test in `test/fretmonk_web/live/gallery_live_test.exs` with signed-in assertions that the list is unchanged (both reaches, `Yours` tag on own publication, frame navigation, no `#visitor-sign-in`, no `#visitor-start-free`) (FR-012). Do after T002 identifies the old test.
- [X] T011 [P] [US1] Create `e2e/tests/gallery-visitor-list.spec.ts` (name matches the `gallery` group prefix, project `gallery-read` in `e2e/groups.json`): with no session, open `/gallery`, assert no sign-in screen, list/count/filters visible; filter beginner+chords, assert cards and count; open the same URL in a second browser context and assert the same cards; Back restores previous filters; open a card and assert the plan page is readable with a way back to the same filtered list; 20-card page and "show more" using the existing seeding helpers (`/__test__/gallery/seed-many` in `test_support_controller.ex`).

### Implementation for US1

- [X] T012 [US1] Move `/gallery` out of the `:frame` live session in `lib/fretmonk_web/router.ex` (remove line `live "/gallery", GalleryLive, :index` at the `:frame` session): add `pipeline :gallery_list` (`plug :put_no_store`, `plug FretmonkWeb.Plugs.GalleryListGate`) and a scope `pipe_through [:browser, :gallery_list]` with `live_session :gallery_list, on_mount: [{FretmonkWeb.UserAuth, :mount_current_scope}, FretmonkWeb.FrameHooks], session: {FretmonkWeb.UserAuth, :visitor_session, []}` containing `live "/gallery", GalleryLive, :index`; update the comment near the `:gallery_plan` session about full-page loads (R-01, contracts/http-routes.md). Depends on T013 compiling (the plug must exist).
- [X] T013 [US1] Create `lib/fretmonk_web/plugs/gallery_list_gate.ex`: `call/2` runs `PublicPlanLimiter.hit(:gallery_list, ClientAddress.from_conn(conn))`; `:ok` returns the conn untouched (no `x-robots-tag`, no status change); `{:limited, s}` uses the shared function of T008 and halts. (The full 429 behavior is checked under US6; the plug is created here because the router needs it.) Depends on T007, T008.
- [X] T014 [US1] Make `lib/fretmonk_web/live/gallery_live.ex` work with `current_scope` `nil` or `%Scope{}`: derive the content language from `socket.assigns[:locale]` for visitors (as `GalleryPlanLive.content_language/1` does, R-03); call the reader-aware functions of T005 in `handle_params/3`, `show_more` and `any_plans?` with `current_scope`; remove any `current_scope.user` access that would crash for `nil` (own marks, account language); keep the load-error path (R-02, FR-001..FR-011). Depends on T005.
- [X] T015 [US1] In `lib/fretmonk_web/live/gallery_live.ex` change `handle_event("filter", …)`: `replace: true` only when level, topic and source are unchanged (search-text-only change); a level/topic/source change patches with `replace: false` so Back returns to the previous filters (R-08, US1-8). Same file as T014: do after T014.
- [X] T016 [US1] In `lib/fretmonk_web/live/gallery_live.ex` render `Layouts.visitor` (public chrome) when `current_scope` is `nil` and `Layouts.frame` otherwise, wrapping the same list body; keep every existing id (`#gallery-heading` single `h1`, `#gallery-count`, `#gallery_plans`, `#gallery-show-more`, filter form) (contracts/ui.md). The visitor header actions are completed under US4. Same file: after T015.
- [X] T017 [US1] Run `mix test test/fretmonk_web/live/gallery_visitor_live_test.exs test/fretmonk_web/live/gallery_live_test.exs test/fretmonk/gallery_test.exs` and `npm --prefix e2e run test:only -- gallery-visitor-list gallery-browse gallery-search gallery-entry`; fix failures, including any older spec that asserted the visitor redirect (found in T002) or `replace: true` history behavior.

**Checkpoint**: MVP. A visitor can browse and filter the gallery; signed-in behavior unchanged except history entries.

---

## Phase 4: User Story 2 — Non-public never shows; honest empty states (Priority: P1)

**Goal**: a `signed_in`-only or withdrawn publication is absent from cards, count, search and empty-state decision for visitors; no-results, empty and load-error states behave per spec.

**Independent Test**: public and "signed-in users only" publications with the same title: visitor list and count exclude the second, signed-in list includes both; a search with no match shows no-results + clear action; no public plan at all shows the empty state without clear action or count.

### Tests for US2

- [X] T018 [P] [US2] Extend `test/fretmonk_web/live/gallery_visitor_live_test.exs` (same file as T009: add after it): a `:signed_in` publication is absent for a visitor under no filter, each filter and a search matching its description, and present for a signed-in reader at the same address; withdrawn (author or team) absent for everyone; making it public then withdrawing shows then hides it on the next mount; `show_more` never appends a publication that became unreadable between loads (FR-008); a search matching nothing shows `#gallery-no-results` and `#gallery-clear-filters`, and clearing returns the unfiltered list; no team plan listed + only `:signed_in` publications shows `<.empty_state />` with no `#gallery-count` and no `#gallery-clear-filters` for the visitor and the list for a signed-in user; a forced query failure shows the load-error panel with the retry link to the same filtered address and no cards.
- [X] T019 [P] [US2] Add reach and freshness cases to `e2e/tests/gallery-visitor-list.spec.ts` (same file as T011: after it): author publishes `signed_in` with a unique word, visitor search finds nothing and the count excludes it, signed-in reader finds it; author makes it public via `/plan/:id`, visitor's next load lists it; withdraw, gone on the next load; no-results panel and clear action; empty state (SC-003, SC-004, SC-005).

### Implementation for US2

- [X] T020 [US2] In `lib/fretmonk_web/live/gallery_live.ex` make the page-state decision use only reader-aware calls: `any_plans?(reader)` first (empty state, no filters/count/clear), then `count == 0` (no-results with `#gallery-clear-filters`), else list; the load-error branch must not render any partial cards and its retry link is the current filtered address; the count text and `#gallery-count` come from `count_plans(reader, …)` only (data-model.md § 2 page states, FR-009, FR-010, FR-007). Verify the existing template ids; add `#gallery-no-results` / `#gallery-clear-filters` only if missing. Run T018 and T019 (`npm --prefix e2e run test:only -- gallery-visitor-list`).

**Checkpoint**: no leak path remains; empty states are honest.

---

## Phase 5: User Story 3 — The landing page leads into the gallery (Priority: P1)

**Goal**: `/` and `/pt-BR` show up to three newest team plan cards in the page's language, each leading to its plan page, and a CTA to `/gallery`.

**Independent Test**: signed out, open `/` and `/pt-BR`: three team cards in the page language, each opening `/gallery/plans/<key>` with no sign-in; `#landing-plans-cta` opens `/gallery`.

### Tests for US3

- [X] T021 [P] [US3] Update `test/fretmonk_web/controllers/page_controller_test.exs` and `test/fretmonk_web/landing_test.exs`: `#landing-plans-cta` has `href="/gallery"` with the new label; `#landing-plans-list` has three `#landing-plan-<key>` items for the three newest listed team plans, each `href="/gallery/plans/<key>"` with no filters; `/pt-BR` shows Portuguese team text and `/` shows the visitor's language with the all-or-nothing fallback; fewer than three shows those; none omits `#landing-plans-list` but keeps text and CTA; an unlisted plan is absent on the next request; a signed-in user is still redirected as today; a forced `landing_plans` failure still renders the landing (FR-018..FR-020).
- [X] T022 [P] [US3] Update `e2e/tests/landing.spec.ts` (account group) so `#landing-plans-cta` leads to `/gallery` with no sign-in, add checks that the cards open `/gallery/plans/<key>` readable with no sign-in in both `/` and `/pt-BR`; update `e2e/tests/landing-layout.spec.ts` and `e2e/tests/landing-a11y.spec.ts` only if they assert the old section structure (no overflow 320–1920, axe AA with cards) (SC-006).

### Implementation for US3

- [X] T023 [US3] In `lib/fretmonk_web/controllers/page_controller.ex` assign `:landing_plans` = `Gallery.landing_plans(language)` where `language` is the rendered page's content language (`Gettext.get_locale` → `Languages.content`), wrapped so any error yields `[]` and logs only the exception module (R-09, contracts/contexts.md § PageController). Depends on T006.
- [X] T024 [US3] In `lib/fretmonk_web/controllers/page_html/landing.html.heex` `#plans` section: render `#landing-plans-list` (`ul` of `li` containing `GalleryComponents.plan_card/1` with id `landing-plan-<key>`, `href` `/gallery/plans/<key>`, no filters, the `gallery-grid` layout inside `landing-container`) only when `@landing_plans != []`; change `#landing-plans-cta` to `href="/gallery"` keeping the outline button. Use only `--fm-*` tokens; no inline script (contracts/ui.md § Landing). Check `plan_card` in `lib/fretmonk_web/components/gallery_components.ex` renders for team cards with `own?: false`; change it only if the landing context needs it.
- [X] T025 [P] [US3] Change the text of catalog key `landing.plans.cta` in `priv/gettext/en/LC_MESSAGES/default.po` ("Browse the gallery"), `priv/gettext/pt_BR/LC_MESSAGES/default.po` ("Ver a galeria") and `priv/gettext/default.pot` if it carries text; update the mirror entries in `docs/system-design/strings.en-US.json` and `docs/system-design/strings.pt-BR.json` and the landing catalog use in `lib/fretmonk_web/landing_catalog.ex` if the key's text is held there (contracts/ui.md § Catalog).
- [X] T026 [US3] Run `mix test test/fretmonk_web/landing_test.exs test/fretmonk_web/controllers/page_controller_test.exs` and `npm --prefix e2e run test:only -- landing`; fix failures.

**Checkpoint**: landing invites into the gallery.

---

## Phase 6: User Story 4 — The gallery header fits who is reading (Priority: P2)

**Goal**: visitor header with "Sign in" and "Start free" returning to the same filtered list; signed-in header unchanged; plan pages of spec 059 show "Start free" too.

**Independent Test**: same address with and without a session: headers differ as specified; "Start free" from `/gallery?level=beginner` finishes sign-in back on that filtered list; `return_to` outside the product is ignored.

### Tests for US4

- [X] T027 [P] [US4] Extend `test/fretmonk_web/live/gallery_visitor_live_test.exs` (after T018): `#visitor-sign-in` and `#visitor-start-free` both have `href` `/sign-in?return_to=%2Fgallery%3Flevel%3Dbeginner` for `?level=beginner`; the href is rebuilt from normalized filters (an invalid value or junk param is not echoed) and updates after a patch; the lockup links to `/`; no frame navigation or account menu (R-07, FR-014).
- [X] T028 [P] [US4] Extend `test/fretmonk_web/live/gallery_plan_visitor_live_test.exs` so plan pages show `#visitor-start-free` with the same href as `#visitor-sign-in` (return to the plan page) and with the `outline-button` class, not `primary-button` (`#visitor-copy` stays the page's one accent fill, R-06).
- [X] T029 [P] [US4] Update `e2e/tests/gallery-visitor-return.spec.ts` (gallery group): from `/gallery?level=beginner` click `#visitor-start-free` and `#visitor-sign-in` (fake provider), finish sign-in, land on the filtered list with today's navigation; abandoning sign-in leaves `/gallery` readable; `/sign-in?return_to=https://example.com` never leaves the product (FR-015).

### Implementation for US4

- [X] T030 [US4] In `lib/fretmonk_web/components/layouts.ex` `visitor/1` add the boolean attr `start_free_primary` (default `false`) and `#visitor-start-free` (`primary-button` when `start_free_primary`, else `outline-button`; label `landing.start_free` via the existing catalog key) next to `#visitor-sign-in` (`outline-button`, `visitor.sign_in`), both `href={@sign_in_href}`; `GalleryLive` passes `start_free_primary` for a visitor, the spec 059 plan pages keep the default so they show no second accent fill and `ACCENT_EXCEPTIONS` in `e2e/support/conformance.ts` stays unchanged; 44-point targets and tab order lockup → Sign in → Start free (R-06, contracts/contexts.md, contracts/ui.md § Accessibility).
- [X] T031 [US4] In `lib/fretmonk_web/live/gallery_live.ex` assign `sign_in_href` (visitor only) in `handle_params/3` as `~p"/sign-in?#{[return_to: path]}"` where `path` is `/gallery` plus `Gallery.filters_to_params/1` of the normalized filters, and pass it, with `current_destination`, to `Layouts.visitor` (R-07, FR-014, FR-015). Same file as T014–T016: do after them. Run T027–T029 (`npm --prefix e2e run test:only -- gallery-visitor-return gallery-visitor-read`).

**Checkpoint**: header and hand-off complete.

---

## Phase 7: User Story 5 — The list reads in the visitor's language (Priority: P2)

**Goal**: interface and team text follow the browser language with all-or-nothing fallback; community text untouched; same address, same filters in either language.

**Independent Test**: open `/gallery` with `accept-language: pt-BR` and `en-US`: interface and team titles differ; community cards identical.

### Tests for US5

- [X] T032 [P] [US5] Extend `test/fretmonk_web/live/gallery_visitor_live_test.exs` (after T027): with `accept-language: pt-BR` the interface and team titles/descriptions are Portuguese; with `en-US` a team plan with English text shows it and one with none shows its Portuguese title and description together (never mixed); a community card is identical in both; a search text matches the text shown in that language; the same filtered address gives the same filters in both (FR-016, FR-017).
- [X] T033 [P] [US5] Add a language case to `e2e/tests/gallery-visitor-list.spec.ts` (after T019) using a Portuguese-preferring and an English-preferring browser context (`locale` option) (SC-007).

### Implementation for US5

- [X] T034 [US5] Verify in `lib/fretmonk_web/live/gallery_live.ex` and `lib/fretmonk/gallery.ex` that the visitor language (T014) reaches `localize/2`, the team search `filtered(filters, language)` and the interface locale on both the HTTP render and the connected socket (`visitor_session/1` sets the locale); fix any place that falls back to the default language (R-03). Run T032 and T033. No new string is added (contracts/ui.md § Catalog).

**Checkpoint**: bilingual behavior confirmed.

---

## Phase 8: User Story 6 — One abusive address is slowed (Priority: P3)

**Goal**: 60 openings per minute per address for the list, separate from plan pages, 429 with `retry-after`; patches and "show more" never counted.

**Independent Test**: 61 openings of `/gallery` from one address → the 61st is `429`; another address reads; plan pages from the same address still `200`; after the window it reads again.

### Tests for US6

- [X] T035 [P] [US6] Create `test/fretmonk_web/plugs/gallery_list_gate_test.exs`: 60 `GET /gallery` from one address are `200` with no `x-robots-tag`; the 61st is `429` with `retry-after` (1..60), `cache-control: no-store, private`, `x-robots-tag: noindex`, the `:rate_limited` body and no plan content; a second address (via the client-address rules of `ClientAddress`) is `200`; plan pages (`/gallery/plans/:key`) from the exhausted address are still `200` and exhausting `:plan_page` leaves `/gallery` readable; the gate counts signed-in requests by address too; `PublicPlanLimiter.reset/0` in `setup`; filter patches and `show_more` on a mounted `live/2` view do not call the gate (hit count unchanged) (FR-021, SC-008).
- [X] T036 [P] [US6] Add a limit case to `e2e/tests/gallery-visitor-list.spec.ts` (after T033): 100 filter changes inside one open list are never refused; a human flow (open, filter, show more, open plans) is never refused. Do not loop 61 full loads in browser if a request-context loop (`page.request`) does it in seconds; reset via the existing test-support limiter reset if present (check `test_support_controller.ex`).

### Implementation for US6

- [X] T037 [US6] Verify the wiring of T012/T013 end to end: `GalleryListGate` is the last plug before the LiveView in the `:gallery_list` pipeline, uses `ClientAddress.from_conn/1`, answers through the shared function of T008, and `config :fretmonk, FretmonkWeb.PublicPlanLimiter` (`config/config.exs`, and `config/test.exs` if overridden) remains the single place for limit and window. Run `mix test test/fretmonk_web/plugs/gallery_list_gate_test.exs test/fretmonk_web/public_plan_limiter_test.exs test/fretmonk_web/plugs/public_plan_gate_test.exs`.

**Checkpoint**: all six stories work.

---

## Phase 9: Polish & cross-cutting

**Purpose**: design records, accessibility and privacy checks, final gate.

- [X] T038 [P] Update `docs/system-design/06-screens.md` (Constitution VIII): Gallery row — visitor state (public chrome with "Sign in" + "Start free", no "Yours", no account actions; visitor empty / no-results / load-error / too-many-requests states) and its section 8 composition; Published plan and Gallery exercise rows — "Start free" in the visitor chrome as an outline button (the one accent fill stays "Copy to my account" / the sign-in-required "Sign in", no deviation); Landing deviations — remove "The three plan cards in 'Planos prontos'" from the "not built" list and record the CTA to `/gallery`. Then run `mix test test/fretmonk_web/screen_registry_test.exs`.
- [X] T039 [P] Add `/gallery` as a visitor to `e2e/tests/gallery-conformance-audit.spec.ts`, both themes, at 1440 and 320 points, and add the visitor list (with and without results) to the axe AA checks in `e2e/tests/gallery-a11y.spec.ts` (FR-024, SC-009). The existing visitor plan-page visits of the audit must still find at most one accent fill with "Start free" in the chrome (no `ACCENT_EXCEPTIONS` entry). Run `npm --prefix e2e run test:only -- gallery-conformance-audit gallery-a11y landing-a11y landing-layout`.
- [X] T040 [P] Privacy and SEO guard checks (FR-022, FR-023, SC-010): add assertions in `test/fretmonk_web/live/gallery_visitor_live_test.exs` that the visitor list sets no `seo` assigns/meta/canonical, `/sitemap.xml` and `/robots.txt` are unchanged (`test/fretmonk_web/controllers/crawler_controller_test.exs` still passes), no feature-use event or record is written for a visitor visit (row counts of the metrics/feature-use tables unchanged), and `test/fretmonk_web/gallery_logging_test.exs` still shows filters are never logged.
- [X] T041 Run the quickstart's targeted checks in order (the `mix test` list and the `test:only` list of `specs/060-public-gallery-list/quickstart.md`), then `npm --prefix e2e run check:groups`; fix anything red. Never run the full browser suite.
- [X] T042 Run `mix precommit` and fix every pending issue, then `scripts/check.sh fast` as the final gate.

---

## Dependencies & execution order

### Phase dependencies

- Setup (1) → Foundational (2) → stories → Polish (9).
- Foundational blocks all stories: T005–T008 first (T003/T004 before them).
- Stories after Foundational: US1 first (MVP). US2, US4, US5, US6 edit `gallery_live.ex` / the visitor LiveView test file that US1 creates, so they follow US1. US3 (landing) touches only the landing controller, template, catalog and its tests: it needs only Foundational (T006) and can run in parallel with US1.
- US6's plug (T013) is created inside US1 because the router needs it; US6 adds its tests and verification.

### Story completion order

```text
Foundational ─┬─ US1 (P1, MVP) ─┬─ US2 (P1)
              │                 ├─ US4 (P2)
              │                 ├─ US5 (P2)
              │                 └─ US6 (P3)
              └─ US3 (P1, independent of US1)
                                        └──────────── Polish
```

### Within a story

Tests first (write, see them fail), then context → plug/router → LiveView → template, then the story's run task.

### Same-file ordering (no [P] between these)

- `lib/fretmonk/gallery.ex`: T005 → T006
- `lib/fretmonk_web/live/gallery_live.ex`: T014 → T015 → T016 → T020 → T031 → T034
- `test/fretmonk_web/live/gallery_visitor_live_test.exs`: T009 → T018 → T027 → T032 → T040
- `e2e/tests/gallery-visitor-list.spec.ts`: T011 → T019 → T033 → T036

## Parallel examples

- Foundational tests: T003 ‖ T004; then T005/T007/T008 touch different files (T005 ‖ T007 ‖ T008), T006 after T005.
- US1 tests: T009 ‖ T010 ‖ T011.
- US3 can run beside US1: T021 ‖ T022 ‖ T025, then T023 → T024.
- US4 tests: T027 ‖ T028 ‖ T029.
- Polish: T038 ‖ T039 ‖ T040.

## Implementation strategy

1. **MVP = Phase 1 + 2 + US1** (T001–T017): visitors can open and filter the gallery. Because US2 closes the reach rule inside the same query builder (T005), the MVP already excludes `signed_in` publications; US2 adds the explicit tests and state handling. Do not ship US1 without T018/T020 passing, since the leak guard is a constitution IV matter.
2. Add US3 (landing), then US4 (header), US5, US6 in priority order; each ends with its own targeted run.
3. Finish with Polish: design records, audits, `mix precommit`, `scripts/check.sh fast`. The full browser suite is the merge gate on the pull request (`e2e` label), not run in session.
4. The two wave-010 launch conditions (report response time recorded; rights of team content checked) are operator gates in `docs/operations/go-live-runbook.md`, not tasks.

---

### Pre-merge manual verification

Operator steps, not tasks: they need a person judging the running app, so they gate merging the pull request and are deliberately not checkboxes (constitution, Development Workflow). Do not re-add them as tasks, do not record a "pending" result, and do not raise `## NEEDS HUMAN` for them.

- Compare the visitor Gallery (`/gallery`, signed out; with results, empty, no results, too many requests) with `docs/system-design/screens/gallery.png` at 1440 and check it at 320 (Principle VIII); record the result and the registry status in `docs/system-design/06-screens.md`.
- Compare the visitor Published plan and Gallery exercise pages (spec 059 routes, signed out) with the "Start free" action in their chrome against `docs/system-design/screens/published-plan.png` at 1440 and check them at 320; record the result in `docs/system-design/06-screens.md`.
- Compare the Landing page (`/`, `/pt-BR`) with its "Planos prontos" cards and the CTA to `/gallery` against `docs/system-design/screens/landing.png` at 1440 and check it at 320; record the result in `docs/system-design/06-screens.md`.
- Walk through the manual scenarios 1–7 of `specs/060-public-gallery-list/quickstart.md` against `mix phx.server` (visitor list, reach, empty, landing, header, language, limit); record the outcome and any deviation in the pull request description.
