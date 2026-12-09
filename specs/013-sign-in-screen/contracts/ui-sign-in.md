# Contract: Sign-in Screen and Public Pages (DOM, appearance, accessibility)

Routes, controllers, query parameters, cookies, the popup protocol (`/auth/google`,
`/auth/google/callback`, `/auth/status`, `BroadcastChannel` + `postMessage` messages) and
`ReturnTo` are **unchanged** (002 `contracts/`); this contract covers only what the pages render.
Ids listed here are stable test hooks.

## 1. Sign-in screen `GET /`

```text
div.public-page                                   (column flex, min-block-size 100dvh)
├── header#top-bar.top-bar > div.gr-container.top-bar-inner > span#brand-lockup (text lockup only)
├── offline banner (from 012, unchanged)
└── main#main.gr-container.page-main.page-main-centered
    └── div#sign-in-layout                        (flex-wrap, gap space.10 = 24, max 1120, centered)
        ├── section#sign-in-intro  [aria-labelledby=sign-in-headline]   (flex 1 1 min(380px,100%))
        │   ├── h1#sign-in-headline              login.tagline
        │   ├── p#sign-in-intro-text             login.intro
        │   └── ul#sign-in-features              (exactly 3 li)
        │       ├── li#feature-plan     > icon hero-calendar-days + strong title + span text
        │       ├── li#feature-practice > icon hero-musical-note  + strong title + span text
        │       └── li#feature-progress > icon hero-chart-bar     + strong title + span text
        └── section#sign-in-card [aria-labelledby=sign-in-title]        (flex 1 1 min(360px,100%), max 440)
            ├── div#sign-in-notice [role=status aria-live=polite aria-atomic=true]
            │   ├── notice#notice-restricted (info)    only when restricted? (:if)
            │   ├── notice#notice-canceled  (neutral) hidden unless outcome=canceled
            │   └── notice#notice-blocked   (info)    hidden
            ├── div#sign-in-alert  [role=alert aria-live=assertive aria-atomic=true]
            │   └── notice#notice-failed    (error)   hidden unless outcome=failed
            ├── h2#sign-in-title                 login.title
            ├── p#sign-in-explain                login.explain
            ├── button#google-sign-in.google-button [type=button data-label-initial data-label-retry data-outcome data-return-to]
            │   ├── img[src=/images/google-g.svg alt="" width=20 height=20]
            │   └── span#google-sign-in-label    login.with_google | login.retry_with_google
            ├── p#sign-in-data-use               login.data_use
            ├── hr#sign-in-divider
            └── p#sign-in-agreement              login.agreement with a#terms-link[href=/terms] and a#privacy-link[href=/privacy]
```

**Card child order** (SC-008) — direct children of `#sign-in-card`, in DOM order:
`#sign-in-notice`, `#sign-in-alert`, `#sign-in-title`, `#sign-in-explain`, `#google-sign-in`,
`#sign-in-data-use`, `#sign-in-divider`, `#sign-in-agreement`. Empty notice regions take no space
(`display: none` when no visible child).

**Initial label**: the server renders `login.retry_with_google` in `#google-sign-in-label` when
`@outcome` is `:canceled` or `:failed` (no-JS fallback agrees with the client).

### 1.1 Appearance (tokens)

| Element | Rule |
|---|---|
| `#sign-in-headline` | display family, weight bold (700), `font.size.hero` 44, line-height `display` 1.1; **28** when viewport `< 640` (R-02). |
| `#sign-in-intro-text` | `font.size.body-large` 17, `text.secondary`. |
| `#sign-in-features li` | grid `22px 1fr`, gap `space.6`; icon 22 × 22 `accent.default`, `aria-hidden`; title weight 600 `text.primary`; text `text.secondary`, body 15. |
| `#sign-in-card` | `bg.surface`, 1 px `border.subtle`, `radius.lg`, padding `space.12` (32), column gap `space.8`. |
| `#sign-in-title` | display family 600, `font.size.title` 26. |
| `#sign-in-data-use` | `font.size.caption` 13, `text.secondary`. |
| `#sign-in-divider` | 1 px `border.subtle`, no margin beyond the card gap. |
| `#sign-in-agreement` | 13, `text.secondary`; links `accent.default`, underlined, 44 px min target via padding-block. |
| `.google-button` | Google light variant (R-05): `#FFFFFF` fill, 1 px `#747775` border, `#1F1F1F` label, weight 500, body 15; G mark 20; `inline-size: 100%`; `min-block-size: size.target-min` (44); `radius.pill`; hover: 8 % `#1F1F1F` overlay; focus-visible: `focus.ring-*` outline in `focus.ring-color` with offset; identical in dark and light themes; `aria-busy=true` → `cursor: progress`; reduced motion → no transition. |

