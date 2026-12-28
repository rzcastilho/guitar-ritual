# Implementation Plan: Plans found in search and shared with a preview

**Branch**: `feature/061-search-and-sharing` | **Date**: 2026-12-28 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/061-search-and-sharing/spec.md` (backlog item
`010-public-gallery/003-search-and-sharing`).

## Summary

Make every plan a visitor may read (listed team plans and `reach: :public` publications) findable by
search engines and previewable in chats, and give its page a "Share" action.

Technical approach (details in [research.md](./research.md)):

- **Head tags**: a new pure module `FretmonkWeb.PlanPages` builds the `@seo` map that the root
  layout's existing `Layouts.seo_head/1` (spec 055) already renders. `GalleryPlanLive` assigns it
  only when a plan is readable; `GalleryLive` assigns a fixed one for the list. `seo_head/1` learns
  to omit `hreflang`/`og:locale` when empty and to take a separate `preview_description` (the
  "[level] · [load]" facts line). Plan title becomes the page title (R-01–R-04, R-07, R-09).
- **Portuguese addresses**: `/pt-BR/gallery/plans/:key` and its exercise twin, in a new
  `live_session` behind the same `:public_plan` gate and an `on_mount` that forces pt-BR without
  touching session or account (R-05). Preferred address = address of the language shown; bilingual
  plans declare `en`/`pt-BR`/`x-default` alternates; Portuguese-only plans and community plans
  declare none (R-06).
- **Site map**: `CrawlerController.sitemap/2` appends `/gallery`, team plan addresses and public
  publications from a new `Fretmonk.Gallery.findable_plans/0`, queried on every request (no cache,
  so changes show on the next request) (R-08).
- **Share**: a secondary button with a colocated hook `.SharePlan`: Web Share when
  `navigator.canShare` agrees, else Async Clipboard, else a selectable read-only field. Entirely
  client-side, so nothing is recorded (R-10).
- **No migration**, no new dependency, no Oban job.

Assumptions recorded (the session is headless; each is the most defensible reading):

1. Portuguese-only team plan opened on the existing address with an English chrome: the **head**
   is built in Portuguese (same as its canonical `/pt-BR` page); the visible page is unchanged
   (Portuguese plan text, chrome in the reader's language). Rejected: an English head over
   Portuguese plan text (mixes languages in the search result).
2. Refused/unavailable answers carry **no** `og:*` tags at all, rather than spec 055's generic
   preview (FR-015 says MAY; omission is the stricter privacy choice).
3. The browser tab title of a readable plan becomes "[plan title] · Fretmonk" for signed-in users
   too, as FR-027 and SC-008 now state (they except the FR-001–FR-003/FR-013/FR-014 head data).
   Rejected: identity-dependent titles (violates FR-001 "whoever").
4. `/gallery` now carries head tags, superseding spec 055's "no tags on `/gallery`" test assertion
   for that one path (contracts/head-tags.md § 3).
5. "Back to the gallery" on a `/pt-BR` plan page links to `/gallery` (the list has no language
   address); all plan and exercise links stay under the prefix.

## Technical Context

**Language/Version**: Elixir 1.20.5 / Erlang OTP 28.5 (`mise.toml`); TypeScript/JavaScript for the
colocated hook, built by the existing esbuild pipeline; Node 24.23 for tooling and Playwright.

**Primary Dependencies**: Phoenix ~> 1.8, Phoenix LiveView ~> 1.1 (colocated hooks), Gettext,
Ecto/Postgrex. No new dependency. Oban is present but unused by this feature (nothing to retry).

**Storage**: PostgreSQL 18 (Docker Compose service `db`). Read-only use of `gallery_plans`,
`gallery_plan_texts`, `publications`; no schema change, no migration.

**Testing**: ExUnit with `Phoenix.ConnTest`/`Phoenix.LiveViewTest` and `LazyHTML` on the dead
render's `<head>`; Playwright 1.65.2 (`e2e/`, targeted `test:only` runs) for Share, the `/pt-BR`
routes and the conformance audit.

**Target Platform**: Linux server (one Phoenix node) serving evergreen browsers, search-engine
crawlers and chat/social link-preview fetchers (no JavaScript executed by the latter two).

**Project Type**: Web application (Phoenix monolith with LiveView).

**Performance Goals**: sitemap built in two indexed queries per request (well under 100 ms at the
target scale); plan page adds one small query for text languages; Share puts the address in the
clipboard or menu in < 1 s (SC-005; it is local, no round trip).

**Constraints**: every URL from `FretmonkWeb.Endpoint.url()` + path, never the request host or
query (FR-005); no cache on the sitemap (FR-012); existing 60/min per-client limit applies to
`/pt-BR` addresses and preview fetchers alike (FR-028); nothing stored about readers or shares
(FR-026); text only from Gettext (PT/EN); tokens only in CSS.

**Scale/Scope**: ≤ 1,000 users, so the sitemap stays far below 50,000 URLs (no index file). Scope:
2 new routes, 1 new web module (`PlanPages`), 1 new context function, changes to 2 LiveViews, the
crawler controller, the root layout head component, `UserAuth` (one `on_mount` clause), the gallery
components (Share), Gettext catalogs, the screen registry and design docs.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design: still passing, no
violation.*

- [x] **I. Practice never stalls**: touches only public gallery pages, the sitemap and a client-only
  button; the practice session, timers and offline queue are untouched (FR-026). Share failure
  degrades to a manual-copy field with a plain message, no error code.
- [x] **II. Server data, device timing**: findability is decided on the server from the same
  predicates as `Gallery.access/2` (asserted equal by a test); Share runs on the device with no round
  trip. No timing/audio code is touched.
- [x] **III. Timing and audio accuracy**: N/A: the feature has no metronome, timer, tuner, recorder
  or video code path.
- [x] **IV. Privacy and untrusted content**: only `listed` team plans and `:published` + `:public`
  publications reach the sitemap, head or preview; `:signed_in`, withdrawn, unlisted and 429 answers
  carry nothing of the plan (contracts/head-tags.md § 2). No author name, email, topics or reader
  data in any tag. Titles/descriptions are rendered via HEEx escaping and XML-escaped in the
  sitemap. Shares are not recorded; no feature-use signal.
- [x] **V. Accessible and bilingual**: Share is a native button with accessible name, visible focus,
  ≥ 44 pt target, `role="status"` announcement and a labelled fallback field; all new strings
  (`gallery.share.*`, `meta.description.gallery`, `meta.description.plan_fallback`) in PT and EN
  catalogs; the `/pt-BR` addresses add Portuguese reachability without hard-coded text.
- [x] **VI. Agnostic spec, simplest solution**: spec stays technology-free; decisions live here and in
  research.md; no cache, no job, no sitemap index, no migration: the simplest design at the target
  scale.
- [x] **VII. Autonomous development**: all work is automatable (ExUnit + targeted Playwright); human
  checks (real chat previews, native share menu on phones, 1440-pt picture comparison) are listed for
  `tasks.md`'s "Pre-merge manual verification", not as tasks.
- [x] **VIII. Design system conformance**: screen changed: **Published plan**, picture
  `docs/system-design/screens/published-plan.png`, source `screens/source/Publicacao.dc.html`;
  builds from `02-components.md` §1 Button (secondary), §3 Text field (read-only fallback), §8 Notices
  (status line), `03-domain-components.md` §21 Published plan view, `04-patterns.md` §5.3 (load text
  via the existing `Duration.format_total/1`, rule 3). New routes `/pt-BR/gallery/plans/:key` and
  `/pt-BR/gallery/plans/:key/exercises/:template_key` are added to the registry rows "Published plan"
  and "Gallery exercise" of `06-screens.md` and to the runtime conformance audit (both themes, 1440
  and 320). The Share deviation from the picture is recorded in `06-screens.md` (FR-030). Gallery list
  (`gallery.png`) changes only in `<head>`: no visual change.
- [x] **IX. Free practice, fair Pro**: Share, plan pages and the sitemap are identical for visitors,
  Free and Pro (head asserted byte-identical across tiers); no tier value is read or added.
- [x] **Technology Stack**: Elixir/Phoenix contexts (`Fretmonk.Gallery` owns the query), LiveView
  screens, PostgreSQL, Gettext PT/EN, a LiveView colocated hook for client code. No deviation.
- [x] **Repository language**: all artifacts in en-US; Portuguese only as catalog values in
  contracts.
- [x] **Workflow gates**: no full browser suite scheduled; final gate is `scripts/check.sh fast` plus
  `test:only` runs listed in quickstart.md; new e2e specs (`gallery-share`, `gallery-seo`) land in
  the `gallery-write` project of the `gallery` group via `gallerySpecs`, checked by `check:groups`.
  Wave 010 operator gates (report response time, rights of commercially named team content) are
  launch conditions, not build blockers; this feature is where plans first become searchable, so
  they apply before deploy.

## Project Structure

### Documentation (this feature)

```text
specs/061-search-and-sharing/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01..R-12
├── data-model.md        # Phase 1: derived entities (no migration)
├── quickstart.md        # Phase 1: validation guide
├── contracts/
│   ├── head-tags.md     # head of plan pages, refused states, gallery list; catalog texts
│   ├── http-routes.md   # /pt-BR plan routes, sitemap.xml, robots.txt
│   └── ui-share.md      # Share button DOM, hook behavior, a11y
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks; not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
└── gallery.ex                              # + findable_plans/0; get_plan/3 adds :languages

