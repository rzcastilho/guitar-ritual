# Contract: head tags of the six public pages

Rendered by `Layouts.seo_head/1` from `root.html.heex` when `@seo` is set (only by
`PageController` for `:landing`, `:terms`, `:privacy`). `<origin>` = `FretmonkWeb.Endpoint.url()`
(`https://fretmonk.app` in production, `http://localhost:4002` in ExUnit). `{x}` = value from
`data-model.md` § 2.

```html
<meta name="description" content="{description}">
<link rel="canonical" href="{canonical}">
<link rel="alternate" hreflang="en" href="{english_url}">
<link rel="alternate" hreflang="pt-BR" href="{portuguese_url}">
<link rel="alternate" hreflang="x-default" href="{english_url}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="Fretmonk">
<meta property="og:title" content="{title}">
<meta property="og:description" content="{description}">
<meta property="og:url" content="{canonical}">
<meta property="og:image" content="<origin>/images/og-image.png">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:image:alt" content="{image_alt}">
<meta property="og:locale" content="{en_US | pt_BR}">
<meta property="og:locale:alternate" content="{the other}">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="{title}">
<meta name="twitter:description" content="{description}">
<meta name="twitter:image" content="<origin>/images/og-image.png">
```

## Expected values per address (ExUnit origin `http://localhost:4002`)

| Address | canonical / og:url | english_url | portuguese_url | lang / og:locale (no `accept-language`) |
|---|---|---|---|---|
| `/` | `<origin>/` | `<origin>/` | `<origin>/pt-BR` | `en-US` / `en_US` |
| `/terms` | `<origin>/terms` | `<origin>/terms` | `<origin>/pt-BR/terms` | `en-US` / `en_US` |
| `/privacy` | `<origin>/privacy` | `<origin>/privacy` | `<origin>/pt-BR/privacy` | `en-US` / `en_US` |
| `/pt-BR` | `<origin>/pt-BR` | `<origin>/` | `<origin>/pt-BR` | `pt-BR` / `pt_BR` |
| `/pt-BR/terms` | `<origin>/pt-BR/terms` | `<origin>/terms` | `<origin>/pt-BR/terms` | `pt-BR` / `pt_BR` |
| `/pt-BR/privacy` | `<origin>/pt-BR/privacy` | `<origin>/privacy` | `<origin>/pt-BR/privacy` | `pt-BR` / `pt_BR` |

Rules checked by tests:

- exactly one `link[rel=canonical]`, exactly three `link[rel=alternate][hreflang]`, exactly one of
  each `meta` above;
- a query string on the request (`/?utm_source=x`, `/terms?a=1`) does not appear in any URL;
- `/` requested with `accept-language: pt-BR` renders Portuguese text and `og:locale` `pt_BR`, but
  keeps canonical `<origin>/` (the address's own URL);
- none of these tags (and no `meta[name=description]`) on `/sign-in`, `/auth/google/callback`,
  `/offline`, the 404 page, or a signed-in LiveView page such as `/plan` or `/gallery`.

## Catalog texts (`priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po`)

| msgid | en | pt_BR |
|---|---|---|
| `meta.description.landing` | Plan your guitar practice in timed blocks, with a metronome, tuner, tablature and video loops. Free. | Planeje seu estudo de guitarra em blocos com tempo, metrônomo, afinador, tablatura e trechos de vídeo. Grátis. |
| `meta.description.terms` | Terms of use of Fretmonk, the free guitar practice planner: what the service offers and the rules for using it. | Termos de uso do Fretmonk, o planejador gratuito de estudo de guitarra: o que o serviço oferece e as regras de uso. |
| `meta.description.privacy` | How Fretmonk handles your data: only your Google name, email and photo, and microphone audio never leaves your device. | Como o Fretmonk trata seus dados: só nome, email e foto do Google, e o áudio do microfone nunca sai do seu aparelho. |
| `meta.preview_image.alt` | Fretmonk logo and name on a dark background | Logotipo e nome do Fretmonk sobre fundo escuro |
| `language_link.en` | English | English |
| `language_link.pt_br` | Português (Brasil) | Português (Brasil) |

Each description is 50–160 characters (unit test). Wording may be polished in implementation as
long as it stays accurate to the product (Principle IV: no claim about data beyond the privacy
page) and within the length bounds.
