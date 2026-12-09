# Contract: Landing page UI

**Feature**: `017-landing-page` | Implements FR-003 – FR-015, FR-018; research R-02 – R-11.

The DOM ids below are the test contract (ExUnit `landing_test.exs`, Vitest `landing.test.ts`,
Playwright `landing*.spec.ts`). Classes starting with `landing-` are landing-only (FR-013).

## 1. Document structure, in order

```text
<body class="landing">
  a.skip-link[href="#main"]                                (root layout, unchanged)
  header#landing-top-bar.landing-top-bar                   sticky, translucent
    .landing-container
      lockup (ShellComponents.brand_lockup mode=:link → "/")
      nav#landing-nav[aria-label=landing.nav.label]
        a[href="#features"]  a[href="#how"]  a[href="#faq"]
      a#landing-sign-in.outline-button[href="/sign-in"]
      a#landing-start-free.primary-button[href="/sign-in"][hidden]
  main#main
    section#landing-hero[aria-labelledby=landing-hero-title]
      p#landing-status-tag      (dot + landing.hero.badge)
      h1#landing-hero-title     (… <span class="landing-gradient-word">ritual</span> …)
      p#landing-hero-text
      a#landing-hero-cta.primary-button.landing-cta-large[href="/sign-in"]   (arrow icon, aria-hidden)
      a#landing-see-how.outline-button[href="#how"]
      p#landing-hero-note
    section#landing-demo-section                          (contents: § 4)
      figure#landing-demo[role=img][aria-label=landing.demo.alt]
        div.landing-demo-frame[inert][aria-hidden=true] …
      button#landing-demo-toggle.outline-button[type=button][aria-pressed][hidden]
    section#landing-facts
      ul[aria-label=landing.facts.label] > li.landing-fact ×4  (value + label)
    section#features[aria-labelledby=landing-features-title]
      p.landing-eyebrow  h2#landing-features-title  p
      ul#landing-feature-cards > li.landing-card ×3
        #landing-card-plan.landing-card-wide   #landing-card-tools   #landing-card-video
    section#how[aria-labelledby=landing-how-title]
      p.landing-eyebrow  h2#landing-how-title
      ol#landing-steps > li.landing-step ×3       (numeral via CSS counter, decorative)
    section#faq[aria-labelledby=landing-faq-title]
      h2#landing-faq-title
      details.landing-question ×4 (no `open`) > summary + p
        #landing-q-free  #landing-q-install  #landing-q-google  #landing-q-upload
    section#landing-closing[aria-labelledby=landing-closing-title]
      pick symbol (ShellComponents.pick_symbol, size 56, aria-hidden)
      h2#landing-closing-title  p
      a#landing-closing-cta.primary-button[href="/sign-in"]
  footer#landing-footer[aria-label=landing.footer.label]
    lockup  a[href="/terms"]  a[href="/privacy"]          (no language switch)
```

Exactly one `h1`; `h2` per section after the hero (facts strip and demo have no heading — they
are a labeled list and an image). No ready-made plans section, no `#plans` anchor.

## 2. Calls to action

| Id | Kind | Target | Visible when |
|---|---|---|---|
| `landing-sign-in` | outline | `/sign-in` | always |
| `landing-start-free` | primary | `/sign-in` | only when neither `landing-hero-cta` nor `landing-closing-cta` intersects the viewport below the bar (JS); `hidden` otherwise and without JS |
| `landing-hero-cta` | primary, large (height 56, text 17, arrow) | `/sign-in` | in flow |
| `landing-see-how` | outline | `#how` | in flow |
| `landing-closing-cta` | primary | `/sign-in` | in flow |
| `landing-demo-toggle` | outline toggle | — | revealed by JS |

Invariant (FR-005, SC-004 of US1): at any scroll position at most one `.primary-button` has a
non-empty intersection with the viewport. On first load only `landing-hero-cta` is visible.

## 3. Behavior

- Anchor links scroll to `#features`, `#how`, `#faq`; smooth unless reduced motion is requested
  (then instant). Sections have `scroll-margin-top` = top-bar height.
- `details` open/close with Enter/Space on `summary` (native).
- Demo (state machine: [data-model.md § 2](../data-model.md)): timer text in
  `#landing-demo-timer`, beats `#landing-demo-beat-1` … `-4` with `data-current` on the current
  one; 104 bpm; wraps at 00:00 to 07:42; paused while the document is hidden.
- `#landing-demo-toggle`: running → label `landing.demo.pause`, `aria-pressed="false"`;
  paused → label `landing.demo.resume`, `aria-pressed="true"`. Reduced motion at load → starts
  paused on 07:42 and beat 1.
