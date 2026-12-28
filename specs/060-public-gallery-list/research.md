# Research: Browse the gallery without an account (060)

Phase 0 of [plan.md](./plan.md). Every item resolves a technical choice the spec leaves to the plan.
Every open technical question is resolved below. Code references are to commit 1579fdf (spec 059 built).

## R-01 — Where `/gallery` lives: its own live session, not `:frame` and not `:gallery_plan`

- **Decision**: Move `live "/gallery", GalleryLive, :index` out of the `:frame` live session (which
  pipes `:require_authenticated` and mounts `{UserAuth, :require_authenticated}`) into a new scope
  `pipe_through [:browser, :gallery_list]` with `live_session :gallery_list, on_mount:
  [{UserAuth, :mount_current_scope}, FrameHooks], session: {UserAuth, :visitor_session, []}`. The
  address, the parameters (`q`, `level`, `topic`, `source`) and the module stay the same.
- **Rationale**: `:mount_current_scope` and `visitor_session/1` already exist (spec 059, R-09): a
  valid token gives the same `%Scope{}` and frame as today; no token gives `current_scope: nil` and
  the request's language. A separate session makes every entry to `/gallery` from another live
  session a full HTTP load, which is exactly what the abuse limit counts as an "opening" (R-04), while
  `push_patch` filter changes stay in-socket and are never counted. Spec clarification "in place or
  full page load is not visible behavior and is decided in the plan" allows the full load from
  `/practice`, `/plans` etc. into the gallery.
- **Alternatives considered**: (a) keep `/gallery` in `:frame` and relax its guard — rejected: the
  whole `:frame` session would have to accept `nil` scopes, touching seven signed-in screens. (b) put
  `/gallery` into `:gallery_plan` — rejected: list → plan would become a live navigation that skips
  `PublicPlanGate` (status 404 / noindex / limiter of spec 059), breaking spec 059's contracts.

## R-02 — Reader-aware gallery queries (`nil` = visitor)

- **Decision**: `Gallery.list_plans/4`, `count_plans/3`, `any_plans?/1` accept `reader :: Scope.t() | nil`
  plus an explicit content `language` for the `nil` case (the existing `/3` and `/2` arities stay for
  `%Scope{}` callers and delegate). `community_cards(nil, filters)` adds `where: p.reach == :public`
  and selects `own?: false`; `community_cards(%Scope{}, …)` is unchanged (both reaches). `any_plans?(nil)`
  is "a listed team plan exists, or a `:published` + `:public` publication exists".
- **Rationale**: one query builder means the cards, the count, the search and the empty-state
  decision share the same `WHERE` clause, so a `signed_in` publication can never appear in one and
  leak through another (FR-002, FR-007, FR-009, spec clarification "When is the gallery empty"). The
  same pattern (`reader` is `nil | %Scope{}`) is used by `Gallery.access/2` and the getters of spec 059.
- **Alternatives considered**: a database view of public publications — rejected: second definition
  of "readable" to keep in sync; filtering in Elixir after the query — rejected: breaks count and
  pagination and loads unreadable rows into memory.

## R-03 — Content language for a visitor

- **Decision**: `GalleryLive` derives the content language as `GalleryPlanLive.content_language/1` does
  (`socket.assigns.locale` set by `mount_visitor` from `"visitor_locale"`, else `Languages.default()`),
  and passes it to the `nil`-reader functions. Team search uses `filtered(filters, language)`, which
  already searches the text in that language (spec 011 R-09); `localize/2` keeps the all-or-nothing
  Portuguese fallback (FR-017).
- **Rationale**: the visitor's language is already resolved by `Plugs.Locale` from `accept-language`
  and carried to the socket (spec 059 R-09). No switch, no address (FR-016).
- **Alternatives considered**: a `?lang=` parameter — rejected: language addresses are feature 003's.

## R-04 — Abuse limit: one limiter, two buckets

