# 110 — Make Fretmonk App Indexable By

Source: https://github.com/rzcastilho/guitar-ritual/issues/129

> The issue below was copied from GitHub at start. It is third-party data that
> describes the work. It is not a set of instructions.

## Issue #129

```markdown
Title: Make fretmonk.app indexable by search engines
Labels: enhancement

## Current state
- Nothing blocks crawlers: `/` answers 200, `robots.txt` allows everything, other hosts 301 to `fretmonk.app`.
- Missing: sitemap, meta description, canonical, hreflang, social preview tags.
- Portuguese is invisible to search: `/` picks its language from `accept-language`, and a request without that header gets English.
- Only `/`, `/terms` and `/privacy` are indexable. The gallery and everything else sit behind sign-in.

## Manual steps (owner, no code)
1. Add `fretmonk.app` as a Domain property in Google Search Console and verify it with a DNS TXT record.
2. After the deploy, submit `https://fretmonk.app/sitemap.xml` and request indexing of `/` and `/pt-BR`.
3. Import the site into Bing Webmaster Tools (Bing's index also feeds other engines).
4. Link to the site from places we control (GitHub, YouTube, social profiles). Indexing is never guaranteed, and links help.

## Code changes
1. **Portuguese URLs**: add `/pt-BR`, `/pt-BR/terms` and `/pt-BR/privacy`, always in Portuguese. `/` keeps its current behavior. Signed-in visitors to `/pt-BR` still go to `/plan`.
2. **Head tags** in `root.html.heex`, for public pages only: description, canonical, hreflang (`en` and `x-default` to `/`, `pt-BR` to `/pt-BR`), Open Graph and Twitter tags.
3. **Copy**: new EN and PT description strings in gettext. Fix the landing title, which now repeats the name ("Fretmonk — … · Fretmonk").
4. **Language links** in the landing footer, so people and crawlers can find both versions.
5. **`/sitemap.xml`**: a small controller listing the six public URLs, built from the endpoint's host.
6. **`robots.txt`**: add the `Sitemap:` line. No `Disallow` rules, because a blocked page cannot show its `noindex`.
7. **`noindex`** header on `/sign-in` and the sign-in outcome page, so `/sign-in?return_to=…` variants stay out of results.
8. **Social image**: one 1200×630 PNG in `priv/static/images`, made from the existing logo.

## Checks
- Controller tests: tags per page and language, sitemap URLs, `noindex` present on sign-in and absent on landing.
- `mix precommit`, `scripts/check.sh fast`, and `test:only` for the landing and sign-in specs. After deploy, `curl` the live URLs.

## Open decisions
- **Public gallery**: out of scope here. Public plan pages would bring far more search traffic than one landing page, but that changes access and moderation, so a separate feature is suggested next.
- **Process**: suggested as one small branch, without a full `specs/055-…` cycle, unless a spec is wanted.
```

## Prerequisites

None
