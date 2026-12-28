# Research: Public plan pages for visitors (059)

All Technical Context items were resolvable from the repository and the constitution; no open
clarification remained. Each decision below is recorded as Decision / Rationale /
Alternatives considered.

## R-01 Routing: one optional-scope live session for the four plan addresses

**Decision**: Move the four existing routes `/gallery/plans/:key`,
`/gallery/plans/:key/exercises/:template_key`, `/gallery/publications/:id` and
`/gallery/publications/:id/exercises/:ref` out of `live_session :frame` into a new
`live_session :gallery_plan` in a new router scope piped through `[:browser, :public_plan]`
(no `:require_authenticated`). Its `on_mount` is
`[{FretmonkWeb.UserAuth, :mount_current_scope}, FretmonkWeb.FrameHooks]`, and its
`session: {FretmonkWeb.UserAuth, :visitor_session, []}`. `GalleryPlanLive` keeps serving all four
actions (same module, same addresses: FR-001a). `/gallery` (the list) stays in `:frame`
behind sign-in (feature 002).

**Rationale**: the addresses must not change (FR-001a), so the gate moves, not the route.
Phoenix applies `on_mount` per live session, and a live session cannot mix a required and an
optional scope, so the plan pages need their own. `mount_current_scope` assigns the scope when a
valid session token exists and `nil` otherwise, and keeps the per-event revalidation for a
signed-in socket (a revoked session degrades to visitor on the next event, never to another
user).

**Alternatives considered**: (a) a second "public" LiveView module and route prefix
(`/p/:id`) — rejected, FR-001a forbids a second address and FR-007 wants identical content;
(b) make the whole `:frame` session optional and gate each other LiveView individually —
rejected, it would touch a dozen screens and weaken the existing gate. Cost accepted: a
`push_navigate` from `/gallery` (in `:frame`) to a plan page now crosses live sessions and
becomes a full page load; content and behavior are unchanged (FR-007) and the existing
`gallery-*` browser specs assert content, not transport.

## R-02 Visitor scope representation

**Decision**: a visitor is `current_scope: nil`. `Fretmonk.Gallery.get_plan/2`,
`get_plan_exercise/3`, `get_publication/2` and `get_publication_exercise/3` gain a `nil`
clause (or accept `Scope.t() | nil`); for `nil`, `own?` is `false` and the content language is
the request's interface language passed in by the LiveView. All write functions (`Plans.copy_*`,
`Reports.submit`, `Plans.activate_plan`) keep requiring `%Scope{}`; the LiveView never calls
them with `nil` (event clauses match only when `current_scope` is a `%Scope{}`).

**Rationale**: the codebase already uses `nil` for a signed-out conn (`fetch_current_scope`)
and pattern-matches `%Scope{}` on every write, so a visitor cannot reach a write path by a
forged event (Principle II). No anonymous identity is invented (FR-024).

**Alternatives considered**: a `%Scope{user: nil}` "anonymous scope" — rejected, every
existing `%Scope{user: user}` match would then accept it and some would crash on `user.id`.

## R-03 Reach: column on `publications`, not a separate table

**Decision**: add `reach` (`Ecto.Enum` over `:signed_in | :public`, `NOT NULL`, DB default
`'signed_in'` so every existing row backfills to signed-in only, FR-012) and `made_public_at`
(`utc_datetime_usec`, null) to `publications`, with a check constraint
`(reach = 'public') = (made_public_at IS NOT NULL)`. Insert and republish set
`reach: :public, made_public_at: now`; `update_publication` sets them when the row was
`:signed_in` (FR-015a); new `Publications.make_public/3` sets them for a `:published`,
`:signed_in` row of the owner. Team withdraw/restore changesets never cast or change them
(FR-013, FR-020). No changeset narrows reach (FR-014).

**Rationale**: reach is one attribute of one publication with one-way transitions; a column
plus a check constraint is the simplest storage that the database itself keeps coherent
(Principle VI). `made_public_at` is the only agreement data kept (FR-015b).

**Alternatives considered**: a `publication_consents` table with notice version and device
data — rejected, FR-015b keeps "nothing more" and constitution IV allows only what the feature
needs; a boolean `public` — rejected, the enum reads in exports and allows a future reach
without a migration of meaning.

## R-04 Withdrawal takes effect at once; no stale copy

**Decision**: availability is evaluated on every request and every `handle_params` against
the database (`status = :published` for publications, `listed` for team plans), which the code
already does. The new `:public_plan` pipeline sets `cache-control: no-store, private` and
`pragma: no-cache` (same as `require_authenticated`), so neither the browser HTTP cache nor the
back/forward cache keeps a copy. The service worker (`assets/js/sw.ts`) caches only `/offline`
and is not changed; a test asserts it still does not cache plan addresses.

**Rationale**: FR-019 "no stale copy … including copies kept on a device by the product".