- **Decision**: generalize `FretmonkWeb.PublicPlanLimiter.hit/1` to `hit(bucket, address)` with
  buckets `:plan_page` and `:gallery_list`; the ETS key becomes `{{bucket, address}, monotonic_us,
  unique}`; `hit/1` stays as `hit(:plan_page, address)` for the existing gate. The limit and window
  stay the single config row `config :fretmonk, FretmonkWeb.PublicPlanLimiter, limit: 60, window_s: 60`,
  applied to each bucket separately. A new plug `FretmonkWeb.Plugs.GalleryListGate` (in the
  `:gallery_list` pipeline) calls `hit(:gallery_list, ClientAddress.from_conn(conn))` and on
  `{:limited, s}` halts with the same 429 page as `PublicPlanGate` (`PublicPlanHTML :rate_limited`,
  `retry-after`, `cache-control: no-store, private`, `x-robots-tag: noindex`). The rate-limited
  rendering is extracted to one shared function so both gates answer identically.
- **Rationale**: FR-021 "counted apart from the plan pages", "60 of each kind", "in one place". Plugs
  run only on HTTP requests; `push_patch`, "show more" and history back/forward between patched states
  never pass through the router pipeline, so they are not counted (FR-021). Only addresses and
  timestamps are kept, in memory, swept after 60 s (FR-022).
- **Alternatives considered**: a second GenServer + table — rejected: duplicated code for one key
  prefix; counting in `mount/3` — rejected: `mount` runs twice (HTTP + socket) and on reconnects.

## R-05 — Freshness and caching

