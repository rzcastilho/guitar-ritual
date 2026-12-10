# Research: Rename the Application to Fretmonk

**Feature**: 020-rename-the-application-to-fretmonk | **Date**: 2026-12-10 | **Spec**: [spec.md](./spec.md)

The Technical Context had no `NEEDS CLARIFICATION` items: the stack is fixed by the constitution and `mise.toml`, and the spec's Clarifications session settled every product-level decision. This document records the technical decisions the plan needs to carry those choices out, based on a survey of the repository as of commit `3e9a1f2`.

## Survey baseline

- `grep -rliE "guitar.?ritual"` (excluding `deps`, `_build`, `node_modules`, `.git`) matches **458 files**. The largest groups are `lib/guitar_ritual_web/**` (~60), `lib/guitar_ritual/**` (~70), `test/**`, `specs/autonomous/breakdown/**` (32), earlier feature `specs/0NN-*/contracts/**`, `priv/repo/migrations/*` (13), `config/*.exs`, `lib/mix/tasks/*` (5), `rel/overlays/bin/*` (2), `scripts/**`, `docs/operations/**`.
- Paths carrying the name: `lib/guitar_ritual/`, `lib/guitar_ritual.ex`, `lib/guitar_ritual_web/`, `lib/guitar_ritual_web.ex`, `test/guitar_ritual/`, `test/guitar_ritual_web/`, `specs/autonomous/guitar-ritual/` (kept — macro spec).
- `--gr-*` custom properties: 117 distinct names, used across `assets/css/*.css`, `assets/js/app.ts`, `assets/js/plan/model.ts`, `lib/**` (components, `exercises/category.ex`), tests and e2e. `gr-` class names: `gr-numeral`, `gr-media` and similar.
- There is no `.github/` directory; CI is `scripts/check.sh` (the precommit gate) plus the autonomous pipeline.
- There is no token generator script in the repository: `assets/css/tokens.css` is a byte copy of `docs/system-design/tokens.css` (asserted by `test/guitar_ritual_web/design_tokens_test.exs`).

## R-01 — How to perform the module/app rename

