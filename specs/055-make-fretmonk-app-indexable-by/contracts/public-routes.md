# Contract: public page routes and language

Router: `lib/fretmonk_web/router.ex`. Controller: `FretmonkWeb.PageController`.

| Method + path | Pipelines | Action | Response language | Signed in |
|---|---|---|---|---|
| `GET /` | `:browser`, `:redirect_if_authenticated` | `:landing` | unchanged (account, else `accept-language`, default English) | 302 → `/plan` (unchanged) |
| `GET /terms` | `:browser` | `:terms` | unchanged | page shown (unchanged) |
| `GET /privacy` | `:browser` | `:privacy` | unchanged | page shown (unchanged) |
| `GET /pt-BR` | `:browser`, `:pt_br_page`, `:redirect_if_authenticated` | `:landing` | always `pt-BR` | 302 → `/plan` |
| `GET /pt-BR/terms` | `:browser`, `:pt_br_page` | `:terms` | always `pt-BR` | page shown in `pt-BR`; session/account language untouched |
| `GET /pt-BR/privacy` | `:browser`, `:pt_br_page` | `:privacy` | always `pt-BR` | as above |
| `GET /pt-br`, `/pt`, `/en` | — | — | — | 404 page (no route) |

`:pt_br_page` = `plug FretmonkWeb.Plugs.PageLanguage, "pt-BR"`: sets the response language with
`FretmonkWeb.Plugs.Locale.put_locale/2` and assigns `:page_language`; never writes the session.

`/?return_to=…` and `/pt-BR?return_to=…` both redirect to `/sign-in` (with the sanitized
`return_to`, or without it when unsafe), as today.

## Rendered document on the six pages

- `<html lang>`: `pt-BR` on `/pt-BR*`; the selected language elsewhere (unchanged `html_lang/0`).
- `<title>`: landing = catalog title only (`Fretmonk — your guitar practice, one block at a time` /
  `Fretmonk — seu estudo de guitarra, um bloco por vez`); terms/privacy = `<title> · Fretmonk`.
- Head tags: `contracts/head-tags.md`.
- No `X-Robots-Tag` header and no `<meta name="robots">`.

## Internal links on Portuguese pages

| Element | On English pages | On `/pt-BR*` |
|---|---|---|
| Landing top-bar lockup (`Layouts.landing`) | `/` | `/pt-BR` |
| Landing footer lockup `#landing-footer-lockup` | `/` | `/pt-BR` |
| Footer terms / privacy links | `/terms`, `/privacy` | `/pt-BR/terms`, `/pt-BR/privacy` |
| Terms / privacy back link `#back-link` | `/` | `/pt-BR` |
| Sign-in links (`#landing-sign-in`, `#landing-start-free`, `#landing-hero-cta`, …) | `/sign-in` | `/sign-in` |

## Footer language links (`Layouts.landing`, inside `.landing-footer-links`)

| id | href | `lang` | `hreflang` | label (catalog) | `aria-current="page"` when |
|---|---|---|---|---|---|
| `landing-language-en` | `/` | `en-US` | `en` | `language_link.en` → "English" | rendered language is `en-US` |
| `landing-language-pt-br` | `/pt-BR` | `pt-BR` | `pt-BR` | `language_link.pt_br` → "Português (Brasil)" | rendered language is `pt-BR` |

Same class and tokens as the existing footer links (no new component variant), keyboard-operable,
visible focus, at least 44×44 points, no horizontal overflow from 320 to 1920 points wide.

## Sign-in pages (noindex)

| Method + path | Header added |
|---|---|
| `GET /sign-in` (any query: `return_to`, `outcome`, `deleted`) | `x-robots-tag: noindex` |
| `GET /auth/google/callback` (every outcome) | `x-robots-tag: noindex` |
| `GET /offline` | `x-robots-tag: noindex` (already, unchanged) |
