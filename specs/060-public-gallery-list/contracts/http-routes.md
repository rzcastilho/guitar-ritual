# Contract: HTTP routes (060)

No new address. One route changes who may open it; the landing page's response gains content.

## `GET /gallery` (LiveView `FretmonkWeb.GalleryLive`, `:index`)

Router (research R-01):

```elixir
pipeline :gallery_list do
  plug :put_no_store
  plug FretmonkWeb.Plugs.GalleryListGate
end

scope "/", FretmonkWeb do
  pipe_through [:browser, :gallery_list]

  live_session :gallery_list,
    on_mount: [{FretmonkWeb.UserAuth, :mount_current_scope}, FretmonkWeb.FrameHooks],
    session: {FretmonkWeb.UserAuth, :visitor_session, []} do
    live "/gallery", GalleryLive, :index
  end
end
```

`live "/gallery"` is removed from the `:frame` live session.

### Query parameters (unchanged, spec 011)

| Name | Values | Invalid / absent |
|---|---|---|
| `q` | any text; trimmed, cut to 200 characters | `""` = no search |
| `level` | `beginner`, `intermediate`, `advanced` | ignored |
| `topic` | `technique`, `scales`, `chords`, `rhythm`, `improvisation`, `music-theory`, `ear-training`, `repertoire` (`Fretmonk.Gallery.Topic` values) | ignored |
| `source` | `team`, `community` | ignored |

### Responses

| Case | Status | Headers | Body |
|---|---|---|---|
| Accepted opening, visitor | 200 | `cache-control: no-store, private` (via `put_no_store`); **no** `x-robots-tag` | visitor layout (`Layouts.visitor`): lockup → `/`, `#visitor-sign-in`, `#visitor-start-free`; the list of R(nil) |
| Accepted opening, signed-in | 200 | same | `Layouts.frame` with today's navigation; the list of R(scope) (unchanged content) |
| 61st+ opening in 60 s from one client address (either reader) | 429 | `retry-after: <1..60>`, `cache-control: no-store, private`, `x-robots-tag: noindex` | `PublicPlanHTML :rate_limited` page (spec 059 text "too many requests, try again in a moment"), no plan content; conn halted |
| Query failure | 200 | same as accepted | load-error panel with a retry link to the same filtered address; no cards |

Counting (FR-021): only requests that pass the router pipeline count (`GalleryListGate`). LiveView
`push_patch` (filter change, clear filters), `show_more` events, history back/forward between patched
states, and socket (re)connects are not counted. The bucket `:gallery_list` is independent of the
`:plan_page` bucket of the four plan addresses (spec 059), which is unchanged.

### Sign-in hand-off

`#visitor-sign-in` and `#visitor-start-free` → `/sign-in?return_to=<path>` where `<path>` is
`/gallery` plus the **normalized** filters (`Gallery.filters_to_params/1`), URL-encoded. After sign-in
`ReturnTo.sanitize/1` admits only internal paths (FR-015, unchanged). Leaving sign-in unfinished
leaves `/gallery` readable (no session state is written by the visitor list).

## Plan addresses of spec 059 (`/gallery/plans/:key`, `/gallery/publications/:id`, exercises)

Unchanged contract, except the visitor header now also carries `#visitor-start-free` (same href as
`#visitor-sign-in`). The "back to the gallery" link keeps carrying the list's filters and now opens
for visitors too.

## `GET /` and `GET /pt-BR` (PageController `:landing`)

Pipelines unchanged (`:redirect_if_authenticated`: a signed-in user is redirected as today). In the
`#plans` section:

| Element | Before | After |
|---|---|---|
| `#landing-plans-cta` | `href="/sign-in"`, label `landing.plans.cta` "Sign in to see the gallery" | `href="/gallery"`, label `landing.plans.cta` "Browse the gallery" / "Ver a galeria" (outline button kept) |
| `#landing-plans-list` | absent | `<ul>` of up to 3 `plan_card` items (ids `landing-plan-<key>`), each `href="/gallery/plans/<key>"`; omitted when there are none |

No change to the other landing calls to action (`#landing-sign-in`, `#landing-start-free`,
`#landing-hero-cta`, `#landing-closing-cta` still go to `/sign-in`), to the SEO head, to
`robots.txt` or to `sitemap.xml` (FR-023).
