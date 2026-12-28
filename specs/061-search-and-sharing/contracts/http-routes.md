# Contract: routes and the site map

## 1. New routes (`lib/fretmonk_web/router.ex`)

```elixir
scope "/pt-BR", FretmonkWeb do
  pipe_through [:browser, :pt_br_page, :public_plan]

  live_session :gallery_plan_pt_br,
    on_mount: [
      {FretmonkWeb.UserAuth, :mount_current_scope},
      {FretmonkWeb.UserAuth, {:page_language, "pt-BR"}},
      FretmonkWeb.FrameHooks
    ],
    session: {FretmonkWeb.UserAuth, :visitor_session, []} do
    live "/gallery/plans/:key", GalleryPlanLive, :show
    live "/gallery/plans/:key/exercises/:template_key", GalleryPlanLive, :exercise
  end
end
```

| Address | Who | Status | Headers | Body |
|---|---|---|---|---|
| `/pt-BR/gallery/plans/:key`, listed plan | anyone | 200 | `cache-control: no-store` | plan page in Portuguese, Share, head of head-tags.md § 1 |
| same, unknown / malformed / unlisted key | anyone | 404 | `no-store`, `x-robots-tag: noindex` | "plan not available" |
| `/pt-BR/gallery/plans/:key/exercises/:template_key` | anyone | as `/gallery/plans/:key/exercises/:template_key` (spec 059) | same | exercise in Portuguese, no search head |
| any of the above over 60 openings/min from one client address | anyone | 429 | `retry-after`, `no-store`, `x-robots-tag: noindex` | `PublicPlanHTML.reject_rate_limited/2`, nothing of the plan |
| `/pt-BR/gallery/publications/:id[/exercises/:ref]` | anyone | 404 | router default | no plan data |

The `/pt-BR` plan addresses share the per-client bucket of `/gallery/plans/*` and
`/gallery/publications/*` (one `PublicPlanLimiter.hit(:plan_page, …)` per opening). A signed-in user
is never redirected away and the account language and session `"locale"` are not written.

Links rendered on a `/pt-BR` page:

| Link | Href |
|---|---|
| exercise of the plan | `/pt-BR/gallery/plans/:key/exercises/:template_key?{filters}` |
| back from an exercise to its plan | `/pt-BR/gallery/plans/:key?{filters}` |
| "Sign in" / copy-as-visitor return | `/sign-in?return_to=/pt-BR/gallery/plans/:key…` (`ReturnTo.sanitize/1` must accept the prefix; a test asserts the round trip) |
| back to the gallery | `/gallery?{filters}` (the list has no language address) |

Existing routes, addresses and their behavior are unchanged; a link shared before this feature
answers as before.

## 2. `GET /sitemap.xml`

Pipeline `:crawler` (no session, no rate limit, no locale). `content-type: application/xml`.

```xml
<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
  <url><loc><origin>/</loc></url>
  <url><loc><origin>/terms</loc></url>
  <url><loc><origin>/privacy</loc></url>
  <url><loc><origin>/pt-BR</loc></url>
  <url><loc><origin>/pt-BR/terms</loc></url>
  <url><loc><origin>/pt-BR/privacy</loc></url>
  <url><loc><origin>/gallery</loc></url>
  <!-- per listed team plan, by team_key -->
  <url><loc><origin>/gallery/plans/{key}</loc></url>        <!-- only if it has English text -->
  <url><loc><origin>/pt-BR/gallery/plans/{key}</loc></url>
  <!-- per publication with status :published and reach :public, by id -->
  <url><loc><origin>/gallery/publications/{id}</loc></url>
</urlset>
```

Rules checked by tests:

- with no team plan and no public publication: exactly the seven first entries; the document parses
  as XML;
- loading a bilingual team plan adds its two entries on the next request; unlisting removes both;
  restoring adds them back; a pt-only plan adds only the `/pt-BR` entry;
- making a publication public adds it; withdrawing it (author or team) removes it; a `:signed_in`
  publication is never listed; updating a public publication's title leaves the entry unchanged;
- each entry is unique; no entry has a query string, `lastmod`, `changefreq`, `priority` or
  `xhtml:link`;
- the set of plan URLs equals the set of addresses for which `Gallery.access(nil, target)` is
  `:readable` (seeded with one of each state);
- no entry for an exercise address or a filtered list address.

## 3. `GET /robots.txt`

Unchanged: `User-agent: *`, no `Disallow`, `Sitemap: <origin>/sitemap.xml`.
