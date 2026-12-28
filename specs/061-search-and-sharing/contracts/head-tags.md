# Contract: head tags of plan pages and the gallery list

Extends spec 055's `contracts/head-tags.md` (same tag set, same renderer `Layouts.seo_head/1` in
`root.html.heex`, same `og:image`). `<origin>` = `FretmonkWeb.Endpoint.url()`
(`http://localhost:4002` in ExUnit). `{x}` = value from `../data-model.md`.

## 1. Readable plan page (team or community)

```html
<title>{plan title} · Fretmonk</title>                       <!-- "Fretmonk" alone when blank -->
<meta name="description" content="{short description}">     <!-- data-model § 3, <= 160 chars -->
<link rel="canonical" href="{preferred url}">               <!-- data-model § 5 -->
<link rel="alternate" hreflang="en" href="<origin>/gallery/plans/{key}">        <!-- bilingual team only -->
<link rel="alternate" hreflang="pt-BR" href="<origin>/pt-BR/gallery/plans/{key}"> <!-- bilingual team only -->
<link rel="alternate" hreflang="x-default" href="<origin>/gallery/plans/{key}"> <!-- bilingual team only -->
<meta property="og:type" content="website">
<meta property="og:site_name" content="Fretmonk">
<meta property="og:title" content="{plan title} · Fretmonk">
<meta property="og:description" content="{level} · {load}">  <!-- data-model § 4 -->
<meta property="og:url" content="{preferred url}">
<meta property="og:image" content="<origin>/images/og-image.png">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:image:alt" content="{meta.preview_image.alt}">
<meta property="og:locale" content="{en_US | pt_BR}">          <!-- team only -->
<meta property="og:locale:alternate" content="{the other}">   <!-- bilingual team only -->
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="{plan title} · Fretmonk">
<meta name="twitter:description" content="{level} · {load}">
<meta name="twitter:image" content="<origin>/images/og-image.png">
```

### Expected values (ExUnit; plan `k` with pt + en text, plan `p` with pt only, publication `u`)

| Request | `<html lang>` | canonical / og:url | alternates | og:locale / alternate |
|---|---|---|---|---|
| `GET /gallery/plans/k` (no `accept-language`, visitor) | `en-US` | `<origin>/gallery/plans/k` | en, pt-BR, x-default | `en_US` / `pt_BR` |
| `GET /gallery/plans/k` (`accept-language: pt-BR`, visitor) | `pt-BR` | `<origin>/pt-BR/gallery/plans/k` | en, pt-BR, x-default | `pt_BR` / `en_US` |
| `GET /gallery/plans/k` (signed in, account `pt-BR`) | `pt-BR` | `<origin>/pt-BR/gallery/plans/k` | same | `pt_BR` / `en_US` |
| `GET /pt-BR/gallery/plans/k` (visitor, any `accept-language`) | `pt-BR` | `<origin>/pt-BR/gallery/plans/k` | same | `pt_BR` / `en_US` |
| `GET /pt-BR/gallery/plans/k` (signed in, account `en-US`) | `pt-BR` | `<origin>/pt-BR/gallery/plans/k` | same | `pt_BR` / `en_US`; account `locale` still `en-US` afterwards |
| `GET /gallery/plans/p` (no `accept-language`) | `en-US` | `<origin>/pt-BR/gallery/plans/p` | none | `pt_BR` / none |
| `GET /pt-BR/gallery/plans/p` | `pt-BR` | `<origin>/pt-BR/gallery/plans/p` | none | `pt_BR` / none |
| `GET /gallery/publications/u` (reach `:public`) | as today | `<origin>/gallery/publications/u` | none | none / none |
| `GET /gallery/plans/k?level=beginner&q=x&return_to=/gallery` | as without query | without query | without query | same |

Rules checked by tests:

- exactly one `<title>`, one `link[rel=canonical]`, one of each `meta` present above; 0 or 3
  `link[rel=alternate][hreflang]`;
- no URL contains a query string or fragment, nor the request host when it differs from the
  endpoint's;
- the head of one address in one language is byte-identical for a visitor, a Free user and a Pro
  user (the `csrf-token` meta and the body excluded);
- `og:description`/`twitter:description` contain no author name, no topic and no description text;
- a title `<b>x</b> "q" & 'a' >` and a description `<script>alert(1)</script>` appear only as
  escaped text: `LazyHTML` finds no `head b`, no extra `head script`, and the attribute values equal
  the raw strings.

## 2. Plan addresses that are not a readable plan

Applies to: unknown or malformed key/id, unlisted team plan, withdrawn or erased publication,
`reach: :signed_in` publication without a session, the 429 answer of `PublicPlanGate`, any exercise
address (readable or not), and `/pt-BR/gallery/publications/:id` (router 404).

- No `meta[name=description]`, no `link[rel=canonical]`, no `link[rel=alternate]`, no `og:*`, no
  `twitter:*`.
- `<title>` is today's generic one (`page_title.gallery_plan` · Fretmonk) or, for the 429 page,
  today's; it never contains the plan title.
- The body contains none of the plan's title, description, level, study days, weekly minutes or
  author name (unchanged spec 059 behavior, re-asserted).
- Response header `x-robots-tag: noindex` on unavailable (404), sign-in required and 429 (unchanged
  gate).

## 3. Gallery list `/gallery` (any query)

| Tag | Value |
|---|---|
| `<title>`, `og:title`, `twitter:title` | `page_title.gallery` · Fretmonk |
| `meta[name=description]`, `og:description`, `twitter:description` | `meta.description.gallery` |
| canonical, `og:url` | `<origin>/gallery` (also for `?level=…&topic=…&source=…&q=…&limit=…`) |
| `hreflang` alternates, `og:locale` | none |
| image tags | spec 055's |

No plan title from the list appears in any head tag. No `meta[name=robots]` on any variant.

This supersedes, for `/gallery` only, spec 055's rule "none of these tags on … `/gallery`"; the
other pages named there (`/sign-in`, callback, `/offline`, 404, `/plan`) keep it.

## 4. Catalog texts (`priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po`)

| msgid | en | pt_BR |
|---|---|---|
| `meta.description.gallery` | Free ready-made guitar practice plans by level and topic: open a week of timed exercises and practice today. | Planos prontos e gratuitos de estudo de guitarra por nível e tema: abra uma semana de exercícios com tempo e estude hoje. |
| `meta.description.plan_fallback` | %{level} guitar practice plan: %{load}. | Plano de estudo de guitarra %{level}: %{load}. |
| `gallery.share.label` | Share | Compartilhar |
| `gallery.share.copied` | Link copied | Link copiado |
| `gallery.share.failed` | Couldn't copy the link | Não foi possível copiar o link |

The pt_BR fallback uses the level label as written by `Fretmonk.Gallery.Level.label/1`; casing is
settled in the catalog, not in code.
