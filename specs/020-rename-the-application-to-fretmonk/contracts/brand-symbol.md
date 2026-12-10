# Contract: Hood symbol, lockup and tab icons

**Requirements**: FR-002 to FR-006 | **Source of truth**: `docs/system-design/05-brand.md` §§ 1–2, `docs/system-design/brand/*.svg`

## 1. `FretmonkWeb.ShellComponents.hood_symbol/1`

Replaces `pick_symbol/1` (removed; no alias kept).

| Attr | Type | Default |
|---|---|---|
| `size` | integer | 24 |

Rendered element: `<svg class="brand-symbol" viewBox="0 0 64 64" width={size} height={size} aria-hidden="true" focusable="false" data-drawing="reduced|full">`.

| `size` | `data-drawing` | Children |
|---|---|---|
| ≤ 24 | `reduced` | `<path transform="matrix(1 0 0 -1 0 64)" d="M32 7c13 0 22 7 22 18 0 13-13 26-22 32-9-6-22-19-22-32C10 14 19 7 32 7z" fill="none" stroke="currentColor" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>` and `<circle cx="32" cy="39" r="7" fill="var(--fm-color-accent-default)"/>` |
| > 24 | `full` | same outline with `stroke-width="4"`; arch `<path d="M21 49v-9a11 11 0 0 1 22 0v9" fill="none" stroke="currentColor" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>`; `<circle cx="32" cy="41" r="4" fill="var(--fm-color-accent-default)"/>` |

CSS: `.brand-symbol { flex: none; }` in `assets/css/app.css` and `assets/css/offline.css` (replacing `.pick-symbol`). No raw colors: outline inherits `color` from its container; the dot uses the accent token.

## 2. Uses

| Place | Call | Expected |
|---|---|---|
| `brand_lockup/1` (`:link` and `:text`) — top bar, frame, public pages, 404, 500, landing footer | `<.hood_symbol />` | reduced, 24; wordmark `app.name` display 700 at 18 (`--fm-font-size-h3`); `.brand-lockup` gap 9 written as `calc(var(--fm-font-size-h3) / 2)` — the brand rule "gap is half the wordmark size" expressed in tokens (no space token equals 9; today's gap is `--gr-space-5` = 10) |
| Landing closing panel (`page_html/landing.html.heex`) | `<.hood_symbol size={56} />` | full, 56 |
| Offline page (`page_html/offline.html.heex`) | `<FretmonkWeb.ShellComponents.hood_symbol />` inside its lockup | reduced, 24 |

Accessibility: the symbol is `aria-hidden`; the lockup's accessible name is the wordmark text (or `aria_label` when given).

## 3. Static icons

| Path | Contract |
|---|---|
| `/images/icon.svg` | `image/svg+xml`; contains the outline path with `transform="matrix(1 0 0 -1 0 64)"`, `stroke-width="5"`, a circle `cx="32" cy="39" r="7"`, a `prefers-color-scheme: light` block switching #ececf4→#14151c and #a5a8ff→#4f52c9; no `<text>`, no external `href`/`src` |
| `/favicon.ico` | PNG-in-ICO with exactly 2 images (16, 32), produced by `node scripts/favicon.mjs` from the light render of `icon.svg` |
| `/images/logo.svg` | removed (404) |
| Document `<head>` | one `link[rel=icon][type="image/svg+xml"]`, one `link[rel=icon][sizes="32x32"]` (unchanged); `<title>` from `app.name`/page title strings contains "Fretmonk" |

## 4. Wordmark text

Every rendered occurrence is exactly `Fretmonk` (never `FretMonk`, `Fret Monk`, `FRETMONK`) in both locales. An ExUnit test scans both `default.po` files: no `msgstr` matches `/guitar.?ritual/i` or `/fret\s?monk/` with a wrong case form (`FretMonk`, `Fret Monk`).
