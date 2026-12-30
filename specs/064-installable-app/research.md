# Research: Install Fretmonk on the device (064)

Every item resolves a technical choice the spec leaves to the plan. Sources: the spec and its two
clarification sessions, constitution 1.9.0 (Technology Stack row "Installed app and offline start:
web app manifest and service worker"), and the current code (`assets/js/sw.ts`, `assets/js/app.ts`,
`lib/fretmonk_web/components/account_menu.ex`, `lib/fretmonk_web/components/layouts/root.html.heex`,
`assets/js/theme.ts`, `assets/js/practice/engine.ts`, `assets/js/practice/session.ts`,
`lib/fretmonk/reminders/email.ex`).

## R-01 Installation information: a manifest served by a controller

- **Decision**: serve `GET /manifest.webmanifest` from a new `FretmonkWeb.AppManifestController`
  (in a pipeline with no session, like `:crawler`), with content type `application/manifest+json`,
  built by a pure module `FretmonkWeb.AppManifest`. Fields: `id: "/"`, `name` and `short_name`
  "Fretmonk", `start_url: "/practice"`, `scope: "/"`, `display: "standalone"`, no `orientation`,
  `background_color` and `theme_color` = dark `color.bg.page`, `icons` (R-03). Every page links it
  from the root layout: `<link rel="manifest" href="/manifest.webmanifest">`.
- **Rationale**: the colors must equal the design tokens (Principle VIII forbids raw colors outside
  `tokens.css`). `Fretmonk.Reminders.Email` already reads `docs/system-design/tokens.json` at compile
  time with `@external_resource`; the manifest module does the same, so a token change rebuilds the
  manifest and there is no second copy of a color. The root layout serves every page (landing,
  sign-in included), as the clarification requires.
- **Alternatives considered**: a static `priv/static/manifest.webmanifest` (rejected: hard-codes
  the hex value outside the tokens and drifts); one manifest per language (rejected: the only text is
  the invariant name, clarification "one version serves Portuguese and English").

## R-02 Window color follows the page's theme

- **Decision**: the root layout renders `<meta name="theme-color">` from the same token module:
  for a preference `dark` or `light`, one tag with that theme's `color.bg.page`; for `system` (and
  visitors, who have no preference), two tags with `media="(prefers-color-scheme: dark)"` and
  `media="(prefers-color-scheme: light)"`. `assets/js/theme.ts` `applyPreference` rewrites these
  tags when the person switches theme, reading the values from the server-rendered
  `data-theme-color-dark` / `data-theme-color-light` attributes on the first tag (no hex in the
  TypeScript).
- **Rationale**: the browser reads `theme-color` for the title bar and status area of an installed
  window and updates it live when the tag changes; media-scoped tags cover "System resolved by the
  device" without script. Manifest `theme_color` stays the dark color for the splash and before any
  page loads (clarification).
- **Alternatives considered**: reading `getComputedStyle(--fm-color-bg-page)` in the client
  (rejected: the value is needed in the server render before scripts run, and computed values give
  `rgb()` strings mid-transition).

## R-03 Icons: rasterized once from the existing symbol and committed

- **Decision**: add `scripts/render-app-icons.mjs`, run by hand with the Playwright Chromium already
  pinned in `e2e/`, that draws `docs/system-design/brand/symbol-dark.svg` on the dark `color.bg.page`
  square and writes `priv/static/images/app/icon-192.png`, `icon-512.png`,
  `icon-maskable-512.png` (symbol scaled into the central 80 % circle) and
  `apple-touch-icon-180.png`. The PNGs are committed; the build does not run the script. Manifest
  `icons` lists 192 and 512 with `purpose: "any"` and the maskable one with `purpose: "maskable"`;
  the root layout adds `<link rel="apple-touch-icon" href="/images/app/apple-touch-icon-180.png">`
  and `<meta name="apple-mobile-web-app-title" content="Fretmonk">`.
- **Rationale**: no new artwork; the build stays free of an image toolchain (constitution: tools are
  declared, never installed by hand; Chromium is already declared for the e2e suite). Files under
  `priv/static/images` are already in `static_paths`.
- **Alternatives considered**: ImageMagick/rsvg in the build (rejected: new undeclared tool);
  SVG-only icons (rejected: several installers, iOS included, require PNG sizes).

## R-04 The "Install app" entry: one hook, state kept in a client module

