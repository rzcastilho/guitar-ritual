# Quickstart: validate feature 110 (indexable public pages)

## Prerequisites

- Toolchain from `mise.toml` (`mise install` already done in the image).
- Database: `docker compose up -d --wait db` (service `db`, port 5432, `pg_isready` healthcheck).
- `mix deps.get && mix ecto.setup` (first run), `npm --prefix e2e ci` for browser checks.

## Manual run (local)

```bash
mix phx.server   # http://localhost:4000
```

| Step | Command / action | Expected |
|---|---|---|
| 1 | `curl -s http://localhost:4000/pt-BR -H 'accept-language: en' \| grep -o '<html lang="[^"]*"'` | `<html lang="pt-BR"` and Portuguese text |
| 2 | `curl -s http://localhost:4000/ \| grep -E 'canonical\|hreflang\|og:\|twitter:\|name="description"'` | tags of `contracts/head-tags.md`, canonical `http://localhost:4000/` |
| 3 | `curl -s http://localhost:4000/ \| grep -o '<title>[^<]*'` | product name appears once |
| 4 | `curl -s http://localhost:4000/robots.txt` | `User-agent: *` and `Sitemap: http://localhost:4000/sitemap.xml`, no `Disallow` |
| 5 | `curl -si http://localhost:4000/sitemap.xml` | `200`, `application/xml`, six `<loc>` in the order of `contracts/crawler-files.md` |
| 6 | `curl -sI 'http://localhost:4000/sign-in?return_to=/plan' \| grep -i x-robots` | `x-robots-tag: noindex` |
| 7 | `curl -sI http://localhost:4000/ \| grep -i x-robots` | nothing |
| 8 | `curl -s http://localhost:4000/pt-br -o /dev/null -w '%{http_code}'` | `404` |
| 9 | Open `/pt-BR` in a browser, Tab to the footer, follow "English" then "Português (Brasil)" | focus ring visible, each reaches its page; current one has `aria-current="page"` |
| 10 | `curl -s http://localhost:4000/images/og-image.png -o /tmp/og.png && file /tmp/og.png` | `PNG image data, 1200 x 630` |

Regenerating the preview image (only when the logo changes):
`node e2e/scripts/render-preview-image.mjs` → `priv/static/images/og-image.png`.

## Automated checks

| Check | Command | Covers |
|---|---|---|
| Public routes, language, signed-in redirect, noindex header | `mix test test/fretmonk_web/controllers/page_controller_test.exs` | FR-001–FR-003, FR-011 |
| Auth callback noindex | `mix test test/fretmonk_web/controllers/auth_controller_test.exs` | FR-011 |
| Head tags per page and language, absence elsewhere, landing title | `mix test test/fretmonk_web/seo_head_test.exs` | FR-004, FR-005, FR-007 |
| Address table, descriptions 50–160 chars | `mix test test/fretmonk_web/public_pages_seo_test.exs` | FR-004, FR-006, FR-009 |
| Sitemap and robots | `mix test test/fretmonk_web/controllers/crawler_controller_test.exs` | FR-009, FR-010 |
| Preview image 1200×630 | `mix test test/fretmonk_web/static_preview_image_test.exs` | FR-012 |
| Screen registry covers `/pt-BR*` | `mix test test/fretmonk_web/screen_registry_test.exs` | FR-014 |
| Catalog parity / coverage / titles | `mix test test/fretmonk_web/catalog_parity_test.exs test/fretmonk_web/catalog_coverage_test.exs test/fretmonk_web/page_titles_test.exs` | FR-006, FR-007 |
| New browser spec | `npm --prefix e2e run test:only -- landing-seo` | FR-001, FR-004, FR-008–FR-010 in the browser |
| Landing specs keep passing | `npm --prefix e2e run test:only -- landing` | FR-013 |
| Sign-in specs keep passing | `npm --prefix e2e run test:only -- sign-in` | FR-013 |
| Conformance audit visits `/pt-BR*` | `npm --prefix e2e run test:only -- gallery-conformance-audit` | constitution VIII rule 2 |
| Group budget | `npm --prefix e2e run check:groups -- --union` | `account` group ≤ 400 tests |
| Final gate | `scripts/check.sh fast` | format, compile warnings, assets build, `gettext.extract --check-up-to-date`, ExUnit, group check, client typecheck and tests |

## Post-deploy (manual, owner)

- Submit `https://fretmonk.app/sitemap.xml` to Google Search Console and Bing Webmaster Tools;
  request indexing of `/` and `/pt-BR`; record console results in `docs/operations/` (SC-005).
- Share `/` and `/pt-BR` in a link-preview debugger (e.g. a social network's card validator) and
  confirm title, description and image (SC-006).
