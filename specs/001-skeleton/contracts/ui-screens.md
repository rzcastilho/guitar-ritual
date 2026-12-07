# Contract: Screens and accessibility (001-skeleton)

Observable structure every screen of this feature exposes. Tests in ExUnit (structure) and Playwright (rendered behavior) assert this contract. Catalog keys are listed in [data-model.md](../data-model.md) § 2.

## Rules for every screen (FR-010 – FR-015)

| Rule | Measurable check |
|---|---|
| Language | `<html lang="pt-BR">` |
| Distinct title | `<title>` unique per screen, from the catalog |
| Landmarks | one `<main id="main" tabindex="-1">`, one `<h1>` |
| Skip link | first focusable element, `href="#main"`, text `layout.skip_to_content`, visible when focused |
| Keyboard | every link/button reachable by Tab in DOM/reading order, activatable with Enter |
| Visible focus | `:focus-visible` outline ≥ 3 px, contrast ≥ 3:1 against adjacent colors |
| Contrast | text ≥ 4.5:1; large text, focus indicator, essential graphics ≥ 3:1 (axe `wcag2aa` passes) |
| Targets | every interactive element's box ≥ 44 × 44 CSS px |
| Color independence | no state conveyed by color alone |
| Widths | at 320, 768, 1920 px: `documentElement.scrollWidth ≤ clientWidth`, no overlapping element boxes, no clipped text |
| Text expansion | same width checks pass after every text node is lengthened by 40 % |
| Reduced motion | with `prefers-reduced-motion: reduce`, every computed animation/transition duration ≤ 0.01 ms; no loading bar animation |
| Catalog only | no text or accessible name outside the catalog (catalog-coverage test) |
| Offline indicator | root layout contains `<div id="offline-indicator" role="status" aria-live="polite">`, empty and hidden while online |

## Sign-in screen (`/`)

- `<h1>` `sign_in.heading`; paragraph `sign_in.introduction` (FR-002).
- Links, in this order: terms (`legal.terms_link` → `/terms`), privacy (`legal.privacy_link` → `/privacy`).
- No button, form, disabled control or link to the frame (FR-003, FR-016).

## Terms (`/terms`) and Privacy (`/privacy`)

- `<h1>` heading; a visually distinct provisional notice paragraph (`*.provisional_notice`, distinguished by a bordered box + text, not color alone); body text; link `legal.back_to_start` → `/`.

## Internal frame (`/plan`, `/practice`, `/exercises`)

```text
<body>
  <a href="#main" class="skip-link">…skip_to_content</a>
  <div id="offline-indicator" role="status" aria-live="polite" hidden></div>
  <header>
    <span>…app.name</span>
    <nav aria-label="…menu.label">
      <ul>
        <li><a href="/plan"      [aria-current="page"]>…menu.plan</a></li>
        <li><a href="/practice"  [aria-current="page"]>…menu.practice</a></li>
        <li><a href="/exercises" [aria-current="page"]>…menu.exercises</a></li>
      </ul>
    </nav>
  </header>
  <main id="main" tabindex="-1"><h1>…placeholder.<id>.heading</h1><p>…placeholder.coming_soon</p></main>
</body>
```

- Exactly three menu links, in that order (US2-1).
- Exactly one link has `aria-current="page"` — the current destination — and it is styled with heavier weight and an underline bar in addition to color (FR-005).
- Activating a link performs a live navigation; the new placeholder renders, `aria-current` moves to that link only, and `<title>` changes (US2-2, US2-3).
- Menu never collapses; items wrap onto further lines if the width demands (clarification).
- No account menu, no user data.

## Offline notice (`/offline`, served by the service worker when offline)

- Self-contained HTML (inline CSS, no scripts, no external requests).
- `<h1>` `offline.notice.heading`; `offline.notice.body` (cannot open without internet; check connection and try again); link `offline.notice.try_again` with `href=""`.

## Offline indicator (all pages with `app.js`)

| Event | Effect |
|---|---|
| `window` `offline`, or LiveSocket transport error | indicator shows `t("offline.indicator")`, `hidden` removed → announced via `aria-live` |
| `window` `online` and (if LiveView page) socket reconnected | indicator emptied and `hidden` |

Existing page content is never removed or covered.

## Not found (any unknown path) and server error

- `<h1>` `errors.not_found.heading` / `errors.server_error.heading`, body text, link `errors.back_to_start` → `/`. Status 404 / 500. Same rules as every screen.