- No script: toggle stays `hidden`, demo shows 07:42 / beat 1, Start free stays `hidden`,
  questions still work.

## 4. Demo frame contents (fixed sample data, shipped parts only)

```text
div.landing-demo-frame[inert][aria-hidden=true]
  ol.landing-demo-blocks      4 × li.practice-block-item (number, name, meta, category color; 2nd is current)
  div.card.practice-timer-card.landing-demo-timer-card
     span.gr-numeral#landing-demo-timer  "07:42"   label landing.demo.timer_label
  div.metronome.landing-demo-metronome
     4 × span.metronome-mark#landing-demo-beat-N  (glow on [data-current])
     span.metronome-bpm.gr-numeral "104" + unit "bpm"
```

Forbidden inside: fretboard, tablature, tuner, recorder, progress, any focusable element, any
live region, `<audio>`, `<video>`, `<iframe>`.

## 5. Feature cards

| Id | Width | Title / text ids | Illustration (`aria-hidden`, `inert`, product classes) |
|---|---|---|---|
| `landing-card-plan` | wide (spans 2 columns when ≥ 2 exist), diagonal gradient `bg.surface-tint` → `bg.surface` | `landing.features.plan.*` | 7 day columns with category-colored blocks |
| `landing-card-tools` | narrow | `landing.features.tools.*` | 4 beat circles, `104`, a clean-tempo entry token |
| `landing-card-video` | narrow | `landing.features.video.*` | clip position bar, start/end marks, looped span |

Card title: display 600, 22; two sentences; radius 20.

## 6. Visual tokens and landing-only effects (all under `.landing…` selectors)

| Element | Rule |
|---|---|
| Top bar | `color-mix(var(--gr-color-bg-page) 82%, transparent)`, `backdrop-filter: blur(14px)` (`@supports`, else opaque), bottom `border.subtle`, container 1240 |
| Hero background | accent radial glow top center (20 %), fainter `text.success` glow right, vertical 1 px lines every 104 px at 3 % `text.primary` |
| Gradient word | `.landing-gradient-word`: `linear-gradient(90deg, accent.default, text.success)`, `background-clip: text`, transparent fill; one occurrence |
| Glow shadow | `#landing-hero-cta` and `.landing-demo-frame`: `0 12px 40px -8px` accent 50 %, `0 60px 140px -40px` accent 35 % |
| Bands | facts strip and how-it-works on `--gr-color-bg-band`, `border.subtle` top and bottom |
| Fact value | display 600, 36; label 14 `text.tertiary` |
| Step numerals | display 700, 56, `-webkit-text-stroke: 1.5px accent.default`, transparent fill, CSS counter, decorative |
| Radii | 20 cards and demo frame; 28 closing panel |
| Type | headline `clamp(40px, 6.2vw, 84px)`/1.02/−0.02em/`text-wrap: balance`; section h2 `clamp(30px, 4vw, 48px)`/1.08/−0.01em; eyebrow 13/600/uppercase/overline spacing/accent; section body 17 `text.secondary` |
| Widths | hero paragraph ≤ 640; demo 1120; questions 880 |

The same declarations MUST NOT match any element on sign-in, terms, privacy, offline, 404, 500,
plan, exercises, exercise editor or practice.

## 7. Responsive rules (320–1920)

- All grids `auto-fit` → single column at narrow widths; cards full width; facts 4 → 2 → 1 per
  row; demo panels stack list → timer → metronome and scale down.
- `#landing-nav` is `display: none` below 900 px; lockup and `#landing-sign-in` always shown;
  `#landing-start-free` follows § 2.
- No horizontal page scroll, overlap or clipped text at 320, 360, 768, 1280, 1920 and at 200 %
  text zoom (`expectLayoutSound`).

## 8. Accessibility checklist (PR review, Principle V)

- [ ] Landmarks: banner (top bar), navigation "Nesta página", main, contentinfo (footer).
- [ ] One h1; logical h2 outline; steps are an `ol`; facts are a labeled `ul`.
- [ ] Demo: one `img` with the interim description; nothing inside focusable or announced; timer
      never announced.
- [ ] Toggle announces pressed state; label changes with state.
- [ ] Decorative: illustrations, numerals, glows, arrow icon, status dot, pick symbol hidden.
- [ ] Every interactive element keyboard reachable with visible focus; targets ≥ 44 × 44.
- [ ] Text ≥ 4.5:1 on page, surface, band and tinted surfaces in dark and light.
- [ ] Reduced motion: demo paused at load, no smooth scrolling, no hover motion.
- [ ] axe: zero AA violations in dark and light, JS on and off.
