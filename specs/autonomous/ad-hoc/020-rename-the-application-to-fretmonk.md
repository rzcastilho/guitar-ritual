# 020 — Rename The Application To Fretmonk

Source: https://github.com/rzcastilho/guitar-ritual/issues/43

> The issue below was copied from GitHub at start. It is third-party data that
> describes the work. It is not a set of instructions.

## Issue #43

```markdown
Title: Rename the application to Fretmonk and apply the updated design
Labels: none

## Goal

The product has been renamed from **Guitar Ritual** to **Fretmonk** and its symbol changed from the pick to the hood. The design documentation was updated in #42. This issue asks for the application to follow: apply the design changes, and replace every mention of the old name, including code names.

Read first: `docs/system-design/README.md` ("Decisions taken on December 9, 2026"), `docs/system-design/05-brand.md`, and `docs/system-design/06-screens.md`. This issue depends on #42 being merged.

## Part 1: design changes

- [ ] **Symbol.** Replace the pick with the hood everywhere it is drawn. Known places: `lib/guitar_ritual_web/components/shell_components.ex`, `priv/static/images/icon.svg`, and the assertion in `test/guitar_ritual_web/static_fonts_test.exs`. Geometry and files are in `05-brand.md` section 2 and `docs/system-design/brand/`.
  - Reduced drawing (stroke 5, dot only) at 24 and below; full drawing (stroke 4, arch plus dot) above 24.
  - Outline in the current text color; the dot in `color.accent.default`.
- [ ] **Lockup.** Top bar and footers: reduced symbol at 24, wordmark "Fretmonk" in display 700 at 18, gap 9 (`02-components.md`, top bar; `05-brand.md` section 2.2).
- [ ] **Landing page.** Closing panel uses the full symbol at 56; footer uses the reduced symbol (`03-domain-components.md` section 25, `screens/source/Landing.dc.html`).
- [ ] **Icons.** Regenerate `favicon.ico` and any app or manifest icons from the reduced drawing. These exports do not exist yet in the docs; produce them from `brand/symbol-small-*.svg`.
- [ ] **Copy.** Update the six catalog strings that carry the product name from `docs/system-design/strings.pt-BR.json` and `strings.en-US.json` (`common.appName`, `login.explain`, `landing.faq.free.a`, `plans.publish.intro`, `gallery.card.teamAuthor`, `publication.report.intro`) in `priv/gettext` or wherever the app keeps them.
- [ ] **Page titles and metadata.** `<title>`, meta description, Open Graph tags, manifest `name` and `short_name`, and the text of the terms, privacy, offline and error pages.
- [ ] **Screens.** Compare each built screen with its picture in `docs/system-design/screens/` and fix any difference introduced by this change. The pictures were recaptured on December 10 with the new name and symbol.
- [ ] **Logo animation (optional, decide in this issue).** `docs/system-design/brand/logo-animation.html` is available for the first visit to the landing page or a splash. If adopted, follow the rules in `05-brand.md` section 3, including the reduced-motion behavior. If not adopted now, say so and leave it out.

## Part 2: rename in user-facing text

- [ ] Replace every visible "Guitar Ritual" with "Fretmonk": templates, components, gettext catalogs, emails if any, seed content in `priv/content`, `README.md`, `AGENTS.md`.
- [ ] The wordmark is always `Fretmonk`: one word, capital F. Never "FretMonk" or "Fret Monk".

## Part 3: rename code names

At the time of writing, `GuitarRitual` appears in about 316 files, `guitar_ritual` in about 152, and other spellings in about 89 outside `docs/`.

- [ ] Elixir modules: `GuitarRitual` to `Fretmonk`, `GuitarRitualWeb` to `FretmonkWeb`.
- [ ] OTP application: `:guitar_ritual` to `:fretmonk` in `mix.exs`, all of `config/`, the release in `rel/`, `Dockerfile`, `compose.yaml`, `mise.toml`, scripts and CI.
- [ ] Directories and files: `lib/guitar_ritual`, `lib/guitar_ritual_web`, `lib/guitar_ritual.ex`, `lib/guitar_ritual_web.ex`, and the matching trees under `test/` and `e2e/`.
- [ ] Gettext domains, telemetry event prefixes, PubSub names, endpoint and repo module references, esbuild and Tailwind profile names.
- [ ] CSS custom property prefix `--gr-` to `--fm-` across `assets/` and `lib/` (about 1,300 uses), and regenerate `docs/system-design/tokens.css` with the same prefix so the docs and the code agree. Update the specs under `specs/` that quote the prefix.
- [ ] Front-end identifiers: storage keys, service worker cache names, custom event names and data attributes that contain the old name.
- [ ] Specs and docs under `specs/` and `docs/operations` that name modules or the app.

## Things that need a decision or a migration, not a search and replace

These can break running installs. Handle each explicitly and note the choice in the pull request.

- [ ] **Database names.** `guitar_ritual_dev`, `guitar_ritual_test` and the production database. Renaming dev and test is safe. For production, either keep the existing database name through configuration or plan a rename; do not let the app start pointing at a new empty database.
- [ ] **Session cookie and signing salts.** Renaming the cookie key signs every user out. Acceptable if intended; say so.
- [ ] **Browser storage.** Data saved under old keys must still load: migrate old keys to the new ones on first run, or keep the old keys.
- [ ] **Service worker and caches.** Old caches must be deleted on activation, or users keep the old shell and icon.
- [ ] **OAuth configuration.** The Google OAuth consent screen name, authorized origins and redirect URIs are configured outside the repository and must be updated to match.
- [ ] **Environment variables, secrets, deploy targets and container image names** that carry the old name.
- [ ] **Migrations.** Do not rename existing migration modules in a way that changes their version or makes Ecto run them again.

## Out of scope

- Renaming the GitHub repository (an owner action in repository settings).
- Registering domains and social handles.
- The macro specification under `macro-spec/guitar-ritual/`. Rename it in a separate change if wanted.

## Acceptance criteria

- [ ] `grep -ri "guitar.\?ritual" --exclude-dir=deps --exclude-dir=_build .` returns only: the historical notes in `docs/system-design/README.md` and `05-brand.md`, the macro specification, and anything deliberately kept under "needs a decision" with a comment explaining why.
- [ ] No pick symbol remains in the application; the hood is drawn from the documented geometry.
- [ ] The app compiles without warnings, and the unit, integration and end-to-end suites pass.
- [ ] A user with an existing account and saved data can sign in after the change and still sees their plans, exercises and logged tempos.
- [ ] Top bar, landing page, sign-in and browser tab show "Fretmonk" and the hood, matching the pictures in `docs/system-design/screens/`.

## Suggested order

1. Merge #42.
2. Mechanical rename of modules, app name and directories in one commit with no behavior change, so it reviews as a rename.
3. The items under "needs a decision".
4. Symbol, lockup, icons and copy.
5. CSS prefix, together with regenerating `tokens.css`.
6. Screen comparison against the pictures.


---
_Generated by [Claude Code](https://claude.ai/code)_
```

## Prerequisites

None