lib/fretmonk_web/
├── router.ex                               # + /pt-BR scope, live_session :gallery_plan_pt_br
├── user_auth.ex                            # + on_mount {:page_language, code}
├── plan_pages.ex                           # NEW: head map, short description, facts line, URLs
├── components/
│   ├── layouts.ex                          # seo_head/1: optional alternates/locale, preview_description
│   └── gallery_components.ex               # + share_button/1 with colocated .SharePlan hook; prefixed links
├── controllers/
│   └── crawler_controller.ex               # sitemap appends list, team plans, publications
└── live/
    ├── gallery_plan_live.ex                # seo/page_title per state, path_prefix, forced language fetch
    └── gallery_live.ex                     # fixed list seo

priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po   # gallery.share.*, meta.description.gallery, .plan_fallback

docs/system-design/
├── 06-screens.md                           # registry rows + Share deviation + /pt-BR routes
└── 03-domain-components.md                 # §21 Published plan view: Share action

test/fretmonk/gallery_findable_test.exs                  # NEW
test/fretmonk_web/plan_pages_test.exs                    # NEW
test/fretmonk_web/live/gallery_plan_seo_test.exs         # NEW
test/fretmonk_web/live/gallery_list_seo_test.exs         # NEW
test/fretmonk_web/controllers/crawler_controller_test.exs  # extended
test/fretmonk_web/seo_head_test.exs                      # /gallery assertion updated

