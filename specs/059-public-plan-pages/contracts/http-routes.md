# Contract: HTTP routes and pipeline (059)

## Router changes

```text
pipeline :public_plan
  plug :put_no_store                 # cache-control: no-store, private; pragma: no-cache
  plug FretmonkWeb.Plugs.PublicPlanGate

scope "/", FretmonkWeb
  pipe_through [:browser, :public_plan]
  live_session :gallery_plan,
    on_mount: [{FretmonkWeb.UserAuth, :mount_current_scope}, FretmonkWeb.FrameHooks],
    session: {FretmonkWeb.UserAuth, :visitor_session, []}
    live "/gallery/plans/:key",                                GalleryPlanLive, :show
    live "/gallery/plans/:key/exercises/:template_key",        GalleryPlanLive, :exercise
    live "/gallery/publications/:id",                          GalleryPlanLive, :publication
    live "/gallery/publications/:id/exercises/:ref",           GalleryPlanLive, :publication_exercise
```

The four routes are removed from `live_session :frame`. Addresses, params and the filter query
string (`?q=&level=&topic=&source=`) are unchanged (FR-001a). `/gallery` stays in `:frame`.

## Responses of the four addresses (dead render)

| Case | Status | Headers | Body |
|---|---|---|---|
| Readable, visitor or signed in | 200 | `cache-control: no-store, private` | Plan or exercise page; visitor chrome when no session (contracts/ui.md) |
| Publication `published` + `signed_in` reach, visitor | 200 | `cache-control: no-store`, `x-robots-tag: noindex` | Sign-in-required page, no plan data |
| Same, signed in | 200 | `cache-control: no-store` | Plan page as today |
| Not readable (any cause, any reader) | 404 | `cache-control: no-store`, `x-robots-tag: noindex` | The existing "plan not available" component, inside the reader's chrome |
| Rate limited (61st within 60 s from one address) | 429 | `retry-after: <1..60>`, `cache-control: no-store`, `x-robots-tag: noindex` | Short page in request language: heading "Too many requests", "Try again in a moment."; no plan content; halted before the LiveView |

## Live navigation inside the page

`handle_params` of a connected `GalleryPlanLive` (patch/navigate between plan and its exercises)
re-reads availability and counts one hit, except the first `handle_params` after a connected
mount. A limited hit renders the "too many requests" state (`#plan-rate-limited`) in the page;
an unavailable target renders `unavailable/1`; a sign-in-required target renders
`sign_in_required/1`.

## Sign-in return

Visitor actions link to `/sign-in?return_to=<path>` where `<path>` is the current plan or
exercise path with its filter query, built server-side and passed through
`FretmonkWeb.ReturnTo.sanitize/1`. After a successful sign-in (existing account or new one),
`AuthController` returns to it (existing R-09 behavior). Any `return_to` that is not an internal
path is dropped and the default destination (`/plan`) is used (FR-010).

## Client address

`FretmonkWeb.ClientAddress`:

- `from_conn(conn)`: when `Application.get_env(:fretmonk, :client_ip_header)` is a header name
  (runtime env `CLIENT_IP_HEADER`, unset by default), parse that header's single value with
  `:inet.parse_address/1`; otherwise, or when absent/malformed, `conn.remote_ip`.
- The dead render stores the resolved address (as a string) in the LiveView session under
  `"client_address"` via `visitor_session/1`; the connected socket uses that value (signed by
  Phoenix, not settable by the client), falling back to `get_connect_info(socket, :peer_data)`.
- `X-Forwarded-For` is never read. `docs/operations/production-config.md` documents
  `CLIENT_IP_HEADER` (Fly.io: `fly-client-ip`, set in `fly.toml`).

## Unchanged

`/sitemap.xml` and `/robots.txt` (no plan addresses added, FR-023a); `/sign-in`,
`/auth/google`, `/auth/google/callback`; the service worker scope and cache (only `/offline`).
