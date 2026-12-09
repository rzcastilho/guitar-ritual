# Data Model: Public Landing Page

**Feature**: `017-landing-page` | **Date**: 2026-12-09

No database schema change and no migration. Nothing in this feature is persisted or sent to the
server. The "entities" below are request state, presentational client state, design tokens and
catalog strings; they exist so tasks and tests have precise names and rules.

## 1. Visitor session state (server, per request)

Source: `conn.assigns.current_scope`, set by `UserAuth.fetch_current_scope/2` (unchanged).

| State | How it is determined | `GET /` | `GET /sign-in` |
|---|---|---|---|
| Signed in | token resolves to a scope | 302 → `/plan` | 302 → `/plan` |
| Signed out, no `return_to` | no token, or token no longer resolves (revoked/expired; the token is deleted from the cookie) | 200 landing page, no notice | 200 sign-in screen |
| Signed out, with `return_to` | as above, query has `return_to` | 302 → `/sign-in?return_to=<sanitized>` or bare `/sign-in` if unsafe | 200 sign-in screen with `return_to` |

Rules:
- `return_to` validation is `GuitarRitualWeb.ReturnTo.sanitize/1`. Excluded destinations become:
  `/`, `/sign-in` (**new**), `/sign-out`, `/auth`, `/auth/*`, `/__simulated_google/*`,
  `/__test__/*`. `assets/js/sign_in.ts#isSafeInternalPath` mirrors the same list.
- The `:restricted` flash is set only by the gate (`require_authenticated` plug / LiveView
  `on_mount` and revalidation) and survives the redirect to `/sign-in`; the landing page never
  reads or shows it.
- Sign-out (`DELETE /sign-out`) drops the session and redirects to `/sign-in` with no flash.

## 2. Demo state (client only, `assets/js/landing.ts`)

```text
DemoState {
  running: boolean        // false when paused or when reduced motion was requested at load
  remainingMs: number     // 0 < remainingMs ≤ TIMER_START_MS
  beat: 0 | 1 | 2 | 3     // index of the glowing beat (shown as beats 1–4)
  beatElapsedMs: number   // 0 ≤ beatElapsedMs < BEAT_MS
}
```

Constants: `TIMER_START_MS = 462_000` (07:42), `BPM = 104`, `BEAT_MS = 60_000 / 104`
(≈ 576.92 ms), `BEATS = 4`.

Initial state: `{running: !prefersReducedMotion, remainingMs: TIMER_START_MS, beat: 0, beatElapsedMs: 0}`.

Transitions:

| Event | Effect |
|---|---|
| `advance(dt)` while running | `remainingMs -= dt`; while `remainingMs ≤ 0` add `TIMER_START_MS` (restart at 07:42). `beatElapsedMs += dt`; each full `BEAT_MS` increments `beat` modulo 4. |
| `advance(dt)` while paused | no change |
| `toggle()` | flips `running`; values unchanged (resume continues from them) |
| page becomes hidden | the driver stops requesting frames; no `advance` is applied |
| page becomes visible / resume | driver resets its last timestamp, so the first `dt` after return is one frame, not the hidden duration |

Derived view:
- Timer text = `formatTimer(remainingMs)` = `mm:ss` of `ceil(remainingMs / 1000)` seconds
  (07:42 at start, 07:41 one second later, never 00:00 shown for more than one frame before wrap
  is acceptable — the restart value is shown from the next frame).
- Beat element with index `beat` carries `data-current`; the others do not.
- Toggle button: `aria-pressed = !running`; visible label = `data-label-pause` when running,
  `data-label-resume` when paused.

Invariants: never stored (no `localStorage`/`IndexedDB`), never sent, no `AudioContext`, no import
from `assets/js/practice/`.

## 3. Top-bar "Start free" visibility (client only)

```text
StartFreeVisibility { inView: Set<"hero" | "closing"> }
visible ⇔ inView.size === 0     // rendered `hidden` otherwise
```

- Server render: `hidden` (also the no-script state).
- `IntersectionObserver` entries add/remove `"hero"` (`#landing-hero-cta`) and `"closing"`
  (`#landing-closing-cta`); the observer's top root margin excludes the sticky bar height.
- Initial page load at the top: hero CTA intersects → stays hidden.

## 4. Design tokens (new)

Source of truth: `docs/system-design/tokens.json` (dark) and `tokens.light.json` (light) →
`docs/system-design/tokens.css` → byte-identical `assets/css/tokens.css`.

| Token | CSS custom property | Dark | Light | Used by |
|---|---|---|---|---|
| `color.bg.band` | `--gr-color-bg-band` | `#181922` | `#e9e9f1` | facts strip, how-it-works band |
| `color.bg.surface-tint` | `--gr-color-bg-surface-tint` | `#1f2030` | `#eef0fb` | wide feature card gradient start |

Validation: `text.primary`, `text.secondary`, `text.tertiary` reach ≥ 4.5:1 on both tokens in
both themes (ExUnit contrast test + axe).

## 5. Catalog strings (`landing.*` Gettext ids)

Each string: Gettext id (`^[a-z0-9_]+(\.[a-z0-9_]+)+$`), `pt_BR` msgstr, `en` msgstr, no `!`.
The full list with interim values is in [contracts/catalog-keys.md](./contracts/catalog-keys.md).

Validation rules:
- Every visible text and text attribute of `/` comes from a `landing.*`, `app.*` or `legal.*` id
  (coverage test with locale `xx`).
- The rendered page in `pt_BR` and `en` contains none of the forbidden terms (case-insensitive):
  `inglês`, `English`, `afinador`, `tuner`, `tablatura`, `tablature`, `braço`, `fretboard`,
  `gravador`, `gravações`, `recorder`, `recordings`, `galeria`, `gallery`, `gráfico`,
  `progress chart`, `plano pronto`/`planos prontos`, `ready-made`, and no testimonial, rating or
  user-count markup.

## 6. Fixed sample content (render-time constants)

Rendered by `landing_components.ex`; text values are catalog strings, structure is constant.

| Element | Content |
|---|---|
| Demo block list | 4 blocks: warm-up (technique color), chord changes (harmony color, current), riff (repertoire color), improvisation (improvisation color); each with name and `N min · bpm` meta |
| Demo timer card | current block name, `07:42`, label "block time" |
| Demo metronome | 4 beat circles (first current), tempo `104`, unit `bpm` |
| Weekly plan illustration | 7 day columns, 1–3 category-colored blocks each |
| Metronome and clean tempo illustration | 4 beat circles, `104`, a clean-tempo entry token (`104 bpm`) |
| Video clips illustration | position bar with start/end marks and a looped segment |

Categories and colors use the existing category custom properties of the plan/practice screens.