e2e/tests/gallery-share.spec.ts                          # NEW (gallery-write project)
e2e/tests/gallery-seo.spec.ts                            # NEW (gallery-write project)
e2e/tests/gallery-conformance-audit.spec.ts              # + /pt-BR plan route
```

**Structure Decision**: the existing Phoenix monolith layout: domain query in the `Fretmonk.Gallery`
context (`lib/fretmonk/`), web concerns in `lib/fretmonk_web/` (router, LiveViews, components,
controllers, a new `plan_pages.ex` beside the existing `public_pages.ex`), unit/integration tests in
`test/`, browser specs in `e2e/tests/`, design documentation in `docs/system-design/`. No new
directory is introduced.

## Complexity Tracking

No constitution violation. Choices that deviate from a previous spec's wording, with the rejected
alternative:

| Decision | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| `/gallery` gains head tags (spec 055 test said none) | FR-014/FR-018 require a title, description and preferred address for the list | Leaving `/gallery` bare fails FR-018 |
| Separate `live_session` for `/pt-BR` plan routes | Fixes the locale at mount, before first render, for visitors and signed-in users without writing session/account | A `?lang=` query creates exactly the address variants FR-005 forbids; branching on the URI in one session sets the locale after mount |
| Pt-only team plan head in Portuguese on the English-chrome address | Both addresses must point to one canonical Portuguese page without mixing languages in the search result | An English head over Portuguese content contradicts the canonical it names |
| No `og:*` on refused states | FR-015 MAY allows the generic preview; omitting it cannot leak plan data and needs no extra state | Emitting the generic preview adds a branch with no requirement behind it |
