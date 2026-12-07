# Contract: HTTP routes (001-skeleton)

Every address the product serves in this slice. Applies to a production-mode build. "Encrypted" means the request arrived over HTTPS (directly, or via a proxy when `TRUST_FORWARDED_PROTO=true` and `X-Forwarded-Proto: https`).

## Transport rules (all routes, FR-006)

| Request | Response |
|---|---|
| `GET`/`HEAD` any path over plain HTTP | `301 Moved Permanently`, `location: https://<PHX_HOST><same path>[?same query]`, no body content of the page |
| other methods over plain HTTP | `307` to the same HTTPS location (method preserved) — no such routes exist in this slice |
| any request over HTTPS | normal response **plus** `strict-transport-security: max-age=31536000` |

Static assets (`/assets/*`, `/sw.js`, `/favicon.ico`, `/robots.txt`) follow the same rules (the redirect plug runs before static serving).

## Route table

| Method & path | Auth | Rendering | Success status | Content | Page title key |
|---|---|---|---|---|---|
| `GET /` | none | controller (HTML) | 200 | Sign-in screen: heading, introduction, terms link, privacy link. **No** sign-in button or other control. | `page_title.sign_in` |
| `GET /terms` | none | controller (HTML) | 200 | Title, provisional notice, body, link back to `/` | `page_title.terms` |
| `GET /privacy` | none | controller (HTML) | 200 | Title, provisional notice, body, link back to `/` | `page_title.privacy` |
| `GET /plan` | none (this slice) | LiveView in frame | 200 | Frame + Plan placeholder | `page_title.plan` |
| `GET /practice` | none (this slice) | LiveView in frame | 200 | Frame + Practice placeholder | `page_title.practice` |
| `GET /exercises` | none (this slice) | LiveView in frame | 200 | Frame + Exercises placeholder | `page_title.exercises` |
| `GET /offline` | none | controller (HTML, self-contained, no JS) | 200 | Offline notice + "try again" link (`href=""`); header `x-robots-tag: noindex` | `page_title.offline` |
| `GET /health` | none | controller (text) | 200 / 503 | see [observability.md](./observability.md) | — |
| `GET /sw.js` | none | static | 200 | Service worker; `cache-control: no-cache`; `content-type: text/javascript` | — |
| `GET /live/websocket` | none | LiveView socket | 101 | LiveView transport (`check_origin` = `//PHX_HOST`) | — |
| any other path | none | `ErrorHTML` | **404** | Not-found screen: heading, message, link to `/` | `page_title.not_found` |
| unhandled server error on any HTML route | — | `ErrorHTML` | **500** | Generic message "something went wrong, try again", link to `/`, no error code | `page_title.server_error` |

The sign-in screen does **not** link to the frame (spec clarification); 002-google-sign-in will place `/plan`, `/practice`, `/exercises` behind sign-in.

## Common HTML response properties

- `<html lang="pt-BR">`; `<title>` = `<page title> · <app.name>` from the catalog, distinct per screen.
- `content-type: text/html; charset=utf-8`; Phoenix secure browser headers (`x-frame-options: SAMEORIGIN`, `x-content-type-options: nosniff`, `referrer-policy: strict-origin-when-cross-origin`, …).
- Session cookie `secure`, `http_only`, `same_site: Lax` in production. The cookie carries no user data in this slice.