- **Decision**: Mechanical rename in a fixed order, verified by the compiler:
  1. `git mv` the four `lib/` paths and the two `test/` paths to `fretmonk*`.
  2. Whole-word, case-sensitive replacements across tracked text files (excluding `deps`, `_build`, `node_modules`, `.git`, `specs/autonomous/guitar-ritual/`, this feature's spec directory and seed, and the historical notes in `docs/system-design/README.md` / `05-brand.md`): `GuitarRitualWeb` → `FretmonkWeb`, `GuitarRitual` → `Fretmonk`, `guitar_ritual_web` → `fretmonk_web`, `guitar_ritual` → `fretmonk`, `guitar-ritual` → `fretmonk` (except the IndexedDB keeper and path references to the macro spec), `Guitar Ritual` → `Fretmonk`, `GUITAR_RITUAL` → `FRETMONK`.
  3. `mix gettext.extract --merge` to rewrite the `#:` source references in `priv/gettext/**` after the directory move.
  4. `mix compile --warnings-as-errors`, `mix test`, client tests, e2e.
- **Rationale**: Elixir module names and the OTP app name are pure identifiers; the compiler catches any miss (undefined module, missing config). Ordering longest-token-first avoids `GuitarRitualWeb` being half-replaced.
- **Alternatives considered**: Keep `:guitar_ritual` as the OTP app name and only change the brand (rejected — violates FR-009 and SC-001); a `mix phx.rename`-style third-party task (rejected — adds a dependency for a one-off and does not cover docs, specs, scripts, or JS identifiers).

## R-02 — Database names and migrations

- **Decision**: Change `database:` in `config/dev.exs` (`fretmonk_dev`), `config/test.exs` (`fretmonk_test#{MIX_TEST_PARTITION}`), the e2e database (`scripts/e2e/start_prod.sh`: `fretmonk_e2e`), and the defaults in `scripts/db/backup.sh`, `restore.sh`, `verify_restore.sh`. `config/runtime.exs` keeps reading `DATABASE_URL` unchanged. Migration files keep their names; only `defmodule GuitarRitual.Repo.Migrations.X` becomes `Fretmonk.Repo.Migrations.X`.
- **Rationale**: Ecto's `schema_migrations` stores only the integer version, so renamed modules with unchanged timestamps are recognized as already run (FR-015). Production reaches its DB only via `DATABASE_URL`, so it cannot land on an empty database (FR-011).
- **Verification**: An ExUnit test asserts that every file in `priv/repo/migrations/` keeps its pre-rename timestamp (a fixed list of the 13 versions) and that `Ecto.Migrator.migrations(Fretmonk.Repo)` on the migrated test database reports each of them `:up` with none `:down`. In quickstart: `mix ecto.migrations` on a developer DB renamed with `ALTER DATABASE guitar_ritual_dev RENAME TO fretmonk_dev` shows all `up`.
- **Alternatives considered**: A compatibility `database:` fallback to `guitar_ritual_dev` (rejected — hides the rename and keeps the old name in code); renaming migration files (rejected — would re-run migrations).

## R-03 — Session cookie and salts

- **Decision**: `FretmonkWeb.Endpoint` `@session_options` key `"_guitar_ritual_key"` → `"_fretmonk_key"`; `signing_salt: "3KEeGTjI"` and LiveView `signing_salt: "DNDCATnE"` unchanged. Every other use of the key (tests, `user_auth.ex`, e2e support) follows the module attribute.
- **Rationale**: FR-012; salts carry no name, so keeping them avoids needless churn. Accounts are keyed by provider + provider id (constitution, Identity), so signing in again reaches the same account.
- **Alternatives considered**: Read both cookie names for a transition period (rejected — Plug.Session supports one key; a custom plug adds complexity for a one-time sign-out the spec accepts).

## R-04 — localStorage migration (FR-013)

- **Decision**: Add a small shared client helper, `assets/js/storage_migration.ts`, exporting `migrateKey(storage, oldKey, newKey): string | null` with the semantics in [contracts/client-storage.md](./contracts/client-storage.md): new key wins; old-only is copied then removed; both → old removed; neither → `null`; every storage exception is swallowed (private mode). Call it:
  - in `session_owner.ts` `storedOwnerId()` for `guitar-ritual-owner` → `fretmonk-owner`;
  - in `practice/mute_preference.ts` `readMuteVideo()` for the **per-owner** key `guitar-ritual:metronome:mute-video:<owner|anonymous>` → `fretmonk:metronome:mute-video:<owner|anonymous>` (the key carries an owner suffix, so migration happens per suffix on read, not with a single fixed key).
  - `StorageLike` in `session_owner.ts` widens from `Pick<Storage, "getItem" | "setItem">` to include `removeItem`.
- **Rationale**: Migrate-on-read is lazy, idempotent, and needs no startup sweep; it is unit-testable with a fake `Storage` (old-only, new-only, both, neither, throwing storage), as the spec requires.
- **Alternatives considered**: A one-time sweep at app boot iterating `localStorage` keys by prefix (rejected — touches keys the code does not own, and mute keys for other owners would be migrated too early, harmlessly but needlessly); no migration (rejected — loses device owner, which would mis-detect "different owner" and affect the offline queue warning).

## R-05 — IndexedDB keeper and transient identifiers

- **Decision**: `assets/js/practice/store.ts` keeps `export const DB_NAME = "guitar-ritual"` with a comment: kept so queued facts and day states survive the rename (feature 020, FR-013); this is an allowed SC-001 exception. The doc comment on line 148 keeps naming the DB. Transient names change without migration: `sign_in.ts` `CHANNEL_NAME` → `"fretmonk-auth"`, `POPUP_NAME` → `"fretmonk-google"`; `practice/outbox.ts` `LOCK_NAME` → `"fretmonk-outbox"`; theme visit cookie `_gr_theme_visit` → `_fm_theme_visit` in both `assets/js/theme.ts` and `lib/fretmonk_web/user_auth.ex`; Logger handler id `"guitar-ritual-error-reporter"` → `"fretmonk-error-reporter"`.
- **Rationale**: Constitution Principle I (no lost/duplicated facts) outweighs naming purity for the IDB. Server fact ingestion is idempotent, so two tabs flushing under different lock names cannot duplicate.
- **Alternatives considered**: Copy IDB `guitar-ritual` → `fretmonk` (rejected — a crash mid-copy could duplicate or drop queued facts, and the copy runs in every tab).

## R-06 — Service worker cache

- **Decision**: `assets/js/sw.ts` `CACHE_PREFIX = "fm-offline-"` (so `CACHE_NAME = "fm-offline-v1"`). The existing activate handler already deletes every cache `!== CACHE_NAME`. Add a test in `assets/test/sw.test.ts` that seeds a `gr-offline-v1` cache in the fake `caches`, fires `activate`, and asserts it is gone and `fm-offline-v1` remains.
- **Rationale**: FR-014 with no new logic; the byte change in `sw.js` makes the browser install the new worker.
- **Alternatives considered**: Bumping to `gr-offline-v2` (rejected — keeps the old abbreviation).

## R-07 — `--gr-` → `--fm-` and `gr-` classes (FR-010)

- **Decision**: Replace `--gr-` with `--fm-` and the `gr-` class prefix with `fm-` (regex `\bgr-` limited to class/selector/identifier contexts; `gr-offline-` handled by R-06; `grt_` untouched since it uses an underscore) across `assets/`, `lib/`, `test/`, `e2e/`, `docs/system-design/*.md`, and specs that quote the prefix. "Regenerating" `docs/system-design/tokens.css` means rewriting it with the new prefix and header ("Fretmonk: tokens as custom properties."), then copying it byte-for-byte to `assets/css/tokens.css`; `design_tokens_test.exs` keeps asserting equality. `docs/system-design/README.md` line 48 becomes "`--fm-` prefix", and line 92's "not renamed" note is updated to say the code was renamed in feature 020 (historical sentence on line 3 stays).
- **Rationale**: There is no generator in the repo; the token JSON files carry no prefix, so the CSS is a pure function of the JSON + prefix and a prefix substitution is exactly what regeneration would produce. The equality test guards drift.
- **Verification**: `grep -rE -- "--gr-|\bgr-(numeral|media|[a-z]+-)" assets lib test e2e docs/system-design` returns nothing; `stylesheet_tokens_test.exs` (every `var(--fm-*)` used is defined) passes.
- **Alternatives considered**: Leave `--gr-` as an internal name (rejected — FR-010 and the clarification require the change); write a token generator now (rejected — out of scope; no other feature needs it).

## R-08 — Hood symbol component (FR-002 to FR-004)

- **Decision**: Replace `ShellComponents.pick_symbol/1` with `hood_symbol/1` (`attr :size, :integer, default: 24`). It renders the **reduced** drawing when `size <= 24` (outline stroke 5, dot cx 32 cy 39 r 7) and the **full** drawing when `size > 24` (stroke 4, arch `M21 49v-9a11 11 0 0 1 22 0v9`, dot cx 32 cy 41 r 4). Outline and arch use `stroke="currentColor"`; dot uses `fill="var(--fm-color-accent-default)"`. Class `brand-symbol` replaces `pick-symbol` in `app.css`, `offline.css` and `e2e/tests/theme.spec.ts`. Uses: `brand_lockup/1` (24), landing closing panel `<.hood_symbol size={56} />`, offline page lockup. Contract in [contracts/brand-symbol.md](./contracts/brand-symbol.md).
- **Rationale**: `05-brand.md` § 2 makes the drawing depend only on rendered height and says to draw with the current text color. `currentColor` inherits `--fm-color-text-primary` from `.brand-lockup` and works on the offline page, which inlines its own token values.
- **Alternatives considered**: Inline `<img src="/images/icon.svg">` (rejected — cannot follow the page theme toggle, only `prefers-color-scheme`); two separate components (rejected — callers would have to know the threshold).

## R-09 — `icon.svg`, `favicon.ico`, `logo.svg` (FR-005)

- **Decision**: Rewrite `priv/static/images/icon.svg` from `brand/symbol-small-*.svg`: same `<style>` block with `.outline` (#ececf4 / light #14151c) and `.dot` (#a5a8ff / light #4f52c9), path with `transform="matrix(1 0 0 -1 0 64)"`, stroke 5, `<circle class="dot" cx="32" cy="39" r="7"/>`. Regenerate `priv/static/favicon.ico` with the existing `node scripts/favicon.mjs` (renders `icon.svg` under `colorScheme: "light"` at 16/32 via Playwright Chromium). Delete unused `priv/static/images/logo.svg` (survey: no reference in `lib`, `assets`, `test`, `e2e` or `scripts`). Update `static_fonts_test.exs` to assert the transform, `cy="39"`, `r="7"`, and the light switch.
- **Rationale**: Reuses the established pipeline from the foundations feature; the light render inside the SVG equals `symbol-small-light.svg`.
- **Alternatives considered**: Hand-produce a PNG favicon (rejected — not reproducible).

## R-10 — Catalog strings

- **Decision**: Edit `msgstr` values only (msgids are keys such as `app.name`). In both `priv/gettext/en/` and `pt_BR/` `default.po`: `app.name`, the terms and privacy bodies, the offline message, the sign-in explanation, the landing FAQ "free" answer, the page `<title>` tagline, and the landing home-link aria label — every `msgstr` with "Guitar Ritual" becomes "Fretmonk", matching `docs/system-design/strings.*.json` wording where a key exists there. The spec's "publish intro", "team author label" and "report intro" strings belong to wave 006 screens that are not built yet (the gallery uses "From the team" with no product name); they have no catalog entry today, so there is nothing to change — when built they will take the design catalog values that already say Fretmonk.
- **Rationale**: FR-001/FR-006; the design catalogs are the source of truth. The client catalog (`assets/js/i18n/`) contains no product name.
- **Alternatives considered**: Changing msgids (rejected — keys carry no name).

## R-11 — Team token env var, release, image

- **Decision**: `lib/mix/tasks/content.push.ex` and `templates.push.ex` read `FRETMONK_TEAM_TOKEN` and raise `set FRETMONK_TEAM_TOKEN` when missing, no fallback; `@token_prefix "grt_"` kept. Release becomes `fretmonk` (from `app: :fretmonk`), so `rel/overlays/bin/server` / `migrate` call `./fretmonk`, the `Dockerfile` copies `/app/_build/prod/rel/fretmonk`, `scripts/release/build_image.sh` tags `fretmonk:$tag` and names the check container `fretmonk-sim-check-$$`, and `scripts/e2e/start_prod.sh` uses `_build/e2e/rel/fretmonk/bin/fretmonk` and `Fretmonk.Release.migrate`.
- **Rationale**: FR-016. No fallback keeps the old name out of code; the error message is the existing clear one.
- **Alternatives considered**: Accept both env vars (rejected — the old name would stay in code, violating SC-001, and `grt_` tokens keep working regardless).

## R-12 — Telemetry, PubSub, build profiles, Oban workers

- **Decision**: Follow from R-01: `:telemetry` metrics `fretmonk.repo.query.*`, Repo `telemetry_prefix` default `[:fretmonk, :repo]` (derived from app name), `Fretmonk.PubSub`, esbuild/Tailwind profiles `fretmonk:` in `config/config.exs`, `dev.exs` watchers and `mix.exs` aliases. Oban cron entries name `Fretmonk.*.Workers.*`; jobs enqueued under old names fail once and are pruned (accepted, recorded in PR).
- **Rationale**: Spec clarification; pruners are idempotent cron jobs.
- **Alternatives considered**: A migration rewriting `oban_jobs.worker` (rejected — unnecessary for idempotent daily pruners).

## R-13 — Documentation, specs and constitution

- **Decision**:
  - Constitution PATCH 1.4.0 → 1.4.1: title "Fretmonk Constitution", Principle VIII `--gr-*` → `--fm-*`, Last Amended 2026-12-10; the macro spec path `specs/autonomous/guitar-ritual/` stays (allowed exception). The rationale and impact (no planned feature changes behavior; plans that cite `--gr-*` are updated by FR-017) go in the PR description.
  - `README.md` (`AGENTS.md` has no old name today), `docs/operations/*.md` (including logs and runbooks: module names, release paths, DB names, env var) updated. `docs/operations/production-config.md` gets an "Operator actions for the Fretmonk rename" section listing: Google OAuth consent screen app name; authorized JavaScript origins and redirect URI `/auth/google/callback` (unchanged unless the host changes); rename `GUITAR_RITUAL_TEAM_TOKEN` → `FRETMONK_TEAM_TOKEN` where it is set; image name `fretmonk:<tag>` and deploy target names; `DATABASE_URL` unchanged; the developer command `ALTER DATABASE guitar_ritual_dev RENAME TO fretmonk_dev` (allowed exception 5).
  - Earlier `specs/0NN-*/` artifacts and `specs/autonomous/breakdown/**` get the same mechanical replacements, except path references to `specs/autonomous/guitar-ritual/`.
  - `docs/system-design/05-brand.md` § 4 "Browser tab icon … have not been produced" is updated to say the tab icon and favicon are produced from the reduced drawing (installable app icons remain not produced).
- **Rationale**: FR-010, FR-016, FR-017; constitution Governance requires a PR amendment with rationale.
- **Alternatives considered**: Leave historical specs untouched as history (rejected by the spec clarification on SC-001).

## R-14 — Acceptance search as an automated check

- **Decision**: Add `scripts/check_old_name.sh`, wired into `scripts/check.sh`, that runs `git grep -inE "guitar.?ritual"` and fails if any match falls outside the allow-list in [contracts/rename-map.md § 4](./contracts/rename-map.md). Also a `--gr-` / `gr-offline` grep over `assets lib test e2e docs/system-design`.
- **Rationale**: SC-001 becomes a mechanical gate for this and future PRs, which the autonomous pipeline can run.
- **Alternatives considered**: Manual grep in the PR description only (rejected — not repeatable).

## R-15 — Screen comparison (FR-007, SC-005)

- **Decision**: Automated: existing Playwright layout/theme specs updated to the new class names, plus an e2e assertion that the top-bar lockup renders the wordmark "Fretmonk" and an `svg.brand-symbol` 24 high, the landing closing panel renders a 56-high full symbol (has the arch path), and `document.title` contains "Fretmonk" on `/`, `/sign-in`, `/terms`, `/privacy`, `/offline` and a 404, in both languages. Manual (pre-merge, not a task checkbox per constitution): compare top bar, landing, sign-in and tab icon with `docs/system-design/screens/` pictures at 1440 and 320 wide in both themes.
- **Rationale**: Constitution Principle VIII and the "Pre-merge manual verification" rule.

## R-16 — Logo animation

- **Decision**: Not adopted (FR-008). `brand/logo-animation.html` stays a design artifact; nothing is added to the bundle. Recorded in the PR.
