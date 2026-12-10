# Contract: Rename map and allowed exceptions

**Requirements**: FR-001, FR-009, FR-010, FR-016, FR-017, SC-001 | **Research**: [R-01](../research.md), [R-07](../research.md), [R-11](../research.md), [R-14](../research.md)

This is the external interface of the rename: every name a developer, operator, script or browser can observe, before and after.

## 1. Code and build identifiers

| Kind | Before | After |
|---|---|---|
| OTP app / Mix project | `:guitar_ritual`, `GuitarRitual.MixProject` | `:fretmonk`, `Fretmonk.MixProject` |
| Root modules | `GuitarRitual`, `GuitarRitualWeb` (and every `GuitarRitual.*` / `GuitarRitualWeb.*`) | `Fretmonk`, `FretmonkWeb` |
| Source dirs | `lib/guitar_ritual/`, `lib/guitar_ritual_web/`, `lib/guitar_ritual.ex`, `lib/guitar_ritual_web.ex` | `lib/fretmonk/`, `lib/fretmonk_web/`, `lib/fretmonk.ex`, `lib/fretmonk_web.ex` |
| Test dirs | `test/guitar_ritual/`, `test/guitar_ritual_web/` | `test/fretmonk/`, `test/fretmonk_web/` |
| Repo / PubSub | `GuitarRitual.Repo`, `GuitarRitual.PubSub` | `Fretmonk.Repo`, `Fretmonk.PubSub` |
| Telemetry | `guitar_ritual.repo.query.*` | `fretmonk.repo.query.*` |
| esbuild / Tailwind profiles | `guitar_ritual` | `fretmonk` |
| Live-reload patterns (`config/dev.exs`) | `lib/guitar_ritual_web/...` | `lib/fretmonk_web/...` |
| Release | `_build/<env>/rel/guitar_ritual`, `bin/guitar_ritual` | `_build/<env>/rel/fretmonk`, `bin/fretmonk` |
| Release overlays | `./guitar_ritual eval GuitarRitual.Release.migrate`, `./guitar_ritual start` | `./fretmonk eval Fretmonk.Release.migrate`, `./fretmonk start` |
| Container image | `guitar-ritual:<tag>` | `fretmonk:<tag>` |
| Image check container | `guitar-ritual-sim-check-<pid>` | `fretmonk-sim-check-<pid>` |
| npm package names (`assets/`, `e2e/` `package.json` + lockfiles) | `guitar-ritual*` | `fretmonk*` |
| Gettext domains | `default`, `errors` | unchanged |

## 2. Configuration and environment

| Kind | Before | After |
|---|---|---|
| Dev DB | `guitar_ritual_dev` | `fretmonk_dev` |
| Test DB | `guitar_ritual_test<MIX_TEST_PARTITION>` | `fretmonk_test<MIX_TEST_PARTITION>` |
| E2E DB | `guitar_ritual_e2e` | `fretmonk_e2e` |
| `scripts/db/*.sh` default `BACKUP_DATABASE` | `guitar_ritual_dev` | `fretmonk_dev` |
| Production DB | `DATABASE_URL` | `DATABASE_URL` (unchanged) |
| Team token env var | `GUITAR_RITUAL_TEAM_TOKEN` | `FRETMONK_TEAM_TOKEN` (no fallback; missing → `set FRETMONK_TEAM_TOKEN`) |
| Team token prefix | `grt_` | `grt_` (kept) |
| Session cookie | `_guitar_ritual_key` | `_fretmonk_key` |
| Theme visit cookie | `_gr_theme_visit` | `_fm_theme_visit` |
| Other env vars (`GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET`, `SECRET_KEY_BASE`, `PHX_HOST`, …) | unchanged | unchanged |

## 3. Styling

| Kind | Before | After |
|---|---|---|
| Custom properties | `--gr-*` (117 names) | `--fm-*` (same suffixes) |
| Utility classes | `gr-numeral`, `gr-media`, any `gr-` class | `fm-numeral`, `fm-media`, … |
| Symbol class | `pick-symbol` | `brand-symbol` |
| Token file header | `/* Guitar Ritual: tokens as custom properties.` | `/* Fretmonk: tokens as custom properties.` |
| SW cache | `gr-offline-v1` | `fm-offline-v1` |

`docs/system-design/tokens.css` and `assets/css/tokens.css` stay byte-identical.

## 4. Allowed exceptions to the acceptance search

Search: `git grep -inE "guitar.?ritual"` (tracked files only, so `deps`, `_build`, `node_modules` are excluded by `.gitignore`). `scripts/check_old_name.sh` fails on any match outside this list:

| # | Path pattern | Why |
|---|---|---|
| 1 | `docs/system-design/README.md`, `docs/system-design/05-brand.md` — historical "designed under the name Guitar Ritual" / "another product already uses Guitar Ritual" sentences | History of the rename (spec allowed exception 1) |
| 2 | `specs/autonomous/guitar-ritual/**`, and any line referencing the path `specs/autonomous/guitar-ritual/` (constitution, breakdown prompts, earlier specs) | Macro specification is out of scope (exception 2) |
| 3 | `specs/autonomous/ad-hoc/020-rename-the-application-to-fretmonk.md`, `specs/020-rename-the-application-to-fretmonk/**` | This feature must name the old product (exception 3) |
| 4 | `assets/js/practice/store.ts` `DB_NAME` line and its comment, and the test that guards it | IndexedDB keeper (exception 4) |
| 5 | `docs/operations/production-config.md` line with `ALTER DATABASE guitar_ritual_dev RENAME TO fretmonk_dev` | Developer data-keeping command (exception 5) |
| 6 | `assets/js/session_owner.ts`, `assets/js/practice/mute_preference.ts` — the single `LEGACY_KEY` constant each, with its comment; and their tests in `assets/test/` | FR-013 requires reading the old localStorage keys to migrate them; see Complexity Tracking in plan.md |
| 7 | `scripts/check_old_name.sh` itself (the pattern and allow-list) | The checker must contain the pattern |

The `--gr-` check (`git grep -nE -- "--gr-|(^|[^a-z_])gr-[a-z]"` over `assets lib test e2e docs/system-design`) allows only `gr-offline-v1` inside `assets/test/sw.test.ts` (it seeds the old cache).
