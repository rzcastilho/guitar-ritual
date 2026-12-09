# Contract: Static assets — fonts, licenses and tab icon

**Feature**: `010-foundations-and-shell` | Data: [data-model.md](../data-model.md) § 3–4 |
Decisions: [research.md](../research.md) R-03, R-04, R-13

All assets are served by `Plug.Static` from the application's own origin under the existing
`static_paths/0` entries (`fonts`, `images`, `favicon.ico`); in production they are digested by
`mix phx.digest` and `url()` references in `app.css` are rewritten to digested names.

## 1. Font files

```text
priv/static/fonts/
├── SOURCES.md                                   # package@version, file, SHA-256, license for each file
├── inter/
│   ├── OFL.txt
│   ├── inter-latin-wght-normal.woff2            # @fontsource-variable/inter@5.3.1
│   └── inter-latin-ext-wght-normal.woff2
├── space-grotesk/
│   ├── OFL.txt
│   ├── space-grotesk-latin-wght-normal.woff2    # @fontsource-variable/space-grotesk@5.3.1
│   └── space-grotesk-latin-ext-wght-normal.woff2
├── jetbrains-mono/
│   ├── OFL.txt
│   ├── jetbrains-mono-latin-wght-normal.woff2   # @fontsource-variable/jetbrains-mono@5.3.1
│   └── jetbrains-mono-latin-ext-wght-normal.woff2
└── noto-music/
    ├── OFL.txt
    └── noto-music-music-400-normal.woff2        # @fontsource/noto-music@5.3.2 (♭ ♯ supplement)
```

HTTP: `GET /fonts/<dir>/<file>.woff2` → 200, `content-type: font/woff2`; `GET
/fonts/<dir>/OFL.txt` → 200, `text/plain`. No request to any other origin is needed to render any
page.

## 2. `@font-face` declarations (`assets/css/fonts.css`)

| `font-family` | `src` | `font-weight` | `unicode-range` |
|---|---|---|---|
| `'Space Grotesk'` | space-grotesk latin | `500 700` | Fontsource `latin` range (U+0000-00FF, U+0131, U+0152-0153, …) |
| `'Space Grotesk'` | space-grotesk latin-ext | `500 700` | Fontsource `latin-ext` range |
| `'Space Grotesk'` | noto-music music | `500 700` | `U+266D, U+266F` |
| `Inter` | inter latin / latin-ext | `400 600` | latin / latin-ext ranges |
| `Inter` | noto-music music | `400 600` | `U+266D, U+266F` |
| `'JetBrains Mono'` | jetbrains-mono latin / latin-ext | `400 500` | latin / latin-ext ranges |
| `'JetBrains Mono'` | noto-music music | `400 500` | `U+266D, U+266F` |

Every rule: `font-style: normal; font-display: swap;` `src: url(/fonts/…) format("woff2")`.
The Noto Music supplement faces declare the same weight range as their family, so the browser
treats the single 400 face as covering every served weight and never synthesizes a faux bold ♭/♯.

Family names match the token stacks exactly, so `var(--gr-font-family-display)` =
`'Space Grotesk', sans-serif` etc. falls back to the generic family when a file fails.

## 3. Verification hooks (Playwright `fonts.spec.ts`)

1. **Same origin only**: `page.route("**/*")` aborts every request whose origin differs from the
   app's; on each of the five screens `document.fonts.check('600 16px "Space Grotesk"')`,
   `('400 16px Inter')`, `('400 16px "JetBrains Mono"')` are true after `document.fonts.ready`,
   and no font response came from another origin.
2. **Diacritics and ♭/♯ in-family**: a probe element renders `"Exercício ação Técnica ♭3 F♯"` with
   `font-family: "<Family>", monospace` and again with `"<Family>", serif`; the two widths are
   equal (no generic fallback glyph used) for each family.
3. **Fallback**: with `/fonts/**` aborted, text is visible, and the computed `font-family` of
   `h1`, `body` and a mono element equals the token stacks.
4. **Families in use**: computed `font-family` of `h1` starts with `"Space Grotesk"`, of a body
   paragraph with `Inter`, of a `.gr-numeral` element with `"Space Grotesk"` and
   `font-variant-numeric` contains `tabular-nums`; a mono element starts with `"JetBrains Mono"`.

ExUnit `static_fonts_test.exs`: every `url(...)` in `fonts.css` resolves to an existing file under
`priv/static`; each family directory has `OFL.txt`; `SOURCES.md` lists every `.woff2` with a
SHA-256 equal to the file's.

## 4. Tab icon

| Path | Content |
|---|---|
| `priv/static/images/icon.svg` | Reduced pick (data-model § 4), 64 view box, outline `#ececf4` / dot `#a5a8ff` (dark token values); inside the SVG `<style>`: `@media (prefers-color-scheme: light)` → outline `#14151c` / dot `#4f52c9` (light token values). No text, no external references. |
| `priv/static/favicon.ico` | Replaces the Phoenix default: PNG-in-ICO with 16×16 and 32×32 images rendered from `icon.svg` in its light-scheme colors. |

Linked from every document head ([ui-shell.md](./ui-shell.md) § 1). `GET /images/icon.svg` → 200
`image/svg+xml`; `GET /favicon.ico` → 200. ExUnit asserts the SVG contains the outline path from
05 § 2 and a circle at (32, 28) r 6.