- **Decision**: new `assets/js/install_app.ts`, imported by `app.ts`:
  - At module load (before LiveView connects) it listens to `beforeinstallprompt` (calls
    `preventDefault()`, keeps the event) and `appinstalled` (sets `installedThisLoad = true`, drops
    the event). This state lives only in the page's memory (FR-019): a full load resets it.
  - Standalone is `matchMedia("(display-mode: standalone)").matches`, also `fullscreen` /
    `minimal-ui` / `window-controls-overlay`, or `navigator.standalone === true` (iOS).
  - Hook `InstallApp` on `#account-install`. `mounted` and `updated` call `apply()`, which sets the
    mode: `hidden` (standalone or `installedThisLoad`), `prompt` (an event is kept) or `manual`
    (otherwise). It toggles `hidden` on the container and `aria-expanded` on the button; LiveView
    re-renders (live navigation, language rejoin) are corrected in `updated`/`reconnected` because
    the container is not `phx-update="ignore"` (its text must re-render in the new language).
  - Choosing the button in `prompt` mode calls `event.prompt()`, awaits `userChoice`, and drops the
    used event (a prompt can be used once). On `dismissed` the entry stays and falls back to `manual`
    until the browser fires `beforeinstallprompt` again (FR-008). In `manual` mode the button toggles
    the explanation panel `#account-install-help` and `aria-expanded`.
  - Escape and click-away already close the whole menu (`account_menu.ex`); closing the menu also
    collapses the panel (the hook resets it when the panel becomes hidden).
- **Server markup**: rendered by `FretmonkWeb.AccountMenu` between `#account-reminders-link` and
  `#account-export-link`, with every text from Gettext (`account.install.*`), the container `hidden`
  by default so no entry flashes in an installed window; a CSS rule
  `@media (display-mode: standalone) { #account-install { display: none } }` hides it even before
  the hook runs.
- **Rationale**: `beforeinstallprompt` fires once, early, possibly before the menu mounts and
  before LiveView connects, so it must be caught at module load and survive live navigation (the
  module is not re-evaluated). The rest is the documented outline-button style of the account menu.
- **Alternatives considered**: a LiveView-side assign (rejected: the server cannot know what the
  browser offers and FR-019 forbids sending it); detecting browsers to choose instructions
  (rejected by FR-007).

## R-05 Screen kept on: Screen Wake Lock driven by the practice engine

- **Decision**: new `assets/js/practice/wake_lock.ts` exporting `ScreenWake` with `want(on)`,
  `destroy()`. It calls `navigator.wakeLock.request("screen")` when wanted and
  `document.visibilityState === "visible"`, keeps the sentinel, listens to its `release` event, and
  on `visibilitychange` back to visible re-requests if still wanted (FR-010). A missing API, a
  rejected promise (`NotAllowedError`, battery saver) or a thrown error is swallowed silently
  (FR-011); a request in flight is not duplicated; `want(false)` and `destroy()` release.
  A pure predicate `screenWakeWanted(session, running)` in `session.ts`:
  `viewOf(session) === "session" && (running || some block completed or with remainingMs below its
  duration)`. The engine calls `wake.want(...)` after every state change it already renders
  (start, pause, complete, restore, summary) and `wake.destroy()` in `destroy()` (leaving
  `/practice` by live navigation destroys the hook), and on `pagehide`.
- **Rationale**: the constitution names the client practice engine as the owner of session state;
  the predicate covers "started a block's timer", paused timers, time between blocks, reopening a
  started session the same day (restored remaining time), and excludes no-plan days, rest view and
  the summary (FR-009). The wake lock is a separate browser call that never touches the audio clock,
  timers or the outbox (FR-012, Principle III).
- **Alternatives considered**: a hidden looping video ("NoSleep" trick) (rejected: costs battery,
  interferes with audio and video, and is not needed where the API exists); requesting on page load
  of `/practice` (rejected: FR-009 forbids it before a block starts).

## R-06 Updates never interrupt a running session

