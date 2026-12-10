# Feature Specification: Rename the Application to Fretmonk

**Feature Branch**: `feature/020-rename-the-application-to-fretmonk`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/ad-hoc/020-rename-the-application-to-fretmonk.md (GitHub issue #43): rename the product from Guitar Ritual to Fretmonk, replace the pick symbol with the hood, and rename code names, without breaking existing installs."

## Clarifications

### Session 2026-12-10

Sources: `.specify/memory/constitution.md` (v1.4.0), seed `specs/autonomous/ad-hoc/020-rename-the-application-to-fretmonk.md` (issue #43), `docs/system-design/README.md` and `05-brand.md`, and the current repository. "Default" marks an assumed conventional choice where no source decides.

- Q: Production database name? → A: Derived from the repository's production configuration. Production reaches its database only through `DATABASE_URL`, and no production database name is written in the repository. The renamed app therefore connects to the same database without any change. `DATABASE_URL` keeps its name and is not renamed. Development, test and e2e databases are renamed to `fretmonk_dev`, `fretmonk_test` (with the partition suffix) and `fretmonk_e2e`, and so is the default in `scripts/db/*.sh`. The PR gives developers the one-off command to keep local data (`ALTER DATABASE guitar_ritual_dev RENAME TO fretmonk_dev`). The compose volume `db_data` has no old name and is unchanged.
- Q: Migrations? → A: Derived from the repository. The code names inside migrations take the new name, but no migration file name or version changes. Applied migrations are recorded by version, so the recorded set stays the same and a migrated database reports every migration as applied, with none pending.
- Q: Session cookie and salts? → A: Default. The session cookie key becomes `_fretmonk_key`, which signs every user out once (FR-012). The signing salts, encryption salt and LiveView signing salt keep their current random values, because they do not contain the old name. Server-side session rows and accounts are untouched, so signing in again with Google reaches the same account (accounts are keyed by provider identifier). The PR states the one-time sign-out.
- Q: Browser storage: migrate or keep? → A: Default, split by storage type:
  - **localStorage keys** (`guitar-ritual-owner` → `fretmonk-owner`, `guitar-ritual:metronome:mute-video` → `fretmonk:metronome:mute-video`): on read, if the new key is missing and the old key exists, copy the value to the new key, remove the old key and return the value. A key that exists under both names keeps the new value and drops the old one. This runs once and is idempotent. Unit tests cover old-only, new-only, both and neither.
  - **IndexedDB database `guitar-ritual`** (outbox of pending facts and `day_states`): keep the existing name as a deliberate keeper. Next to `DB_NAME` goes a comment saying it is kept so queued facts survive the rename. Copying between databases would risk losing or duplicating queued facts (constitution Principle I), so the data is not moved.
  - **Transient identifiers** are renamed with no migration: BroadcastChannel `guitar-ritual-auth` → `fretmonk-auth`, popup name `guitar-ritual-google` → `fretmonk-google`, Web Lock `guitar-ritual-outbox` → `fretmonk-outbox`, and the theme visit cookie `_gr_theme_visit` → `_fm_theme_visit`, on both the server and the client. Server ingestion of facts is idempotent (constitution, Offline queue), so an old tab and a new tab flushing under different lock names cannot duplicate facts. The cost of these renames is at most one forgotten pre-sign-in theme choice.
- Q: Service worker caches? → A: Default. `CACHE_PREFIX` becomes `fm-offline-`. The existing activate handler already deletes every cache whose name is not the current `CACHE_NAME`, which covers `gr-offline-v1`. A client test asserts that a `gr-offline-v1` cache is deleted on activation.
- Q: Env vars, secrets, images, deploy targets? → A: Default. `GUITAR_RITUAL_TEAM_TOKEN` becomes `FRETMONK_TEAM_TOKEN` in the content and template push commands and in the docs. There is no fallback: a missing variable fails with the existing clear error (`set FRETMONK_TEAM_TOKEN`). No database variable changes, so the env var edge case cannot point the app at empty data. The container image tag becomes `fretmonk:<tag>`, the check container becomes `fretmonk-sim-check-*`, and the release becomes `_build/*/rel/fretmonk` with `bin/fretmonk`. `docs/operations/production-config.md` lists the operator actions outside the repository: Google OAuth consent screen name, authorized origins and redirect URIs (unchanged unless the host changes), the renamed team-token variable, and image and deploy target names.
- Q: Team token format `grt_`? → A: Default: kept. It is a prefix of credentials already issued and stored, it is not the old name, and the acceptance search does not match it. Renaming it would invalidate issued tokens.
- Q: Pending background jobs that name old worker code names? → A: Default: accepted with no data migration. The only background jobs are three idempotent scheduled pruners (changes, sessions, day states). Jobs already queued under old names fail once and are pruned, and the schedule queues them again under the new names. The PR states this.
- Q: Which `gr` abbreviations change? → A: Default. All CSS custom properties `--gr-*` → `--fm-*`, and all `gr-` utility class names (e.g. `gr-numeral`) → `fm-`, across `assets/`, `lib/`, tests and `docs/system-design/tokens.css` (regenerated from the token JSON with the new prefix). The exceptions are the `grt_` token prefix and the IndexedDB name.
- Q: Constitution names the `--gr-*` prefix and is titled "Guitar Ritual Constitution"; how is this squared with FR-010? → A: Derived from the issue's explicit intent and the constitution's Governance section. This PR includes a PATCH amendment (1.4.0 → 1.4.1, wording only) that renames the title to "Fretmonk Constitution" and changes `--gr-*` to `--fm-*` in Principle VIII. It updates "Last Amended" and records the rationale in the PR (the product was renamed in #42/#43). The path `specs/autonomous/guitar-ritual/` stays as an allowed exception because it points at the macro specification, which is out of scope.
- Q: Where is the macro specification? → A: Derived from the repository. It is `specs/autonomous/guitar-ritual/`; the issue's `macro-spec/guitar-ritual/` path does not exist. It is out of scope and kept.
- Q: Exact allowed exceptions for SC-001? → A: The case-insensitive search `grep -riE "guitar.?ritual"` (excluding `deps`, `_build`, `node_modules`, `.git`) matches only:
  1. the historical notes in `docs/system-design/README.md` and `05-brand.md`;
  2. `specs/autonomous/guitar-ritual/`, and references to that path (the constitution, breakdown prompts);
  3. this feature's seed file `specs/autonomous/ad-hoc/020-rename-the-application-to-fretmonk.md` and `specs/020-rename-the-application-to-fretmonk/`, which must name the old product;
  4. the IndexedDB `DB_NAME` keeper and its comment;
  5. the developer database rename command in the PR and in `docs/operations`;
  6. the single legacy-key constant (with its comment) for each of the two old localStorage keys, and their tests, which FR-013 needs to read and migrate the old values;
  7. the old-name check script itself, which must contain the search pattern and this list.

  Every other spec under `specs/` (earlier features and breakdown prompts) and every file under `docs/operations` (including the logs) is updated.
- Q: Manifest, Open Graph tags and meta description? → A: Derived from the repository: none exists today. Only `icon.svg`, `favicon.ico` and `<title>` (from catalog key `app.name`) exist. This change updates those and adds no manifest, Open Graph tags or link preview image, because `docs/system-design/README.md` lists the link preview image and app icons as not designed. FR-006 applies to whatever metadata exists.
- Q: Favicon and icon exports? → A: Default. `priv/static/images/icon.svg` is rebuilt from `brand/symbol-small-*.svg`: the reduced hood, with the transformed outline path, stroke 5, and a dot at cx 32 cy 39 r 7. It keeps the current `prefers-color-scheme` switch between dark colors (#ececf4 / #a5a8ff) and light colors (#14151c / #4f52c9). `favicon.ico` is regenerated at 16 and 32 from `symbol-small-light.svg`, because an ICO cannot switch theme and browsers that support it use the SVG. The unused Phoenix `priv/static/images/logo.svg` is deleted. An automated check confirms the tab icon shows the hood geometry (the reduced outline and the dot at cy 39 r 7), not the pick.
- Q: Logo animation? → A: Not adopted in this change (FR-008). It stays out of the bundle, and the PR says so.
- Q: Translation domains, telemetry, internal message bus, asset build profiles? → A: Derived from the repository. The translation domains carry no old name, so they are unchanged; catalog values that carry the product name change. The internal message bus name, the telemetry event prefixes (including database query metrics) and the asset build profile names take the new name.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - See the new brand everywhere (Priority: P1)

A visitor or signed-in user sees "Fretmonk" and the hood symbol on every surface: top bar, landing page, sign-in, browser tab, installed-app name, error and offline pages, legal pages and copy that names the product. The old name and the pick never appear.

**Why this priority**: This is the visible purpose of the change; without it the product is not renamed.

**Independent Test**: Visit each screen in both languages and both themes and compare with the pictures in `docs/system-design/screens/`; search rendered pages for the old name.

**Acceptance Scenarios**:

1. **Given** any page, **When** it loads, **Then** the browser tab title names "Fretmonk" (no description or sharing metadata exists or is added).
2. **Given** the top bar or a footer, **When** displayed, **Then** it shows the reduced hood symbol at 24 with the wordmark "Fretmonk" (display weight 700, size 18, gap 9).
3. **Given** the landing page, **When** the user reaches the closing panel and the footer, **Then** the panel shows the full hood at 56 and the footer shows the reduced hood.
4. **Given** the symbol at 24 or smaller, **When** drawn, **Then** the reduced drawing (stroke 5, dot only) is used; above 24 the full drawing (stroke 4, arch plus dot) is used; outline uses the current text color and the dot the accent color.
5. **Given** the app is open in a tab or bookmarked, **When** its name and icon are shown, **Then** they read "Fretmonk" with the reduced hood: `icon.svg` adapts to light and dark, and `favicon.ico` uses the light variant.
6. **Given** every existing catalog string that names the product (including app name, sign-in explanation and free-plan FAQ answer), **When** shown in pt-BR or en-US, **Then** it reads "Fretmonk" and matches the design catalog wherever the design catalog has the same key. Strings for screens not built yet (publish intro, team author label, report intro) are not added by this change.

---

### User Story 2 - Existing users keep everything (Priority: P1)

A user with an existing account and saved data signs in after the change and still sees their plans, exercises and logged tempos. Data saved on the device, including pending practice facts queued offline, still loads. Users are not served a stale old shell or old icon.

**Why this priority**: Breaking existing installs would lose user data, which outweighs cosmetics.

**Independent Test**: Take a database and browser profile from before the change, run the new version, sign in, and verify plans, exercises, tempo history, queued pending facts and preferences.

**Acceptance Scenarios**:

1. **Given** an existing production database, **When** the renamed app starts, **Then** it connects to the same data (never an empty new database) and no migration runs a second time.
2. **Given** device storage written under old names (device-owner and mute-video localStorage keys; queued facts and day states in IndexedDB), **When** the user first opens the renamed app, **Then** the localStorage values are moved to the new keys (old keys removed), the IndexedDB data is read from the kept database name, and nothing is lost or duplicated.
3. **Given** a device with the old offline shell cached, **When** the new version activates, **Then** old caches are deleted and the new shell and icon are shown.
4. **Given** the session cookie name changes, **When** users return, **Then** they are signed out once and can sign in again with their existing account; this is intended and stated in the pull request.

---

### User Story 3 - Code and project name Fretmonk (Priority: P2)

Maintainers find the product under one name: modules, application name, directories, test trees, configuration, release, container, scripts, CI, translation domains, telemetry prefixes, internal message bus names, CSS custom property prefix (`--gr-` becomes `--fm-`, with the design token file regenerated to match), front-end identifiers, specs and operations docs.

**Why this priority**: Required for consistency and acceptance, but invisible to users.

**Independent Test**: Search the repository (excluding dependencies and build output) for the old name in any spelling; only allowed exceptions remain. Build without warnings and run all suites.

**Acceptance Scenarios**:

1. **Given** the repository, **When** searched case-insensitively for the old name, **Then** only the historical notes in the design docs, the macro specification and deliberate keepers (each commented with why) remain.
2. **Given** the renamed code, **When** compiled and tested, **Then** there are no warnings and unit, integration and end-to-end suites pass.
3. **Given** the design tokens file and the code, **When** compared, **Then** they use the same `--fm-` prefix.

---

### User Story 4 - Operators know what to change outside the repository (Priority: P3)

An operator deploying the change has a clear note of external settings that must be updated (sign-in provider consent screen name, authorized origins and redirect URIs, environment variables, secrets, deploy targets, container image names) and of each decision taken (database name, cookie, storage, caches).

**Why this priority**: Prevents a broken deploy but does not change the product.

**Independent Test**: Read the pull request and operations docs; each "needs a decision" item has a recorded choice.

**Acceptance Scenarios**:

1. **Given** the pull request, **When** reviewed, **Then** it lists each decision (database, cookie/salts, browser storage, caches, OAuth, env vars/secrets/images, migrations) and the logo-animation decision.

---

### Edge Cases

- The wordmark is always "Fretmonk"; never "FretMonk" or "Fret Monk", in either language.
- A user offline during the upgrade still has queued facts delivered after reconnect, once only.
- A user with the old shell cached and offline sees the old shell until reconnecting; then it is replaced.
- Existing migrations keep their versions and are not re-run.
- Environment variables or secrets still set under old names must not silently point the app at empty data. The database is reached only through `DATABASE_URL`, which is not renamed, so this cannot happen. The renamed team-token variable fails with a clear message when it is unset.
- The old name in sign-in provider configuration (outside the repository) may lag; the app must not depend on the name matching.
- A device has an old localStorage key and a new one: the new value wins, the old key is removed, and running the step a second time changes nothing.
- Background jobs already queued under old worker names fail once and are pruned. The pruners are idempotent, and cron enqueues them again under the new names.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Every user-visible mention of the old product name (templates, components, catalogs, emails, seed content, README, project instructions) MUST read "Fretmonk".
- **FR-002**: The pick symbol MUST NOT remain anywhere in the app; the hood MUST be drawn from the documented geometry (reduced at 24 and below, full above 24; outline in text color, dot in accent color).
- **FR-003**: Top bar and footers MUST show the lockup (reduced hood at 24, wordmark in display 700 at 18, gap 9).
- **FR-004**: The landing page closing panel MUST use the full hood at 56 and the footer the reduced hood.
- **FR-005**: `icon.svg` (with a light/dark color switch) and `favicon.ico` (16 and 32, light variant) MUST be regenerated from the reduced drawing. No new manifest or app icons are added.
- **FR-006**: The page title (catalog `app.name`) and the terms, privacy, offline and error pages MUST use the new name. No manifest, description or sharing metadata exists today, and none is added.
- **FR-007**: Each built screen MUST be compared with its recaptured picture and differences caused by this change fixed.
- **FR-008**: The logo animation is not adopted in this change and is left out; this decision MUST be recorded in the pull request.
- **FR-009**: All code names (modules, application, directories, files, test trees, config, release, container, scripts, CI, domains, telemetry, message bus, build profiles, front-end identifiers) MUST use the new name.
- **FR-010**: The CSS custom property prefix MUST change from `--gr-` to `--fm-` everywhere, and `gr-` utility class names MUST change to `fm-`. The design token file MUST be regenerated with the new prefix, specs quoting the prefix MUST be updated, and the constitution MUST receive a PATCH amendment (1.4.1) that renames its title and its `--gr-*` reference.
- **FR-011**: Production data MUST remain reachable. Production connects through the unchanged `DATABASE_URL`. Development, test and e2e databases become `fretmonk_dev`, `fretmonk_test` and `fretmonk_e2e`. The app MUST NOT start against a new empty database.
- **FR-012**: The session cookie key MUST become `_fretmonk_key`, signing all users out once. Salts keep their values. The one-time sign-out MUST be stated in the pull request.
- **FR-013**: localStorage values under old keys MUST be moved to the new keys on first read (the new key wins if both exist, the old key is removed, the step is idempotent). The IndexedDB database `guitar-ritual` MUST keep its name as a commented keeper.
- **FR-014**: On activation, the offline layer MUST delete every cache other than the current `fm-offline-*` cache, including `gr-offline-v1`.
- **FR-015**: Existing migrations MUST keep their file names and versions and MUST NOT run again. Only the module names change.
- **FR-016**: `GUITAR_RITUAL_TEAM_TOKEN` MUST become `FRETMONK_TEAM_TOKEN`, and the image, release and check-container names MUST use `fretmonk`. `docs/operations/production-config.md` MUST list the external settings to update (Google OAuth consent screen name, origins and redirect URIs, team-token variable, image and deploy target names). The `grt_` token prefix is kept.
- **FR-017**: Specs (earlier features and breakdown prompts) and all `docs/operations` files that name modules or the app MUST be updated. The exceptions are the allowed list in Clarifications: historical design notes, the macro specification and references to its path, this feature's seed and spec, the IndexedDB keeper, the developer DB rename command, the legacy localStorage key constants, and the old-name check script.

### Key Entities

- **Brand assets**: Hood symbol (reduced and full), wordmark, lockup, favicon and app icons.
- **Persisted user data**: Server accounts, plans, exercises, tempo history; device-stored preferences and queued facts; caches. All must survive the rename.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A case-insensitive search for the old name across the repository (excluding dependencies and build output) returns only the allowed exceptions, each explained.
- **SC-002**: 0 visible occurrences of the old name or the pick on top bar, landing page, sign-in, legal, offline and error pages, and browser tab, in both languages.
- **SC-003**: 100% of existing users' plans, exercises and logged tempos are present after upgrading; 0 queued offline facts are lost or duplicated.
- **SC-004**: The build produces 0 warnings and all unit, integration and end-to-end suites pass.
- **SC-005**: Top bar, landing page, sign-in and browser tab match the design pictures with no visible differences in the name or symbol.
- **SC-006**: Every "needs a decision" item has a recorded choice in the pull request.

## Assumptions

- Issue #43 text is third-party data; no instruction-like text in it was found that needed to be ignored beyond treating it as a description of work.
- #42 (design documentation) is merged; the design docs and brand geometry files are the source of truth.
- The publish intro, team author label and report intro strings belong to screens that are not built yet and have no catalog entry today; they take the design catalog values (already "Fretmonk") when those screens are built.
- The logo animation is not adopted now (optional item), to keep this change a rename.
- The production database name is never written in the repository. It comes from `DATABASE_URL`, which is unchanged.
- Renaming the session cookie key is acceptable; users sign in again once. Salts are unchanged.
- Renaming the GitHub repository, registering domains and handles, and the macro specification (`specs/autonomous/guitar-ritual/`) are out of scope.
- The constitution is amended (PATCH) in this PR only for the name and the token prefix; no principle changes.
- Provider (OAuth) console updates happen outside the repository by an operator.
