# Contract: App shell, navigation, account menu and page header

**Feature**: `010-foundations-and-shell` | Data: [data-model.md](../data-model.md) § 4–6 |
Decisions: [research.md](../research.md) R-06, R-07, R-08, R-12

The DOM ids, roles and ARIA below are the stable interface that ExUnit (`LiveViewTest` /
`rendered_to_string`) and Playwright tests select on. Class names are listed only where styling
depends on them. Every visible string comes from the Gettext catalog (§ 6).

## 1. Document root (every page)

| Element | Contract |
|---|---|
| `<html>` | `lang` from Gettext locale (unchanged) and `data-theme="dark"` — on `root.html.heex`, `error_html/404.html.heex`, `error_html/500.html.heex`, `page_html/offline.html.heex`. |
| `<head>` | `<link rel="icon" type="image/svg+xml" href="/images/icon.svg">` (digested path) and `<link rel="icon" sizes="32x32" href="/favicon.ico">`; `<link rel="preload" as="font" type="font/woff2" crossorigin>` for the Inter and Space Grotesk `latin` files (root layout only). |
| `<body>` | Background `--gr-color-bg-page`, full window height; text `--gr-color-text-primary`, body family. |
| `a.skip-link[href="#main"]` | Unchanged; first focusable element on every page. |

## 2. Top bar

Rendered by `Layouts.frame/1` (signed in) and `Layouts.public/1` (sign-in, terms, privacy) and
duplicated statically in the two error templates.

```html
<header id="top-bar" class="top-bar">
  <div class="gr-container top-bar-inner">
    <!-- 2.1 brand lockup -->
    <!-- 2.2 main navigation   (frame only) -->
    <!-- 2.3 account menu      (frame only) -->
  </div>
</header>
```

- Full-width header with a 1-point `--gr-color-border-subtle` bottom line and no background of its
  own; inner container ≤ 1360 wide, centered, side padding 32 (16 at ≤ 480 wide), vertical padding
  14, items centered, wrapping with row gap 12 and column gap 32. Order in DOM = visual order:
  brand, navigation, account menu. Never horizontally scrolls; nothing is hidden or collapsed.

### 2.1 Brand lockup — `ShellComponents.brand_lockup/1`

| Attr | Values |
|---|---|
| `mode` | `:link` (default in frame) or `:text` (public layout, error pages) |

`:link` output:

```html
<a id="brand-lockup" class="brand-lockup" href="/plan">
  <svg class="pick-symbol" viewBox="0 0 64 64" width="24" height="24" aria-hidden="true" focusable="false">…</svg>
  <span class="brand-wordmark">Guitar Ritual</span>
</a>
```

`:text` output: identical children inside `<span id="brand-lockup" class="brand-lockup">` — no
`href`, no `tabindex`. The accessible name of the link is the wordmark text only. On the plan
page itself the lockup is still a link to `/plan`.

### 2.2 Main navigation — `ShellComponents.main_nav/1`

| Attr | Values |
|---|---|
| `current` | `:plan`, `:practice`, `:exercises` or `nil` (from `FrameHooks` / `Navigation.for_live_view/1`) |

```html
<nav id="main-nav" aria-label="Main">           <!-- menu.label -->
  <ul class="main-nav-list">
    <li><a id="nav-plan"      class="nav-item" href="/plan"      aria-current="page">Plan</a></li>
    <li><a id="nav-practice"  class="nav-item" href="/practice">Practice</a></li>
    <li><a id="nav-exercises" class="nav-item" href="/exercises">Exercises</a></li>
  </ul>
</nav>
```

- Items are `<.link navigate=…>`; ids are `nav-<destination id>`.
- Exactly one item has `aria-current="page"` and class `nav-item-current` on each signed-in page;
  `ExerciseEditorLive` marks `nav-exercises`.
- Item: padding 12 × 14, `radius.sm`, weight 500, `text.secondary`, no underline; current:
  `bg.nav-active`, `text.on-selected`, weight 600; hover on non-current: transparent → `bg.raised`.
- Gallery and Progress are absent.

### 2.3 Account menu — `GuitarRitualWeb.AccountMenu.account_menu/1`

Existing ids are kept; new/changed parts in **bold**.