### 1.2 Responsive

- Side by side iff `380 + 24 + 360 ≤` content width (inside `gr-container` padding 32, or 16
  below 480). At 1440 the two sections share one row (equal `top` within 1 px); at 360 and 320
  `#sign-in-card` is below `#sign-in-intro`.
- `#sign-in-layout` width ≤ 1120 and horizontally centered (left/right gaps equal within 1 px)
  at 1440 and 1920.
- `document.documentElement.scrollWidth ≤ clientWidth` at 320, 360, 1440, 1920; text zoom 200 %
  reflows without clipping (no fixed heights).

## 2. Notice states (SC-008)

| How to reach it | Visible `.notice` in card | Its region role |
|---|---|---|
| `GET /` | none | — |
| `GET /plan` signed out → redirected to `/?return_to=/plan` with flash | `#notice-restricted` | `status` |
| `GET /?outcome=canceled` or popup cancel | `#notice-canceled` | `status` |
| `GET /?outcome=failed` or popup failure | `#notice-failed` | `alert` |
| click with `window.open` returning `null` | `#notice-blocked` | `status` |
| any of the above, then click with popup opening | none | — |

Exactly one visible `.notice` in each non-empty state; `[role=alert]` contains a visible notice
only in the failed state.

## 3. Notice component `StateComponents.notice/1`

```heex
<.notice id="notice-failed" kind={:error} hidden={@outcome != :failed}>
  <:title>{gettext("login.failed.title")}</:title>
  {gettext("login.failed.text")}
</.notice>
```

Renders:

```html
<div id="notice-failed" class="notice notice-error" hidden>
  <span class="hero-exclamation-triangle notice-icon" aria-hidden="true"></span>  <!-- error / neutral only -->
  <p class="notice-body"><strong class="notice-title">…</strong> …</p>
</div>
```

Appearance: padding `space.6` × `space.7` (12 × 14), `radius.md`, `bg.page`, 1 px border (info
`accent.default`, neutral `border.neutral-emphasis`, error `border.danger`), text
`font.size.body-small` 14 `text.primary`; title weight `semibold` 600; icon 18, color
`text.secondary` (neutral) or `text.danger` (error). The kind is also carried by the title
wording, so meaning never depends on color (Principle V).

## 4. Other public pages (FR-012)

| Page | Layout | Changes | Content / route |
|---|---|---|---|
| `/terms`, `/privacy` | `Layouts.public` | `article.prose-page` (max `size.text-measure`, `h1` `font.size.h1` display 700); provisional note → `<.notice kind={:info} id="provisional-notice" role="note">`; `#back-link` with 010 link style. | unchanged |
| Popup outcome (`/auth/google/callback`) | `Layouts.popup` | brand-only top bar (text lockup, no user data) + `main#main.gr-container.page-main.page-main-centered`; `#sign-in-outcome` unchanged ids. | unchanged |
| 404, 500 | own documents (ErrorHTML) | already on the shell; content wrapped in `article.prose-page`. | unchanged |
| `/offline` | self-contained | brand-only top bar with inline `pick_symbol` SVG + wordmark; one `<style>` = compiled tokens + fonts + `offline.css` (R-09); `#try-again` primary pill link; still no `<script>`, no `<link rel=stylesheet>`, no `[src]`, no absolute URL. | unchanged |

**No legacy classes** on any of these pages or on `/`: `container`, `provisional-notice`,
`legal-links`, `sign-in-notice`, `sign-in-notice-title`; and none of these selectors remain in
`assets/css/app.css`.

## 5. Accessibility checklist (PR review, Principle V)

- Tab order on `/`: skip link → (brand is not a link) → notice links if any → `#google-sign-in`
  → `#terms-link` → `#privacy-link`; every focusable shows the focus ring.
- `h1` is the headline; card heading is `h2`; one `main`; `section`s labelled by their headings.
- Decorative icons and the G image: `aria-hidden="true"` / `alt=""`; the button's accessible name
  is the label text.
- Polite vs assertive regions as in § 2; no live region is created or removed at runtime.
- Contrast ≥ 4.5:1 for all text in both themes; axe (`@axe-core/playwright`) reports no critical
  violations on the six pages in dark and light, and on `/` in each notice state.
- 44 px targets: Google button, terms/privacy links, back links, offline `#try-again`.
- Reduced motion: no transitions on button/notice.