**Alternatives considered**: PubSub push to open sockets on withdrawal — rejected, the spec
only requires the next request (reload, next exercise, return) to see it; an open page already
showing content is not required to blank itself, and the extra moving part is not needed at
this scale.

## R-05 Rate limit: in-node ETS sliding window, per client address

**Decision**: `FretmonkWeb.PublicPlanLimiter`, a `GenServer` that owns a public
`:ordered_set` ETS table keyed `{address, monotonic_us, unique}`; `hit(address)` counts
entries for the address newer than `now − 60 s` with `:ets.select_count/2` and inserts one
when the count is `< limit`, returning `:ok` or `{:limited, retry_after_s}`; a sweep every 10 s
deletes entries older than 60 s (FR-024 "no longer than that needs"). The limit (60) and window
(60 s) are read from `Application.get_env(:fretmonk, PublicPlanLimiter)` with one default in
`config/config.exs` (spec assumption: one place, team can change it). Started in
`Fretmonk.Application`'s children under the web supervisor before the Endpoint.

What counts (FR-022): one hit per dead render of a plan/exercise page (the `PublicPlanGate`
plug), and one hit per `handle_params` of a connected `GalleryPlanLive` **except** the first
one after a connected mount (that one is the same opening as the dead render). Gallery list,
sign-in, copy/report events and media are not on these paths and never count.

**Rationale**: single node (Principle VI, constitution scale), so an ETS table is exact and
needs no dependency; a sliding window matches "the last 60 seconds" and guarantees the
address works again within one minute after it stops (FR-022, SC-007).

**Alternatives considered**: Hammer or PlugAttack — rejected, a new dependency for ~60 lines
on one node; a PostgreSQL counter table — rejected, a write per anonymous page view and
persistent visitor data (FR-024); fixed one-minute buckets — rejected, allows 120 requests
across a bucket edge, which breaks the 61st-is-refused test.

## R-06 Client address "as established by the hosting"

**Decision**: `FretmonkWeb.ClientAddress.from_conn/1` and `from_connect_info/1`. By default
the address is `conn.remote_ip` (LiveView: `connect_info.peer_data.address`). When the
operator sets `CLIENT_IP_HEADER` (runtime env, e.g. `fly-client-ip` on Fly.io, where
`fly.toml` sets it), the value of that one header is used, parsed with `:inet.parse_address/1`,
falling back to the peer address when absent or malformed. `X-Forwarded-For` is never read by
default. The socket's `connect_info` gains `:peer_data` and `:x_headers` (for a header that
starts with `x-`) — for `fly-client-ip`, which is not an `x-` header, the dead render puts the
resolved address into the LiveView session through `visitor_session/1` (signed by Phoenix,
so the client cannot alter it) and the connected mount uses that value. Documented in
`docs/operations/production-config.md` next to `TRUST_FORWARDED_PROTO`.

**Rationale**: FR-022 "never a value the client sets by itself"; same trust model the repo
already uses for `X-Forwarded-Proto` (off by default, operator opts in).

**Alternatives considered**: always trust `X-Forwarded-For` — rejected, spoofable when the
app is reachable directly; `remote_ip` plug dependency — rejected, one header read does not
need a library.

## R-07 HTTP status and indexing signals (FR-018, FR-022, FR-023a)

**Decision**: a plug `FretmonkWeb.Plugs.PublicPlanGate` in the `:public_plan` pipeline runs
before the LiveView dead render. It (1) calls the limiter and, when limited, halts with `429`,
`retry-after: <s>`, `x-robots-tag: noindex` and a small controller-rendered page from
`PublicPlanHTML` in the request language (no plan content); (2) calls
`Fretmonk.Gallery.access(scope, kind, id_or_key, sub_key)` — one indexed lookup returning
`:readable | :sign_in_required | :unavailable` — and sets `put_status(404)` plus
`x-robots-tag: noindex` for `:unavailable`, and `x-robots-tag: noindex` for
`:sign_in_required`; readable pages get no indexing header (feature 003 decides). The LiveView
dead render keeps the status already on the conn. On live navigation the LiveView renders the
same states (it cannot change an HTTP status; there is no HTTP response).

**Rationale**: the LiveView alone cannot set a 404 or 429 status; a plug can, and it keeps the
rendered page the same component signed-in users already get (FR-018: one page for everyone).

**Alternatives considered**: raising a `plug_status: 404` exception — rejected, it replaces
the page with the generic error page and the signed-in frame; a meta robots tag only — kept as a
second signal in the root layout (`<meta name="robots" content="noindex">` when the assign
`noindex` is true) but the header is the primary one.

## R-08 Visitor chrome and actions

