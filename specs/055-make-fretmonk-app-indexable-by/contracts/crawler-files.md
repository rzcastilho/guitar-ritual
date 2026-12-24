# Contract: crawler files

Controller: `FretmonkWeb.CrawlerController` (`lib/fretmonk_web/controllers/crawler_controller.ex`).
Pipeline `:crawler`: no `accepts`, no session, no CSRF, no auth, no locale — identical answer for
signed-in and signed-out visitors and for any `Accept` header. `<origin>` =
`FretmonkWeb.Endpoint.url()`.

`priv/static/robots.txt` is deleted and `robots.txt` removed from `FretmonkWeb.static_paths/0`
(otherwise `Plug.Static` would serve the old file before the router).

## `GET /robots.txt`

- Status `200`, `content-type: text/plain; charset=utf-8`.
- Body (exactly):

```text
User-agent: *

Sitemap: <origin>/sitemap.xml
```

- No `Disallow` and no `Allow` line; production line is `Sitemap: https://fretmonk.app/sitemap.xml`.

## `GET /sitemap.xml`

- Status `200`, `content-type: application/xml; charset=utf-8`.
- Body:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
  <url><loc><origin>/</loc></url>
  <url><loc><origin>/terms</loc></url>
  <url><loc><origin>/privacy</loc></url>
  <url><loc><origin>/pt-BR</loc></url>
  <url><loc><origin>/pt-BR/terms</loc></url>
  <url><loc><origin>/pt-BR/privacy</loc></url>
</urlset>
```

- Exactly six `<loc>` elements, in this order; no `lastmod`, `changefreq` or `priority`; `<loc>`
  values XML-escaped; identical to the canonical URLs of `contracts/head-tags.md`.
- Not a page: no layout, no registry row (`CrawlerController` is not in the registry test's
  `@page_plugs`).

## Tests

- ExUnit `test/fretmonk_web/controllers/crawler_controller_test.exs`: status, content type, exact
  robots body (one `Sitemap:` line, zero `Disallow`), sitemap parsed with `LazyHTML`/regex — six
  `loc` in order, starts with the test origin; same body when signed in; `Accept: text/html` served.
- Playwright `e2e/tests/landing-seo.spec.ts`: both files through the e2e host, `Sitemap:` line uses
  the e2e origin.
