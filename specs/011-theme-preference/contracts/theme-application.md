# Contract: How a document gets its theme

**Feature**: `011-theme-preference` | Decisions: [research.md](../research.md) R-02, R-03, R-06, R-07

## 1. `<html>` attributes

Rendered by `root.html.heex` through `GuitarRitualWeb.Layouts.theme_attrs/1`, and statically by the
error and offline pages.

| Attribute | Values | Meaning |
|---|---|---|
| `data-theme` | `dark`, `light`, or absent | Explicit theme. Absent = follow `prefers-color-scheme` (dark when no signal). Read by `tokens.css` only. |
| `data-theme-preference` | `system`, `dark`, `light`, or absent | The signed-in user's selection (stored, or the visit override). Absent on pages without a signed-in user. Read by `theme.ts`. |
| `data-theme-unsaved` | present / absent | The selection came from the visit override, i.e. it is not stored yet. |
| `data-theme-switching` | present / absent | Set by `theme.ts` for two animation frames around a switch; disables transitions. Never server-rendered. |

### Rendering rules

| Document | `data-theme` | `data-theme-preference` |
|---|---|---|
| Any page with `current_scope` (LiveViews, terms, privacy) — preference `dark` | `dark` | `dark` |
| … preference `light` | `light` | `light` |
| … preference `system` or missing | absent | `system` |
| Sign-in (`/`), terms, privacy, landing — signed out | absent | absent |
| `404.html`, `500.html` (`ErrorHTML`) | absent | absent |
| `/offline` (also cached by the service worker) | absent | absent |
| Simulated Google consent page, auth outcome popup | absent | absent |

A valid visit override (data-model § 3) replaces the stored preference in the first three rows and
adds `data-theme-unsaved`; the response deletes the cookie.

## 2. Stylesheet guarantees

- `assets/css/tokens.css` stays a byte-identical copy of `docs/system-design/tokens.css` (existing
  drift test). Dark on `:root`; light on `:root[data-theme="light"]` and on
  `:root:not([data-theme])` under `prefers-color-scheme: light`.
- `app.css` adds exactly one theme-related rule: transitions off under `:root[data-theme-switching]`
  for every element and pseudo-element. No other selector in `app.css` mentions `data-theme`
  (components never branch on the theme — lint test).
- `assets/css/media-scope.css` (new): `.gr-media` re-points text tokens to the dark values for
  content drawn on `bg.media`; values must equal the dark `:root` values (test).
- `offline.html.heex` inline style: dark values on `:root`, light values in
  `@media (prefers-color-scheme: light) { :root { … } }`; both must equal `tokens.css` (test).

## 3. Client behavior (`assets/js/theme.ts`)

| Export | Behavior |
|---|---|
| `initTheme()` | Called once from `app.ts` on every page. Installs the `prefers-color-scheme` `change` listener that wraps the system switch in `data-theme-switching`, and the link-click / `phx:page-loading-stop` handling of the visit cookie. |
| `applyPreference(pref)` | Synchronously sets `data-theme` (`dark`/`light`, or removes it for `system`) and `data-theme-preference` inside a `data-theme-switching` window. Never reloads. |
| `ThemeControl` (hook) | See [ui-theme-control.md](./ui-theme-control.md). |

## 4. Guarantees (tested)

| Guarantee | Requirement | Verified by |
|---|---|---|
| First painted frame is already in the applying theme | FR-009, SC-004 | ExUnit on rendered attributes; Playwright with `app.js` held back, background read at first paint, across loads and Plan ↔ Practice navigation |
| Follow-system reacts without reload | FR-006 | Playwright `emulateMedia({colorScheme})` both ways, no navigation event |
| Explicit theme ignores system | FR-007 | Playwright |
| No animated color on switch | FR-005, edge case | Playwright `document.getAnimations()` empty after user and system switches |
| Only color differs between themes | FR-010, SC-001 | Playwright bounding-box comparison on every screen at 320 and 1440 |
| Signed-out / error / offline pages follow system | FR-008 | ExUnit (no attribute) + Playwright with both color schemes |
| Signed-in terms/privacy use preference | FR-008, US3-3 | ExUnit + Playwright |