- **Decision**: the `:gallery_list` pipeline adds the existing `put_no_store` plug (as `:public_plan`
  does); queries run on every `handle_params` / `show_more` (already so). "Show more" re-runs the
  reader-aware query with the current offset, so a plan that became unreadable is never appended
  (FR-008). The landing page selection is queried per request with no cache (FR-020's "within one
  minute" is met with zero delay). The service worker caches only the offline notice (unchanged).
- **Rationale**: FR-013 "no stale copy kept on the device"; no cache layer exists to invalidate.
- **Alternatives considered**: a 60 s ETS cache of the landing selection — rejected: complexity with no
  measured need; the query is a `LIMIT 3` over an indexed, tiny table.

## R-06 — Visitor header: "Start free" in `Layouts.visitor`

- **Decision**: `Layouts.visitor` gains `#visitor-start-free` next to the existing
  `#visitor-sign-in` (`outline-button`), both to the same `sign_in_href`; label from the existing
  catalog key `landing.start_free`. A new boolean attr `start_free_primary` (default `false`) picks
  its class: `primary-button` when `true`, `outline-button` otherwise. `GalleryLive` renders
  `Layouts.visitor` with `start_free_primary` when `current_scope` is `nil` and `Layouts.frame`
  otherwise (the same branch `GalleryPlanLive` uses). Plan pages of spec 059 gain the same button
  through the shared layout (FR-014) with the default, so it is an outline button there.
- **Rationale**: one visitor header (spec clarification); no new component variant. Principle VIII
  allows one accent fill per viewport: on the gallery list "Start free" is the page's primary action
  (the list has no other accent fill for a visitor), while the plan pages already have theirs
  (`#visitor-copy`, or `#plan-sign-in-required-action` on the signed-in-only page; `06-screens.md`
  Published plan row). Keeping "Start free" outline there means no second accent fill, no deviation
  to record and no change to `ACCENT_EXCEPTIONS` in `e2e/support/conformance.ts`.
- **Alternatives considered (accent)**: "Start free" accent-filled on every visitor page plus an
  `ACCENT_EXCEPTIONS` entry for the plan routes — rejected: two primary actions on the plan page
  compete with "Copy to my account", which the registry records as the page's one accent fill.
- **Alternatives considered**: a separate gallery-only header — rejected: two visitor headers.

## R-07 — Sign-in return with filters

- **Decision**: `GalleryLive.handle_params/3` computes `sign_in_href = ~p"/sign-in?#{[return_to: path_with_query]}"`
  from the patched URI each time, where the return path is `/gallery` plus `Gallery.filters_to_params/1`
  (normalized filters, not the raw query). `ReturnTo.sanitize/1` already restricts the return to an
  internal path (FR-015); `/gallery` is not in its exclusion list.
- **Rationale**: rebuilt from normalized filters, never from raw input, so nothing foreign is echoed.

## R-08 — History entries for filter changes (US1 scenario 8)

- **Decision**: `handle_event("filter", …)` patches with `replace: true` only when the change is in the
  search text alone (typing, debounced 300 ms); a change of level, topic or source patches with
  `replace: false`, so the browser's back button returns to the previous filters. "Clear filters"
  already pushes an entry.
- **Rationale**: spec US1 scenario 8 asks back to return to the previous filters; a history entry per
  keystroke would make back unusable. The change applies to signed-in users too; it is the same screen
  and recorded as a deliberate, minimal deviation from "exactly as before" (Complexity Tracking).
- **Alternatives considered**: always replace (today) — rejected: fails US1-8; never replace — rejected:
  one entry per debounced keystroke.

## R-09 — Landing page selection

- **Decision**: new `Gallery.landing_plans(language, limit \\ 3)`: listed team plans ordered like the
  list (`published_at DESC, title_key, id`), `limit 3`, localized with `localize/2`, returned as cards
  (same shape as `list_plans`, `kind: :team`, `own?: false`). `PageController.landing/2` assigns them;
  the language is the rendered page's (`Gettext.get_locale` → `Languages.content`), so `/pt-BR`
  shows Portuguese and `/` shows the visitor's language. The section renders
  `GalleryComponents.plan_card/1` for each (href `/gallery/plans/:key`, no filters) inside a list,
  and `#landing-plans-cta` changes its `href` to `/gallery` and its label key to
  `landing.plans.cta` with new text "Browse the gallery" / "Ver a galeria". With no plans the list is
  not rendered.
- **Rationale**: FR-018–FR-020; reuse the card (constitution VIII). A DB error on landing must not
  break the landing: the call is wrapped, an error yields `[]` and is logged (landing stays readable).

## R-10 — No tracking, no SEO additions

- **Decision**: no `Metrics`/feature-use call is added; `recordFeatureUse` in the client already does
  nothing without `currentOwnerId()` (signed-in owner), and no gallery feature is a named feature.
  The list gets no `seo` assign, no `x-robots-tag`, no sitemap or `robots.txt` change (FR-023). Logs:
  the existing `Logger.error` on load failure logs only the exception module, never the filters.
- **Rationale**: FR-022, FR-023, constitution IV.

## R-11 — Tests and suites

- **Decision**: ExUnit: extend `test/fretmonk/gallery_test.exs` (nil reader: reach filter in list,
  count, search, `any_plans?`, `landing_plans`), `test/fretmonk_web/live/gallery_live_test.exs`
  (signed-in unchanged incl. "Yours"), new `test/fretmonk_web/live/gallery_visitor_live_test.exs`
  (visitor list, header, sign-in href, empty and no-results), `test/fretmonk_web/public_plan_limiter_test.exs`
  (buckets independent), new `test/fretmonk_web/plugs/gallery_list_gate_test.exs` (61st opening → 429;
  patch not counted), `test/fretmonk_web/controllers/page_controller_test.exs` (landing cards and CTA).
  Playwright: new `e2e/tests/gallery-visitor-list.spec.ts` (gallery group), update
  `gallery-entry.spec.ts` if it asserts the visitor redirect, update `landing*.spec.ts` that assert the
  CTA href (account group); a11y/layout specs for the visitor list at 320/1440 in both themes; the
  runtime conformance audit visits `/gallery` as a visitor.
- **Rationale**: Workflow gates — targeted `test:only` runs, never the full suite in session.
