---

description: "Task list for public plan pages for visitors"
---

# Tasks: Public plan pages for visitors

**Input**: Design documents from `/specs/059-public-plan-pages/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 … R-14), data-model.md, contracts/ (`http-routes.md`, `contexts.md`, `ui.md`), quickstart.md

**Tests**: Included. The plan (Technical Context → Testing, Project Structure) and quickstart require ExUnit/LiveViewTest and three new Playwright specs. Browser specs run only with `npm --prefix e2e run test:only -- <pattern>`; never the full suite (AGENTS.md).

**Organization**: Grouped by user story. US1–US4 are P1, US5–US6 are P2. Foundational covers what every story reads (reach columns, `access/2`, optional-scope live session, the gate plug).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: parallelizable (different files, no dependency on an incomplete task)
- **[Story]**: US1 to US6, from spec.md
- Constrained fields cite `data-model.md` and `Entity.field`; those definitions are canonical (not restated here).

## Path Conventions

Single Phoenix app: `lib/fretmonk/`, `lib/fretmonk_web/`, `priv/`, `test/`, `e2e/tests/`, `docs/` (see plan.md Project Structure). All new UI text goes to `priv/gettext/{en,pt_BR}/LC_MESSAGES/*.po` (PT + EN, constitution V); artifacts stay en-US.

---

## Phase 1: Setup

**Purpose**: confirm the environment; no new dependency (plan.md Technical Context).

- [X] T001 Verify the toolchain per `specs/059-public-plan-pages/quickstart.md` Prerequisites (`mise install`, `docker compose up --wait db`, `mix setup`, `npm --prefix e2e ci`) and that `mix test test/fretmonk/gallery_test.exs test/fretmonk/publications_test.exs` and `npm --prefix e2e run check:groups` start green before any change
- [X] T002 [P] Read `docs/system-design/06-screens.md` (§ 2 registry, § 8 compositions), `docs/system-design/screens/published-plan.png`, `docs/system-design/screens/plan.png` and sections 03 §21–22, §24, §28.7 / 04 notice region cited in plan.md "Screens touched", so later UI tasks follow the design system (constitution VIII)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: reach storage and transitions, the reader-or-nil access decision, the optional-scope live session, the status/header gate. Every story reads these.

**⚠️ CRITICAL**: no user story work can begin until this phase is complete.

- [X] T003 Generate the migration with `mix ecto.gen.migration add_reach_to_publications` in `priv/repo/migrations/` adding `Publication.reach` (default backfills existing rows to signed-in only) and `Publication.made_public_at` with the two check constraints, all per data-model.md § 1 (`publications_reach_valid`, `publications_reach_agreement_coherent`); run `mix ecto.migrate` and verify rollback
- [X] T004 Add `Publication.reach` and `Publication.made_public_at` to `lib/fretmonk/publications/publication.ex` per data-model.md § 1 (neither in any `cast` list), the matching `check_constraint/3` calls, and `make_public_changeset/2`; make `create_changeset/3`, `republish_changeset/3` and `update_changeset/2` set reach public per the data-model.md "Transitions of `reach`" table (`update_changeset/2` via `put_public/2`, only when the row was signed-in); confirm `team_withdraw_changeset/2`, `team_restore_changeset/1` and `withdraw_changeset/2` never touch reach (depends on T003)
- [X] T005 [P] Extend `test/fretmonk/publications_test.exs` and `test/fretmonk/moderation_test.exs`: new publish and republish are public with `Publication.made_public_at` set; update of a signed-in row makes it public in the same transaction and a failed update changes neither (FR-015a); update of a public row keeps its `Publication.made_public_at`; team withdraw and restore leave `Publication.reach` and `Publication.made_public_at` unchanged (FR-013, FR-020); a pre-migration row reads `:signed_in` with nil `Publication.made_public_at`; the DB constraint rejects incoherent pairs (depends on T004)
- [X] T006 Wire `publish/4` (insert and republish) and `update_publication/4` in `lib/fretmonk/publications.ex` to the T004 changesets inside the existing transactions, and add `:reach` (`:signed_in | :public | nil`) to `publish_state/2` per contracts/contexts.md (depends on T004)
- [X] T007 Implement `Fretmonk.Gallery.access/2` in `lib/fretmonk/gallery.ex` per data-model.md § 3 and contracts/contexts.md (`:readable | :sign_in_required | :unavailable`, one indexed lookup, malformed keys/ids → `:unavailable`), and make `get_plan/3`, `get_plan_exercise/4`, `get_publication/2` and `get_publication_exercise/3` accept a `nil` reader (`own?: false`, language passed in, `{:error, :sign_in_required}` exactly where `access/2` says so, `{:error, :not_found}` for every other cause); `list_plans/3`, `count_plans/2`, `fetch_for_copy/2`, `fetch_publication_for_copy/1` unchanged (depends on T004)
- [X] T008 [P] Extend `test/fretmonk/gallery_test.exs` for the `nil` reader: team plan listed/unlisted, public publication, signed-in-only publication (atom only, no data), withdrawn by author, withdrawn by team, erased author, unknown/malformed key and id, exercise not part of the plan; `access/2` and the four getters agree in every case; snapshot holds no email, user id, block note, tempo log or recording (FR-004) (depends on T007)
- [X] T009 Add `on_mount(:mount_current_scope, ...)` and `visitor_session/1` (first version: `"visitor_locale"`) to `lib/fretmonk_web/user_auth.ex` per contracts/contexts.md: valid token behaves like `:require_authenticated` but a revoked token assigns `nil` instead of redirecting; no token assigns `current_scope: nil`, sets the Gettext locale from `"visitor_locale"` via `Languages.gettext_locale/1` and attaches the `current_path` hook (R-09)
- [X] T010 [P] Make `lib/fretmonk_web/live/frame_hooks.ex` tolerate a `nil` scope: `theme:set`, `language:set`, `session_end_animation:set` and `welcome:seen` are ignored for `nil` (contracts/contexts.md `FretmonkWeb.UserAuth`); extend `test/fretmonk_web/live/user_auth_test.exs` for the nil, revoked-token and valid-token paths of T009
- [X] T011 Create `lib/fretmonk_web/plugs/public_plan_gate.ex` (first version, no limiter yet): resolve the target from the route params, call `Gallery.access/2` with the conn's scope or nil, set status 404 + `x-robots-tag: noindex` for `:unavailable`, `x-robots-tag: noindex` for `:sign_in_required`, nothing for `:readable` (contracts/http-routes.md "Responses", R-07); add `put_no_store` to the pipeline (depends on T007)
- [X] T012 In `lib/fretmonk_web/router.ex` add `pipeline :public_plan` (`put_no_store`, `PublicPlanGate`) and move the four routes (`/gallery/plans/:key`, `…/exercises/:template_key`, `/gallery/publications/:id`, `…/exercises/:ref`) out of `live_session :frame` into `live_session :gallery_plan` with `on_mount: [{FretmonkWeb.UserAuth, :mount_current_scope}, FretmonkWeb.FrameHooks]` and `session: {FretmonkWeb.UserAuth, :visitor_session, []}`, addresses and filter query unchanged (FR-001a, R-01); `/gallery` stays in `:frame` (depends on T009, T010, T011)
- [X] T013 Run `mix test test/fretmonk_web/live/gallery_plan_live_test.exs` and the existing `gallery-*` live tests; fix the live-navigation expectations that change because `/gallery` → plan now crosses live sessions (full page load; content and actions unchanged, FR-007) (depends on T012)

**Checkpoint**: signed-in behavior unchanged; a visitor request reaches `GalleryPlanLive` with `current_scope: nil` (rendering still to do in US1).

---

## Phase 3: User Story 1 - A visitor reads a shared plan without an account (Priority: P1) 🎯 MVP

**Goal**: with no session, a visitor reads an available team plan and a public community plan, and each exercise, with no sign-in, in the visitor's language.

**Independent Test**: no session → open a listed team plan and a public publication and every exercise: full content, no sign-in demanded, no email/note/tempo/recording/account id (spec US1).

### Tests for User Story 1

- [X] T014 [P] [US1] Create `test/fretmonk_web/live/gallery_plan_visitor_live_test.exs` (shared with US2, US4, US5, US6): visitor reads a team plan, its exercise, a public publication (author display name present) and its exercise; `#visitor-sign-in` present, no account menu; HTML has no email, user id, block note, tempo entry, recording, copy/report data; PT-preferring and EN-preferring visitors get matching interface text and a team plan's text from the visitor's language with whole-plan Portuguese fallback (FR-006); signed-in and visitor plan bodies (`#gallery-plan`) are identical (FR-007)
- [X] T015 [P] [US1] Add to the same file the no-records assertions (FR-024): a visitor request writes no `feature_use_events` row and no account row; and add a test in `assets/test/sw.test.ts` (run with `npm --prefix assets test`) that `assets/js/sw.ts` still caches only `/offline` and no plan address (R-04)
- [X] T016 [P] [US1] Create `e2e/tests/gallery-visitor-read.spec.ts` (group `gallery` by prefix): no-session read of a listed team plan, a public publication and an exercise, back link to the plan, no sign-in screen on the way, no horizontal overflow at 320 and 1440 (SC-001, SC-008)

### Implementation for User Story 1

- [X] T017 [US1] Add a visitor top bar to `lib/fretmonk_web/components/layouts.ex`: `Layouts.visitor` reusing `public_chrome` (brand lockup → `/`, language control) plus the outline `#visitor-sign-in` link to `/sign-in?return_to=<current path>`, `#top-bar` id; add the `noindex` assign → `<meta name="robots" content="noindex">` to the root layout as a second signal (R-07, R-08, contracts/ui.md)
- [X] T018 [US1] Add a `visitor?` attr to `week/1`, `exercise_view/1` and `unavailable/1` in `lib/fretmonk_web/components/gallery_components.ex`: when true render no "Yours" tag, copy dialog, activation question or report form (FR-005) and change nothing else in the body (R-08); signed-in output stays byte-identical
- [X] T019 [US1] Update `lib/fretmonk_web/live/gallery_plan_live.ex` for a `nil` scope: render inside `Layouts.visitor` when `@current_scope` is nil and `Layouts.frame` otherwise; call the four getters with the request language; never call `Reports.reported?/2` or any write function for `nil`; event clauses for copy/activate/report match only a `%Scope{}` (R-02); dead-render and connected-mount both use the nil path (depends on T017, T018)
- [X] T020 [US1] Add gettext strings (PT + EN) for visitor chrome and any new visible text in `priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po` (run `mix gettext.extract --merge`), and a `page_title.gallery_plan` generic title check

**Checkpoint**: US1 independently testable — `mix test test/fretmonk_web/live/gallery_plan_visitor_live_test.exs` and `npm --prefix e2e run test:only -- gallery-visitor-read`.

---

## Phase 4: User Story 2 - A visitor copies a plan by signing in and returning to it (Priority: P1)

**Goal**: "Copy to my account" for a visitor goes to sign-in and returns to the same plan page with the copy action available; nothing is copied automatically; the return never leaves the product.

**Independent Test**: visitor → `#visitor-copy` → simulated sign-in → same address with the copy button, nothing copied; finish the copy; try a foreign `return_to` (spec US2).

### Tests for User Story 2

- [X] T021 [P] [US2] Extend `test/fretmonk_web/live/gallery_plan_visitor_live_test.exs`: `#visitor-copy` href is `/sign-in?return_to=<sanitized plan or exercise path with filter query>`; no copy dialog, activation question or write event is accepted for `nil` (forged `copy` event does not write); same for exercise addresses
- [X] T022 [P] [US2] Extend the `FretmonkWeb.ReturnTo` tests (`test/fretmonk_web/return_to_test.exs`) and `test/fretmonk_web/controllers/auth_controller_test.exs`: internal plan paths survive `sanitize/1`; absolute, protocol-relative and external addresses are dropped to the default `/plan`; return works for an existing account and a new account (FR-010)
- [X] T023 [P] [US2] Create `e2e/tests/gallery-visitor-return.spec.ts` (group `gallery`): visitor copy → simulated Google sign-in → lands on the same plan with the copy action, nothing copied; finishing the copy puts the plan in the account; new-account return; abandoning sign-in leaves the plan readable (FR-011); `return_to=https://evil.example` ends at `/plan`

### Implementation for User Story 2

- [X] T024 [US2] Add a server-side builder in `lib/fretmonk_web/live/gallery_plan_live.ex` (or `lib/fretmonk_web/return_to.ex` if it fits there) producing the sign-in link `/sign-in?return_to=<path>` from the current route and filter query, always passed through `FretmonkWeb.ReturnTo.sanitize/1`; reuse it for `#visitor-sign-in` (T017) (depends on T019)
- [X] T025 [US2] Render `#visitor-copy` (outline link "Copy to my account", accent when it is the page's single primary action per contracts/ui.md) in `lib/fretmonk_web/components/gallery_components.ex` for `visitor?` true, using the T024 link; the signed-in copy button and dialog stay as they are (FR-008)
- [X] T026 [US2] If the T022 tests show `AuthController` or the sign-in LiveView drops `return_to` for the popup/new-account path, fix it in `lib/fretmonk_web/controllers/auth_controller.ex` (existing R-09 behavior must hold for both account kinds, without copying anything by itself)

**Checkpoint**: US1 + US2 work independently.

---

## Phase 5: User Story 3 - An author makes a plan public knowingly (Priority: P1)

**Goal**: publish, update and "Make public" show the "anyone on the internet" notice before confirming; older publications stay signed-in-only until the author acts; no way back except withdrawing.

**Independent Test**: notice on publish and update screens; older publication shows reach and "Make public"; confirming makes visitors able to read it; cancel changes nothing (spec US3).

### Tests for User Story 3

- [X] T027 [P] [US3] Extend `test/fretmonk/publications_test.exs`: `make_public/3` for owner (`:signed_in` → `:public`, `Publication.made_public_at` set), already public (`already_public?: true`, no write), other user's plan / no publication / withdrawn / team-withdrawn (`:not_found`), same `request_id` replays idempotently; `preview_update/3` returns `makes_public?` true only for signed-in rows; no function narrows reach (FR-014)
- [X] T028 [P] [US3] Extend `test/fretmonk/data_export_test.exs`: export has top-level `"publications"` with `id`, `title`, `status`, `reach`, `made_public_at`, `published_at` for the user's publications of any status, per data-model.md § 5 (FR-015b); and a privacy-page test in `test/fretmonk_web/controllers/page_controller_test.exs` for `#privacy-public-plans` in `/privacy` and `/pt-BR/privacy`
- [X] T029 [P] [US3] Extend `test/fretmonk_web/live/publish_plan_live_test.exs` and `test/fretmonk_web/live/plan_live_test.exs`: `#publish-public-notice` on `:new` and `:update` preview; `#publish-update-makes-public` only when updating a signed-in publication; `#publish-success-public` after publishing; `#publication-reach` text per reach; `#publication-make-public` only for own published signed-in publication, not for public/withdrawn/team-withdrawn; confirm region with `#publication-make-public-cancel` (no change) and `#publication-make-public-confirm` (widens)
- [X] T030 [P] [US3] Create `e2e/tests/publish-public-consent.spec.ts` (group `community` by prefix): notices on publish and update; older publication (reach set by SQL or fixture helper) → visitor sees sign-in required → author "Make public" → visitor reads; update of signed-in publication makes it public; no UI to narrow (SC-005, SC-006)

### Implementation for User Story 3

- [X] T031 [US3] Implement `Publications.make_public/3` in `lib/fretmonk/publications.ex` per contracts/contexts.md and data-model.md § 2: `Ledger.run/5` action `"make_publication_public"` with result `%{"publication_id" => id}`, a `replay/3` clause, owner lock on the `:published` row, `Publication.reach` → public with `Publication.made_public_at = Clock.utc_now()` via `make_public_changeset/2`; add `makes_public?` to `preview_update/3` (depends on T004, T006)
- [X] T032 [P] [US3] Add the public-notice regions to `lib/fretmonk_web/components/publish_components.ex` and wire them in `lib/fretmonk_web/live/publish_plan_live.ex` (`:new` and `:update`): `#publish-public-notice`, `#publish-update-makes-public` (update of a signed-in publication only), `#publish-success-public` (R-10, contracts/ui.md); PT + EN strings in the catalogs
- [X] T033 [P] [US3] Add the publication reach area to `lib/fretmonk_web/components/plan_components.ex` and `lib/fretmonk_web/live/plan_live.ex`: `#publication-reach`, `#publication-make-public`, confirmation region `#publication-make-public-confirmation` with cancel/confirm ids per contracts/ui.md, confirm calling `Publications.make_public/3` with a fresh `request_id`; use the existing "Withdraw from gallery" confirmation pattern; PT + EN strings (depends on T031)
- [X] T034 [P] [US3] Add the `"publications"` section to `lib/fretmonk/data_export.ex` per data-model.md § 5 (cite `Publication.reach` and `Publication.made_public_at`)
- [X] T035 [P] [US3] Add paragraph `#privacy-public-plans` to `lib/fretmonk_web/controllers/page_html/privacy.html.heex` and PT + EN strings (FR-025)

**Checkpoint**: US1–US3 independently testable.

---

## Phase 6: User Story 4 - A plan that is not public does not leak, and a withdrawn plan disappears at once (Priority: P1)

**Goal**: signed-in-only publications reveal nothing to a visitor and ask for sign-in; every non-readable address shows one "plan not available" page with 404; withdrawals show on the next request, everywhere.

**Independent Test**: visitor on a signed-in-only publication sees only the sign-in request (no title in HTML); withdraw as author and team → next request is "plan not available"; restore returns the earlier reach (spec US4).

### Tests for User Story 4

- [X] T036 [P] [US4] Extend `test/fretmonk_web/live/gallery_plan_visitor_live_test.exs` and add `test/fretmonk_web/plugs/public_plan_gate_test.exs`: signed-in-only publication → visitor gets 200 + `x-robots-tag: noindex` + `#plan-sign-in-required` and the raw response holds no title, description, author name, topics or level (FR-017); signed-in user sees the plan as today; every not-readable cause (author withdrawn, team withdrawn, unlisted team plan, erased account, unknown id, malformed id) is 404 + `no-store` + `x-robots-tag: noindex` + the same `#gallery-plan-unavailable`, identical for visitor and signed-in reader; readable pages carry no indexing header and `/sitemap.xml` lists no plan address (FR-023a); restore after team withdrawal keeps reach
- [X] T037 [P] [US4] Add live-navigation tests in the same file: after a withdrawal an open visitor view moving to an exercise (`handle_params`), or reloading, shows `#gallery-plan-unavailable`; a signed-in-only target reached by patch shows `#plan-sign-in-required` with no plan data in the diff
- [X] T038 [P] [US4] Add `e2e/tests/gallery-visitor-read.spec.ts` cases (same spec as T016): signed-in-only publication → sign-in required → sign in → plan; withdrawn plan → not available for visitor and signed-in user; copy kept on a device is not served (back navigation after withdrawal re-requests)

### Implementation for User Story 4

- [X] T039 [US4] Add `sign_in_required/1` to `lib/fretmonk_web/components/gallery_components.ex`: `#plan-sign-in-required` with the h1, one sentence and accent `#plan-sign-in-required-action` link built with the T024 sign-in-link builder; it receives no plan data (R-08, contracts/ui.md); PT + EN strings
- [X] T040 [US4] In `lib/fretmonk_web/live/gallery_plan_live.ex` render `sign_in_required/1` for `{:error, :sign_in_required}` and `unavailable/1` for `{:error, :not_found}` at mount and in every `handle_params` (re-read availability against the DB on every live navigation, R-04); page title stays the generic `page_title.gallery_plan` (depends on T039)
- [X] T041 [US4] Verify (and fix if needed) that `Moderation.apply_transition/4` (`:withdraw`, `:restore`) and the author withdraw path in `lib/fretmonk/moderation.ex` / `lib/fretmonk/publications.ex` never touch `Publication.reach` / `Publication.made_public_at`, and that withdrawal paths for team plans (unlisting) take effect on the next request without any cache

**Checkpoint**: US1–US4 deliver the safe-to-enable MVP set.

---

## Phase 7: User Story 5 - A visitor who wants to report a plan signs in first (Priority: P2)

**Goal**: "Report" on a community plan for a visitor goes to sign-in and returns to the same page where the existing report flow applies; team plans offer no report.

**Independent Test**: visitor → `#visitor-report` → sign in → same page → normal report flow (spec US5).

### Tests for User Story 5

- [X] T042 [P] [US5] Extend `test/fretmonk_web/live/gallery_plan_visitor_live_test.exs`: `#visitor-report` link (to `/sign-in?return_to=<sanitized path>`) only on community plans, none on team plans; forged `report` events from a visitor write nothing; extend `test/fretmonk_web/live/gallery_plan_live_test.exs` that the signed-in report flow (one per user per publication, reporter hidden from the author) is unchanged
- [X] T043 [P] [US5] Add the report return case to `e2e/tests/gallery-visitor-return.spec.ts`: visitor → report link → sign-in → same page → file the report → second attempt refused as today

### Implementation for User Story 5

- [X] T044 [US5] Render `#visitor-report` (text link "Report") for `visitor?` true on community plans only in `lib/fretmonk_web/components/gallery_components.ex`, using the T024 builder; no report form for `nil` (FR-009); PT + EN strings

**Checkpoint**: US5 independently testable.

---

## Phase 8: User Story 6 - One abusive address is slowed without affecting others (Priority: P2)

**Goal**: 60 openings per 60 s per client address; the 61st gets 429 with retry hint; other addresses unaffected; recovery within a minute; no visitor record beyond the window.

**Independent Test**: 61 requests from address A: 60 × 200 then 429; address B reads at the same time; A reads again after the window (spec US6).

### Tests for User Story 6

- [X] T045 [P] [US6] Create `test/fretmonk_web/public_plan_limiter_test.exs` (use `start_supervised!/1`, no `Process.sleep/1`; inject the clock or lower the window in test config): `hit/1` allows 60, refuses the 61st with `{:limited, retry_after_s}` (1..60), other addresses unaffected, window slides and recovers, sweep deletes entries older than the window, nothing else is stored, store layout per data-model.md § 4
- [X] T046 [P] [US6] Create `test/fretmonk_web/client_address_test.exs`: default is `conn.remote_ip`; with `CLIENT_IP_HEADER` configured that one header (parsed with `:inet.parse_address/1`) wins, absent/malformed falls back to the peer address; `X-Forwarded-For` is never read; the connected socket uses the signed session `"client_address"`
- [X] T047 [P] [US6] Extend `test/fretmonk_web/plugs/public_plan_gate_test.exs` and `test/fretmonk_web/live/gallery_plan_visitor_live_test.exs`: 30 openings served (FR-023); 61st dead render → 429 + `retry-after` + `no-store` + `x-robots-tag: noindex` + `#plan-rate-limited` in the request language and no plan content; signed-in users are limited by address too; the first `handle_params` after a connected mount does not count, a later patch to an exercise counts and renders `#plan-rate-limited` in the LiveView; gallery list, sign-in, copy/report events and media never count
- [X] T048 [P] [US6] Add a limit case to `e2e/tests/gallery-visitor-read.spec.ts`: the e2e server never limits `127.0.0.1` in practice (T049 raises the limit in `config/e2e.exs`), so the case sends `x-e2e-client-ip` with its own documentation address (`203.0.113.x`, one per test), calls `POST /__test__/public-plan-limiter/exhaust` for that address (T049), then asserts the 429 page (`#plan-rate-limited`, no plan content) in PT and EN; the 61st real opening is covered by ExUnit (T045, T047)

### Implementation for User Story 6

- [X] T049 [US6] Create `lib/fretmonk_web/public_plan_limiter.ex` (GenServer owning public `:ordered_set` ETS `:public_plan_hits`, keys per data-model.md § 4, `hit/1`, test-only `reset/0`, 10 s sweep), add `config :fretmonk, FretmonkWeb.PublicPlanLimiter, limit: 60, window_s: 60` to `config/config.exs` (single source; lower in `config/test.exs` only if the tests need it), and start it in `lib/fretmonk/application.ex` before `FretmonkWeb.Endpoint`. E2E server (prod release, every Playwright request from `127.0.0.1`): the limiter reads its config at run time, so add `config :fretmonk, FretmonkWeb.PublicPlanLimiter, limit: 100_000, window_s: 60` to `config/e2e.exs` so the existing `gallery-*` specs and the visitor specs never get 429; export `CLIENT_IP_HEADER=x-e2e-client-ip` in `scripts/e2e/start_prod.sh` (requests without it fall back to the peer address, T050); add a test-only `exhaust/1` to the limiter (records `limit` hits for one address) and `post "/public-plan-limiter/exhaust", TestSupportController, :exhaust_public_plan_limit` (param `address`) to the `health_json` `/__test__` scope of `lib/fretmonk_web/router.ex` with its action in `lib/fretmonk_web/controllers/test_support_controller.ex`
- [X] T050 [P] [US6] Create `lib/fretmonk_web/client_address.ex` (`from_conn/1`, `from_connect_info/1` per contracts/http-routes.md "Client address"), read `CLIENT_IP_HEADER` into `Application.get_env(:fretmonk, :client_ip_header)` in `config/runtime.exs`, add `:peer_data` to the socket `connect_info` in `lib/fretmonk_web/endpoint.ex`, and add `"client_address"` to `UserAuth.visitor_session/1` (T009)
- [X] T051 [US6] Create `lib/fretmonk_web/controllers/public_plan_html.ex` and `lib/fretmonk_web/controllers/public_plan_html/rate_limited.html.heex` (page in `Layouts.public` chrome, `#plan-rate-limited`, heading and sentence per contracts/ui.md, no plan content) and the `rate_limited/1` component in `lib/fretmonk_web/components/gallery_components.ex` for live navigation; PT + EN strings
- [X] T052 [US6] Make `PublicPlanGate` (T011) call `PublicPlanLimiter.hit/1` first with `ClientAddress.from_conn/1`: limited → halt 429 with `retry-after`, `cache-control: no-store`, `x-robots-tag: noindex`, rendered by T051; only the four plan routes are behind it (depends on T049, T050, T051)
- [X] T053 [US6] In `GalleryPlanLive.handle_params/3` (`lib/fretmonk_web/live/gallery_plan_live.ex`) count one hit per connected navigation except the first `handle_params` after a connected mount, using the session address (fallback `get_connect_info(socket, :peer_data)`); limited → render `rate_limited/1` (depends on T049, T050, T051)
- [X] T054 [P] [US6] Document `CLIENT_IP_HEADER` and the limiter's one config place in `docs/operations/production-config.md` and set `CLIENT_IP_HEADER=fly-client-ip` in `fly.toml`

**Checkpoint**: all six stories independently functional.

---

## Phase 9: Polish & Cross-Cutting Concerns

**Purpose**: design records, conformance, docs, final gates.

- [X] T055 [P] Update `docs/system-design/06-screens.md`: registry rows for the visitor states of Published plan and Gallery exercise and § 8 compositions for visitor chrome, sign-in required, too many requests, publish/update notices, Make public confirmation (plan.md "Screens touched"); keep `mix test test/fretmonk_web/screen_registry_test.exs` green. Do not change a row's status on the strength of a comparison with its picture: that comparison is Pre-merge manual verification (end of this file)
- [X] T056 [P] Extend `e2e/tests/gallery-conformance-audit.spec.ts` with visitor visits of plan, exercise, sign-in-required, not-available and too-many-requests states (AA audit, SC-008; the too-many-requests visit uses its own `x-e2e-client-ip` address and the exhaust route of T049, never `127.0.0.1`), and `e2e/tests/design-conformance-layout.spec.ts` with the visitor routes at 320 and 1440 (FR-026); the comparison with `published-plan.png` is not part of this task (Pre-merge manual verification)
- [X] T057 [P] Record the two wave-010 launch conditions (report response time, rights check of team content named after commercial methods) as unchecked operator items in `docs/operations/go-live-runbook.md` (R-14); no product code depends on them
- [X] T058 Run `mix gettext.extract --merge` and confirm no missing or fuzzy entries for PT and EN in `priv/gettext/{en,pt_BR}/LC_MESSAGES/*.po`
- [X] T059 Run the targeted checks from `specs/059-public-plan-pages/quickstart.md` "Automated checks" (ExUnit files, `npm --prefix e2e run test:only -- gallery-visitor`, `-- publish-public`, `-- gallery-plan gallery-community-browse gallery-copy-flow gallery-report-flow`, `-- gallery-conformance-audit design-conformance-layout`), then `npm --prefix e2e run check:groups -- --union`; never the full suite
- [X] T060 Run `mix precommit` and `scripts/check.sh fast` and fix every pending issue (final gate)

---

## Dependencies & Execution Order

### Phase dependencies

- **Setup (1)** → **Foundational (2)** → all user stories. Foundational blocks every story.
- Inside Foundational: T003 → T004 → (T005, T006, T007); T007 → (T008, T011); T009 + T010 + T011 → T012 → T013.

### User story dependencies

- **US1 (P1)**: after Foundational; no other story needed. MVP.
- **US2 (P1)**: after US1 (needs the visitor render, T019); owns the shared sign-in link builder T024.
- **US3 (P1)**: after Foundational only (writer side and author screens); independent of US1 for build, its e2e needs US1 + US4 to show a visitor reading.
- **US4 (P1)**: after US1 (T019) and T024 (sign-in link); independent of US2/US3 otherwise.
- **US5 (P2)**: after US2 (T024, shared spec file).
- **US6 (P2)**: after Foundational (T011 gate); T053 edits the same file as T019/T040, so schedule after US1/US4.
- **Polish (9)**: after the stories wanted for release.

### Within each story

Tests first (they must fail), then context → web layer → strings. Tasks that touch the same file are not marked [P]: `gallery_plan_live.ex` (T019, T024, T040, T053), `gallery_components.ex` (T018, T025, T039, T044, T051), `gallery_plan_visitor_live_test.exs` (T014, T015, T021, T036, T037, T042, T047), `gallery-visitor-read.spec.ts` (T016, T038, T048), `gallery-visitor-return.spec.ts` (T023, T043), `public_plan_gate.ex` (T011, T052).

---

## Parallel Examples

**Foundational** (after T004): T005 ∥ T006 ∥ T007; later T008 ∥ T010.

**US1**: T014 ∥ T015 ∥ T016 (tests) — then T017 ∥ T018 → T019 → T020.

**US3**: T027 ∥ T028 ∥ T029 ∥ T030 (tests) — after T031: T032 ∥ T033 ∥ T034 ∥ T035.

**US6**: T045 ∥ T046 ∥ T047 ∥ T048 (tests) — T049 ∥ T050 ∥ T051 → T052 → T053; T054 anytime.

**Polish**: T055 ∥ T056 ∥ T057.

---

## Implementation Strategy

### MVP first

1. Phase 1 + Phase 2 (reach, access, optional-scope session, gate).
2. US1 (visitor reads) → validate with `test:only -- gallery-visitor-read`.
3. US4 (no leaks, withdrawal) before anything is enabled for real: reading without the leak guard must never ship alone. Treat **US1 + US4 + the US3 notices** as the minimum release set (constitution IV: publishing becomes a public act only with the notice).

### Incremental delivery

1. Foundational → US1 → US4 → US3 → US2 → US5 → US6 → Polish; each story is demonstrable on its own checkpoint.
2. US6 (limiter) is P2 in the spec but plan.md opens the pages with the plug in place; do not open the routes in production before T052 lands (operator gate with wave 010 launch conditions, T057).
3. Final gate is `mix precommit` and `scripts/check.sh fast` plus the targeted `test:only` runs; the full browser suite runs in CI on the `e2e` label.

---

### Pre-merge manual verification

Operator steps, not tasks: they need a person judging the running app, a second network or the production host, so they gate merging the pull request and are deliberately not checkboxes (constitution, Development Workflow). Do not re-add them as tasks, do not record a "pending" result, and do not raise `## NEEDS HUMAN` for them.

- Compare the visitor Published plan page (`/gallery/plans/:key`, `/gallery/publications/:id`, signed out) with `docs/system-design/screens/published-plan.png` at 1440 and check it at 320; record the result and the registry status in `docs/system-design/06-screens.md` (plan.md "Pre-merge manual verification").
- On the Fly.io deployment, confirm `CLIENT_IP_HEADER=fly-client-ip` yields distinct addresses for requests from two networks (limit isolation); record the result in `docs/operations/production-config.md`.
- Walk through the manual scenarios 1–6 of `specs/059-public-plan-pages/quickstart.md` against `mix phx.server` (scenario 6 needs a second network or host); record the result and any deviation as a comment on the feature's pull request.
- Before go-live, the operator settles the two wave-010 launch conditions recorded by T057 in `docs/operations/go-live-runbook.md` (report response time; rights check of team content named after commercial methods).
