# Quickstart: Install Fretmonk on the device (064)

Validation guide. Contracts: [app-manifest](contracts/app-manifest.md),
[ui-install-entry](contracts/ui-install-entry.md),
[screen-wake-and-updates](contracts/screen-wake-and-updates.md). Model: [data-model.md](data-model.md).

## Prerequisites

- Toolchain from `mise.toml` (Elixir 1.20 / OTP 28, Node 24); `mise install` already done.
- Database: `docker compose up --wait db` (PostgreSQL 18, `pg_isready` healthcheck, port 5432).
- `mix setup`; `npm --prefix e2e ci` (Playwright 1.65.2 with its Chromium).
- Google sign-in in development and tests uses the local fake provider (configurable endpoints);
  no real `GOOGLE_CLIENT_ID` / `GOOGLE_CLIENT_SECRET` is needed.

## Run

```sh
mix phx.server
```

## Scenarios

1. **Manifest** — `curl -i localhost:4000/manifest.webmanifest`: `200`,
   `application/manifest+json`, `start_url` `/practice`, `scope` `/`, `display` `standalone`, three
   icons; each icon URL returns a PNG of its declared size. (US1-4, FR-001/002)
2. **Head tags** — view source of `/`, `/sign-in`, `/plan`: manifest link, apple-touch icon,
   `theme-color` (two media tags for System; one tag after choosing Dark or Light in the account
   menu, changing live). (FR-001/002)
3. **Entry, prompt mode** — in Chromium, sign in, open the account menu: "Install app" sits between
   "Reminders" and "Export my data". Where Chromium offers installation, choosing it opens the
   browser dialog; after installing, the entry disappears in that page. (US2-1/2)
4. **Entry, manual mode** — in a browser that offers no prompt (or before the offer): choosing the
   entry expands three steps plus one sentence, in the account's language; choosing again or Escape
   closes it. Switch language: the text follows. (US2-3/6)
5. **Installed window** — open the installed copy: no address bar, lands on today's practice, no
   "Install app" entry in the menu. Sign out and relaunch: sign-in screen, then `/practice`.
   (US1-1/2, US2-5)
6. **Screen on** — on `/practice`, start a block's timer: the screen does not dim (on a desktop,
   the automated spec checks the request through a faked `navigator.wakeLock`); pause: still held; finish the last block (summary) or go to `/plan`: released. (US3)
7. **Release during a session** — start a block, deploy a new build (or in dev change `sw.ts` and
   restart the server): the timer keeps running, no reload, no banner; reopen the page: the new
   worker is active. (US4)

## Automated checks

| Check | Command |
|---|---|
| Server tests (manifest, controller, layout, account menu) | `mix test test/fretmonk_web/app_manifest_test.exs test/fretmonk_web/controllers/app_manifest_controller_test.exs test/fretmonk_web/app_head_test.exs test/fretmonk_web/install_app_menu_test.exs` |
| Client tests | `npm --prefix assets test -- install_app wake_lock session theme` |
| Install entry (account group) | `npm --prefix e2e run test:only -- account-install-app` |
| Account menu still intact | `npm --prefix e2e run test:only -- account-menu` |
| Manifest, icons, signed-out launch (shell group) | `npm --prefix e2e run test:only -- app-manifest` |
| Screen kept on (practice group) | `npm --prefix e2e run test:only -- practice-wake-lock` |
| Release without interruption | `npm --prefix e2e run test:only -- practice-release` |
| Offline notice unchanged | `npm --prefix e2e run test:only -- offline system-states-offline` |
| Timing limits unchanged with wake lock (SC-008) | `npm --prefix e2e run test:only -- practice-metronome-timing` |
| Theme switch still intact | `npm --prefix e2e run test:only -- theme` |
| Final gate | `scripts/check.sh fast` |

The full browser suite is not run in a session; CI runs it when the `e2e` label is added.

## Pre-merge manual verification (operator)

- Install on Android Chrome, desktop Chrome/Edge and iPhone/iPad Safari ("Add to Home Screen");
  check icon (maskable crop on Android), name, standalone window, landing on today's practice,
  status-bar color in Dark and Light.
- On a real tablet, a 60-minute session with the screen never dimming; dimming resumes within 5 s
  after the summary. Battery saver on: practice unaffected.
- Compare the account menu (new install entry and explanation panel) against the top bar of
  `docs/system-design/screens/plan.png` (components 02 §6.3) at 1440 points wide, and check it at
  320 points wide, in Dark and Light, PT and EN (Principle VIII).
- Record results in `docs/operations/` with the wave's production check.