| Id | Element | Contract |
|---|---|---|
| `account-menu` | `div` (position context) | `phx-click-away` → close; `phx-window-keydown` + `phx-key="Escape"` → close + focus trigger. |
| `account-menu-trigger` | `button type="button"` | Outline pill: height 44, padding 4 14 4 4, `border.control`, `radius.pill`. `aria-expanded="false"` initially, `aria-controls="account-menu-panel"`, `aria-label` = `account.menu.open` with the full name. Click → toggle + **`JS.focus_first(to: "#account-menu-panel")`**. |
| **`account-menu-avatar`** | `ShellComponents.avatar size={36}` | `<img alt="">` when a photo exists, otherwise **a `bg.selected` circle containing `hero-user` icon** (`aria-hidden`). Id `account-menu-placeholder` kept on the no-photo variant. |
| `account-menu-name` (class) | `span` | 14, weight 500, one line, `text-overflow: ellipsis`, shrinks (min-width 0). |
| **`account-menu-chevron`** | `hero-chevron-down` 14 | `aria-hidden`. |
| `account-menu-panel` | `div` | `hidden` initially. Absolutely positioned, right edges aligned with the trigger, 8 below it; inline size `min(280, 100vw − 32)`; `bg.surface`, `border.default`, `radius.xl`, `shadow.overlay`, padding 16, inner gap 14. |
| `account-photo` / `account-photo-placeholder` | avatar 48 | Same rules as the pill avatar. |
| `account-name` | `p` | weight 600. |
| `account-email` | `p` | 13, `text.tertiary`, `overflow-wrap: anywhere`. |
| `account-provider` | `p` | 13, `text.secondary`, text `account.provider.google` ("Signed in with Google"). |
| `sign-out` | **`button type="submit"`** inside `<form action="/sign-out" method="post">` with `_method=delete` and CSRF token | Full-width outline button (`.outline-button`), text `account.sign_out`. First focusable item of the panel. |

Behavior (Playwright `shell.spec.ts`, ExUnit `account_menu_test.exs`):

1. Activate trigger → panel visible, `aria-expanded="true"`, `document.activeElement` is `#sign-out`.
2. Activate trigger again → panel hidden, `aria-expanded="false"`, focus on trigger.
3. Escape while open → hidden, collapsed, focus on trigger.
4. Click outside while open → hidden, collapsed.
5. At 320 wide the panel's bounding box is ≤ 288 wide and inside the viewport; no page sideways scroll.

## 3. Layouts

| Layout | Contains |
|---|---|
| `Layouts.frame/1` (attrs unchanged: `current_scope`, `current_destination`, `flash`) | top bar with lockup `:link`, `main_nav current={@current_destination}`, account menu; then `<main id="main" tabindex="-1" class="gr-container page-main">` with the existing `#flash-info` and the inner block. |
| `Layouts.public/1` | top bar with lockup `:text` only; `<main id="main" …class="gr-container page-main">`. |
| `Layouts.popup/1` | no top bar (unchanged); dark tokens via the root. |
| Error 404/500 | static top bar with lockup `:text`; link `app.css`. |
| Offline page | no top bar (unchanged content), inline dark token values (R-01/R-11). |

`.page-main`: column flex with gap `space.11` (28), block padding `space.12`. Focus outline on
`#main` itself stays suppressed (it is a programmatic skip target).

## 4. Page header — `ShellComponents.page_header/1`

```heex
<.page_header id="plan-header">
  <:title><h1 id="plan-heading">…</h1></:title>      <!-- required, the page's only h1 -->
  <:subtitle>…</:subtitle>                            <!-- optional, text.secondary -->
  <:aside>…</:aside>                                  <!-- optional: page action or summary -->
</.page_header>
```

Output: `<div id={@id} class="page-header"><div class="page-header-main">title + subtitle</div>
<div class="page-header-aside">aside</div></div>`. The aside wrapper is rendered empty when no
slot is given (title still on the left). Sides align on the baseline and wrap title-first.

Use on the five screens (existing ids preserved):

| Screen | `id` | title | aside |
|---|---|---|---|
| Plan (`PlanLive`) | `plan-header` | `#plan-heading` | `#plan-summary` (summary) |
| Exercises (`ExercisesLive`) | `exercises-header` | `#exercises-heading` | existing "new exercise" link styled as primary |
| Exercise editor | `exercise-editor-header` | `#exercise-editor-heading` / `#template-name` | — |
| Practice (`PracticeLive`) | `practice-page-header` | `#practice-heading` | existing day/progress meta (summary) |
| Sign-in | `sign-in-header` | existing `h1` | — |

## 5. Keyboard order (signed-in page)

`skip-link` → `#brand-lockup` → `#nav-plan` → `#nav-practice` → `#nav-exercises` →
`#account-menu-trigger` → main content. Each shows the focus ring (`:focus-visible`) when reached
by Tab.

## 6. Catalog (Gettext, `priv/gettext/{pt_BR,en}/LC_MESSAGES/default.po`)

No new ids. Changed values (R-08):

| id | pt-BR | en |
|---|---|---|
| `menu.label` | Principal | Main |
| `menu.practice` | Praticar | Practice |
| `account.provider.google` | Conectado com Google | Signed in with Google |

Unchanged and used: `app.name` (wordmark; identical in both — asserted by test), `menu.plan`,
`menu.exercises`, `account.menu.open`, `account.sign_out`, `layout.skip_to_content`.
`mix gettext.extract --check-up-to-date` must pass.
