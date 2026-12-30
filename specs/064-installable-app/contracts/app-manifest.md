# Contract: installation information (manifest, icons, head tags)

## `GET /manifest.webmanifest`

- Pipeline: no session, no CSRF, no authentication (like `/robots.txt`); sets no cookie.
- `200`, `content-type: application/manifest+json; charset=utf-8`,
  `cache-control: no-cache` (so a changed icon or color reaches installed copies on next open).
- Body (colors are the token values, shown here symbolically):

```json
{
  "id": "/",
  "name": "Fretmonk",
  "short_name": "Fretmonk",
  "start_url": "/practice",
  "scope": "/",
  "display": "standalone",
  "background_color": "<tokens.json color.bg.page>",
  "theme_color": "<tokens.json color.bg.page>",
  "icons": [
    {"src": "/images/app/icon-192.png", "sizes": "192x192", "type": "image/png", "purpose": "any"},
    {"src": "/images/app/icon-512.png", "sizes": "512x512", "type": "image/png", "purpose": "any"},
    {"src": "/images/app/icon-maskable-512.png", "sizes": "512x512", "type": "image/png", "purpose": "maskable"}
  ]
}
```

- MUST NOT contain `orientation`, `related_applications`, `shortcuts`, `share_target` or any
  translatable text.

## Icons

`GET /images/app/{icon-192,icon-512,icon-maskable-512,apple-touch-icon-180}.png` -> `200`
`image/png`, pixel size equal to the file name. Served by `Plug.Static` (already under `images`).

## Head tags on every page (`root.html.heex`)

```html
<link rel="manifest" href="/manifest.webmanifest" />
<link rel="apple-touch-icon" href="/images/app/apple-touch-icon-180.png" />
<meta name="apple-mobile-web-app-title" content="Fretmonk" />
<!-- dark or light preference: -->
<meta name="theme-color" content="<color.bg.page of that theme>"
      data-theme-color-dark="<dark>" data-theme-color-light="<light>" />
<!-- system preference or visitor: -->
<meta name="theme-color" media="(prefers-color-scheme: dark)" content="<dark>"
      data-theme-color-dark="<dark>" data-theme-color-light="<light>" />
<meta name="theme-color" media="(prefers-color-scheme: light)" content="<light>" />
```

The existing `icon.svg` and `favicon.ico` links stay.

## Client rewrite (`assets/js/theme.ts`)

`applyPreference(pref)` replaces the `theme-color` tags with the shape above for `pref`, using the
`data-theme-color-*` values of the first tag. No hex literal in TypeScript.

## Launch

- Signed in: `/practice` renders today's practice.
- Signed out: `/practice` -> `302 /sign-in?return_to=%2Fpractice` -> after sign-in `/practice`.
  Default destination for other sign-ins stays `/plan`.