**Decision**: `GalleryPlanLive.render/1` uses `<Layouts.frame>` when `@current_scope` is a
scope (unchanged for signed-in users, FR-007) and a new `<Layouts.visitor>` otherwise: the
`public_chrome` top bar (brand lockup linking to `/`) plus a "Sign in" outline link
(`#visitor-sign-in`) to `/sign-in?return_to=<current path>`, and the language control already
used on signed-out pages. The plan body components (`week/1`, `exercise_view/1`,
`unavailable/1` in `FretmonkWeb.GalleryComponents`) receive a `visitor?` attr: when true the
copy button and the report button become links (`#visitor-copy`, `#visitor-report`) to the same
sign-in address with `return_to` set to the plan path (FR-008, FR-009), no copy dialog,
activation question, "Yours" tag or report form is rendered (FR-005), and nothing else in the
body changes. `return_to` is built server-side from the route and passed through
`FretmonkWeb.ReturnTo.sanitize/1` (FR-010); the sign-in controller already applies it after the
popup flow, for new and existing accounts.

A new `sign_in_required/1` component renders the FR-017 state (`#plan-sign-in-required`):
heading "Sign in to read this plan", one sentence, the sign-in link with `return_to`; it
receives no plan data at all (the context returns only the atom).

**Rationale**: reuses the body components so content is identical by construction (FR-007),
and keeps every account action server-side impossible for `nil` (R-02).

## R-09 Visitor language

**Decision**: `UserAuth.visitor_session/1` (the live session `session:` MFA, run at dead render)
returns `%{"visitor_locale" => conn.assigns.locale_code, "client_address" => ...}` when
`current_scope` is nil. `mount_current_scope` for a nil scope sets Gettext's locale from it
(through `Languages.gettext_locale/1`) and assigns `:locale`. Team plan text uses
`Languages.content(locale)` with the existing Portuguese fallback of `Gallery.localize/2`
(spec 011 R-09, FR-006). Author text is rendered with HEEx escaping, as today.

**Rationale**: a connected LiveView has no `accept-language`; the signed session value from
the dead render is the established pattern for passing request facts to the socket, and it is a
browser-held value, not a server record about the visitor (FR-024).

## R-10 Consent notices and "Make public"

**Decision**: `PublishPlanLive` (`:new` and `:update`) adds a notice region
(`#publish-public-notice`) above the confirm button with the catalog text "Anyone on the
internet can read this plan and your display name, without signing in." plus the existing
"what becomes public / what never does" list (FR-016); on `:update` of a `:signed_in`
publication it adds `#publish-update-makes-public` ("Confirming this update also makes the plan
public.", FR-015a). The post-publish confirmation repeats the notice. `PlanLive` publication
area shows the reach in words (`#publication-reach`: "Visible to signed-in users only" /
"Public: anyone with the link can read it") and, for an available `:signed_in` own publication
only, a "Make public" secondary button (`#publication-make-public`) that opens the existing
notice-region confirmation pattern (the same one used by "Withdraw from gallery") with the
FR-016 text, Cancel and Confirm (`#publication-make-public-confirm`). Confirm calls
`Publications.make_public(scope, request_id, plan_id)` through the existing idempotent
`Ledger.run/5` with action `"make_publication_public"`.

**Rationale**: reuses the publication management area and confirmation pattern of spec 038
(design system 03 §24, 04 notice region), no new component.

## R-11 Feature-use events and visitors

**Decision**: no change to `Fretmonk.Metrics`; the `feature_use.ts` client only posts with a
signed-in session (`/metrics/feature-use` is behind `:practice_json`, which needs a scope) and
the visitor chrome does not mount the hooks that send them. A LiveView test asserts no
`feature_use_events` row and no `Accounts` row is written by a visitor request (FR-024).

## R-12 Privacy page and data export

**Decision**: add one paragraph to the privacy page template in both catalogs (FR-025) and add
a `"publications"` section to `Fretmonk.DataExport` with, per publication of the user: `id`,
`title`, `status`, `reach`, `made_public_at`, `published_at` (FR-015b). The export currently has
no publications section; adding it is additive to the JSON document.

## R-13 Browser test placement

**Decision**: new Playwright specs are named `gallery-visitor-*.spec.ts` (match `gallerySpecs`
→ project `gallery-write` → group `gallery`) and `publish-public-*.spec.ts` (match
`communitySpecs` → project `community-write` → group `community`). The conformance audit
(`gallery-conformance-audit.spec.ts`) gains visitor visits of the plan, exercise,
sign-in-required and not-available states; `design-conformance-layout.spec.ts` gains the
visitor routes at 320 and 1440. `npm --prefix e2e run check:groups -- --union` confirms the
group stays under 400 tests.

## R-14 Launch conditions

**Decision**: recorded in `docs/operations/go-live-runbook.md` as two unchecked operator items
for wave 010 (report response time, rights check of team content named after commercial
methods). No product code, flag or text depends on them (spec Assumptions).