- **Decision**: no new update UI. Findings and the minimal changes:
  - LiveView reloads a page by itself only when a join is rejected as stale/outdated or crashes in a
    loop; no LiveView calls `static_changed?/1` (checked: `phx-track-static` is set on the assets but
    nothing acts on it), so a release that drops and restores the socket rejoins without a reload.
    The practice root is `phx-update="ignore"` and the engine's `reconnected()` keeps its view, timer,
    metronome and recorder (existing behaviour, spec 006; the language rejoin of spec 034 uses the
    same path). The plan adds a regression test rather than code, and a code comment in `root.html.heex`
    forbidding `static_changed?` reloads on `/practice`.
  - The service worker keeps `skipWaiting()` (so the offline notice updates eagerly, spec 013) but
    drops `clients.claim()`, and `app.ts` adds no `controllerchange` handler. Its only interception is
    failed navigations, so a new worker never touches a running page's requests; a navigation (the
    "next opening") goes through the new worker. The cache name is bumped to `fm-offline-v2` so the
    old cache is removed on activation.
  - `/sw.js` already has `no-cache` headers (endpoint `no_cache_service_worker`), so the browser
    checks for a new worker on each navigation; `/manifest.webmanifest` gets the same short caching
    so a renamed icon reaches installed copies.
- **Rationale**: FR-013/014 are met by the existing architecture once the worker stops claiming open
  clients; adding a "new version" banner is explicitly excluded by the clarification.
- **Alternatives considered**: deferring `skipWaiting` until no practice client is open (rejected:
  needs client messaging for no benefit, because the worker never reloads clients); a version
  check endpoint with a reload prompt (rejected by FR-014).

## R-07 Signed-out launch lands on today's practice

- **Decision**: no change to the guard. `/practice` is behind `require_authenticated`, which already
  redirects to `/sign-in?return_to=/practice`, and sign-in honours `return_to` (spec 002). A browser
  test asserts the round trip with the fake Google provider used by the suite.
- **Rationale**: FR-003 says "using the existing return-destination behavior"; the default
  destination (`/plan`) stays untouched.
- **Alternatives considered**: `start_url: "/practice?source=app"` (rejected: a query string adds
  nothing the product needs and FR-019 forbids measuring installation).

## R-08 Google sign-in pop-up inside an installed window

- **Decision**: no change. The popup OpenID Connect flow (scopes `openid email profile`, callback
  `/auth/google/callback`, credentials from `GOOGLE_CLIENT_ID`/`GOOGLE_CLIENT_SECRET`, endpoints
  configurable, the local fake provider used only in tests and never trusted by default in
  production, see `docs/operations/production-config.md`) opens from a standalone window like from a
  tab; the existing same-window fallback covers browsers that refuse the pop-up. The callback is
  inside scope `/`, so the round trip returns to the app window.
- **Rationale**: the spec only requires the existing behaviour to keep working (edge case).
- **Alternatives considered**: none needed.

## R-09 Testing strategy

- **Decision**:
  - ExUnit: `FretmonkWeb.AppManifest` (fields, colors equal to tokens, icons exist and PNG headers
    give the declared sizes), the controller (status, content type, no session cookie), the root
    layout (manifest link, apple-touch icon, `theme-color` per preference), the account menu (entry
    between Reminders and Export, texts in PT and EN, `hidden` by default).
  - Vitest (`assets/test/`): `install_app.test.ts` (modes, prompt use, dismissal, `appinstalled`,
    standalone, panel toggle), `wake_lock.test.ts` (request, re-request on visible, release, refusal
    silent, missing API), `session.test.ts` cases for `screenWakeWanted`, and a `theme.test.ts` case
    for the `theme-color` rewrite.
  - Playwright (Chromium; `beforeinstallprompt` and `navigator.wakeLock` faked through
    `page.addInitScript`, since headless browsers do not install apps): `account-install-app.spec.ts`
    (entry order, prompt mode, manual mode with keyboard, hidden when `display-mode: standalone` is
    emulated, axe at 320 and 1440 in both themes and languages), `practice-wake-lock.spec.ts`
    (requested on start, held while paused, released on summary and on leaving, re-requested on
    visibility, silent refusal), `app-manifest.spec.ts` (manifest fields, icons reachable, signed-out
    launch of `/practice` ends on `/practice`), and `practice-release.spec.ts` (session running, a
    new worker version installed and the socket dropped and restored, page not reloaded, timer
    untouched). Metronome timing (SC-008) reuses the existing timing spec in a targeted run with the
    fake wake lock active.
- **Rationale**: real installation and real screen dimming need hardware; they go to pre-merge
  manual verification as the constitution requires.
- **Alternatives considered**: Chromium `--app` launch to emulate the window (rejected: the
  `display-mode` media emulation is enough for the entry; the manifest is asserted directly).
