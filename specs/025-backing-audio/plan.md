# Implementation Plan: Backing Audio by Link

**Branch**: `feature/025-backing-audio` (feature id `025-backing-audio`, backlog `003-exercise-material/005-backing-audio`) | **Date**: 2026-12-10 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/025-backing-audio/spec.md`

## Summary

Exercises gain an ordered list of up to 20 external audio items (https link, optional start/end
in minutes:seconds, optional name, type "Backing track" or "Reference"). They are added, typed and
removed in the exercise editor and saved with the exercise's explicit, all-or-nothing Save; the
practice session lists them and plays the selected one in an embedded player that honors the
interval, falls back to "Couldn't play here" + "Open in another tab", pauses video (and vice
versa) and drives the existing "mute metronome during media" switch. The library and editor
summary count the items, and ready-made plan copies carry them. The app is Phoenix 1.8 /
LiveView on Elixir 1.20.5, OTP 28.5 and Node 24.23 from `mise.toml`, with PostgreSQL 18 as compose
service `db`. The approach follows the 004 video-clips precedent end to end.

**Storage.** New child table `audio_items` mirroring `video_clips` (cascade delete, deferrable
position uniqueness, `CHECK`s on url, times, name and kind), written by `cast_assoc` inside the
existing optimistic-locked exercise update (R-01).

**Link and times.** One Elixir module `AudioLink` implements the "complete, secure link" grammar
with `URI.new/1` and derives the display domain; the schemaless `AudioInput` reuses `ClipTime`
for the minutes:seconds grammar. The add form and the Save changeset use the same functions, so
a bypassed form is refused on Save and by the database (R-02, R-03).

**Editor.** A server-rendered Audio section with its own outside-the-form `#audio-form`, draft
rows carried as hidden inputs inside `#exercise-form`: Save, Overwrite, recovery and the leave
guard work unchanged; `exercise_editor.ts` adds the audio tuples to the dirty check and computes
the summary material line client-side (R-04, R-05).

**Session.** The `day_blocks` payload carries each block's audio with its domain (R-06). A new
`assets/js/audio_player/` module group drives one `<audio preload="none">` element (no CORS
attribute, no Web Audio routing) through an adapter: nothing is requested before play, end is
enforced by `timeupdate` + a 100 ms poll, any browser error or 10 s without playback shows the
notice (R-07). `Material` pauses the other medium when one starts and reports combined playback
to the engine's mute (R-08).

No new Hex or npm dependency, no new job, no new service.

**Headless assumptions** (details in Complexity Tracking): Unicode hosts are refused rather than
converted to `xn--`; the material line is rebuilt from per-part catalog entries, so a lone
"Tablature" becomes lowercase "tablature"; design 03 § 15's "Open link" in the editor row and
the session "Open" button yield to the spec's clarifications.

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; TypeScript ~5.9 bundled by esbuild; Node 24.23.0. All versions come from `mise.toml` and are unchanged.

**Primary Dependencies**: Existing only — Phoenix 1.8, Phoenix LiveView (server-rendered forms, `push_event`, hooks with `phx-update="ignore"`), Ecto SQL (`has_many` + `cast_assoc`, check constraints), Jason, Gettext and the client catalog `assets/js/i18n` (`t`/`tn` with `Intl.PluralRules`); browser `HTMLAudioElement`; Vitest 3 with happy-dom; Playwright 1.65.2 (`@playwright/test` pinned to the image's 1.65.2) with `@axe-core/playwright`. Oban is present but unused here: nothing needs retry-until-confirmed (no server fact is produced by the player). `Req` is not used: the server never fetches the audio address.

**Storage**: PostgreSQL 18 as compose service `db` on `localhost:5432` with a `pg_isready` healthcheck (`docker compose up --wait` returns only when it accepts connections); `psql`, `pg_dump`, `pg_restore` via `docker compose exec db`. One migration creates `audio_items` ([data-model.md](./data-model.md) § 1). Backup/restore scripts unchanged (the new table is in the same database dump).

**Testing**: ExUnit (DataCase, ConnCase, LiveViewTest) against compose `db`; Vitest for `audio_model`, `audio_controller` (fake adapter + fake clock), and the extended `practice_material`, `practice_mute`, `practice_engine`, `exercise_editor`, `catalog` suites; Playwright 1.65.2 with axe against the `e2e` build (`scripts/e2e/start_prod.sh`), external audio hosts simulated with `page.route`. Entry point `scripts/check.sh`; `mix precommit` before handover ([quickstart.md](./quickstart.md)).

**Target Platform**: Linux container (`mix release`) on one node with managed PostgreSQL; desktop, tablet and phone browsers from 320 to 1920 points wide.

**Project Type**: Web application — the single Phoenix/LiveView project at the repository root, client TypeScript in `assets/`.

**Performance Goals**: Audio starts and stops within 1 s of the interval limits in ≥ 95% of attempts (SC-004; `timeupdate` ≤ 250 ms + 100 ms poll); add/remove/toggle is one LiveView round trip on a ≤ 20-row list; practice `load` grows by < 3 KB per block in the worst case (20 × ≤ 2,048-char URLs is the bound, typical < 1 KB); zero requests to the audio host before play.

**Constraints**: Explicit all-or-nothing Save with the stale-tab check; server refuses non-https and malformed links; owner check through the exercise; audio failures never touch timer/metronome (Principle I); one medium plays at a time; URL/name only as plain text, link opened only with `noopener noreferrer`; WCAG AA; only `--fm-*` tokens (Principle VIII); no inline scripts; URL and name never logged.

**Scale/Scope**: Constitution target of 1 node, ≤ 1,000 users, ≤ 100 concurrent; ≤ 20 audio items per exercise. This feature adds 1 migration; 3 new Elixir modules (`AudioItem`, `AudioLink`, `AudioInput`); 6 changed Elixir files (`Exercise`, `Exercises`, `Plans`, `ExerciseEditorLive`, `exercise_components.ex` — whose `exercise_row/1` is the only `material_text` caller — and `config.exs`); 4 new TS modules (`audio_player/{audio_model,controller,html_audio_adapter,view}.ts`); about 5 changed TS modules (`practice/material.ts`, `practice/engine.ts`, `practice/session.ts`, `exercise_editor.ts`, locales); about 45 catalog keys per locale; 6 Playwright specs.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Checked against constitution v1.4.2. Pre-research and post-design results are the same:
**PASS**, with no unjustified violations. Interpretations made headless are recorded in
Complexity Tracking.

**Principles**

- [x] **I. Practice never stalls.** The audio player is isolated in `Material` with guarded calls (as the clip player is); every failure (error event, rejected `play()`, offline, 10 s timeout) becomes a polite notice and never reaches the timer, metronome or outbox (R-07; contract P7; Playwright `audio-practice` asserts the timer keeps counting).
- [x] **II. Durable data on the server, timing and audio on the device.** Audio items are durable exercise data in PostgreSQL, written only through the scope-checked exercise save; playback control (start, end, poll, timeout) runs entirely on the device with no server round trip and produces no server fact (R-06, R-07); ownership via the owned-exercise query and own-plan blocks (FR-017).
- [x] **III. Timing and audio accuracy.** Audio start/stop within 1 s is the feature's limit (the video-clip rule extended by the spec): automated in Vitest with a fake media adapter and clock (contract P2–P6, including background return), plus a documented real-host measurement procedure of ≥ 10 runs (quickstart § 4) as pre-merge manual verification. The metronome's 5 ms rule is untouched: the audio element is not routed through the metronome's `AudioContext`, and mute uses the existing per-reason mute that keeps the beat grid (R-08).
- [x] **IV. Privacy and untrusted content.** No audio is received or stored; only https addresses pass `AudioLink` and the DB `CHECK`; URL, name and domain are rendered via HEEx escaping/`textContent`; the link opens only in a new tab with `noopener noreferrer` and is re-checked as `https:` before use as `src`/`href`; `"audio_items"`/`"audio"` added to `filter_parameters` and to the log sentinel test; Unicode hosts refused so look-alikes cannot disguise the source (R-02, R-10).
- [x] **V. Accessible and bilingual by construction.** Named controls naming the item, type and selection as text, `aria-pressed`/`aria-current`, errors tied to fields and announced, focus management on add/remove, 44-pt targets, 320–1920 layouts; every string (errors, types, interval words, plural "N audio", notice, switch label) in Gettext and the client catalog for EN and PT-BR (contracts/ui-audio.md; axe + keyboard Playwright).
- [x] **VI. Agnostic specs, technical decisions in the plan.** `spec.md` stays technology-free; choices are here and in research.md. Simplest fit: one table mirroring an existing one, the browser's own media element, no dependency, job or service (R-01, R-07).
- [x] **VII. Autonomous development by default.** Built by the autonomous tool; every FR and scenario maps to an ExUnit, Vitest or Playwright check (traceability below); real-host timing, real refusals, picture comparison and a screen-reader pass are listed as pre-merge manual verification (quickstart § 4), not tasks.
- [x] **VIII. Design system conformance.** Follows 03 § 15 (editor row, session row) and 04 "Audio that does not play"; selection is `bg.selected` + `accent.default` border; only existing `--fm-*` tokens (any missing size goes to `tokens.json` first, then both `tokens.css` copies); the two spec-driven deviations (no "Open link" in the editor row; embedded player instead of "Open" in the session) and the new states are documented in `03-domain-components.md` § 15 and `06-screens.md` in the same PR; Playwright layout spec at 320/1440 (R-12).

**Technology Stack**

- [x] **Backend.** Elixir + Phoenix; audio lives in the existing `Fretmonk.Exercises` context, payload and copy in `Fretmonk.Plans`.
- [x] **Database.** PostgreSQL 18 table + `CHECK`s. Full-text search N/A (gallery only, untouched).
- [x] **CRUD screens.** The exercise editor and library stay LiveViews; the Audio section is server-rendered LiveView markup.
- [x] **Practice engine.** The audio list and player are built by the existing TypeScript `PracticeEngine` hook's `Material` (`phx-update="ignore"`, `disconnected`/`reconnected` unchanged), no round trip per event.
- [x] **Metronome.** Unchanged Web Audio look-ahead scheduling; only the mute reason now also follows audio playback (`setMuted("media", …)`); no `setInterval` times clicks (the player's poll times player control only).
- [x] **Tuner, Recorder.** N/A — not built yet and untouched by this feature.
- [x] **Video.** YouTube IFrame Player API unchanged; the clip controller is only paused when audio starts (R-08).
- [x] **Offline queue (IndexedDB).** N/A — the player produces no practice facts; audio items are library data saved with the exercise.
- [x] **Tablature and fretboard editors.** N/A — untouched; the summary line still reports them.
- [x] **Music theory.** N/A — no theory involved.
- [x] **Background jobs.** Oban unchanged; N/A, nothing needs retry-until-confirmed.
- [x] **Identity.** The 002 `Scope` is reused; ownership comes from the exercise.
- [x] **Languages.** Server strings in Gettext (`priv/gettext` EN and pt_BR `.po`); client strings in `assets/js/i18n/locales/{en,pt-BR}.json` with plurals.
- [x] **Deployment.** One node + managed PostgreSQL; one additive migration; no runtime config.
- [x] **Library versions pinned in lockfiles.** `mix.lock`, `assets/package-lock.json`, `e2e/package-lock.json` unchanged.

**Development workflow and gates**

- [x] **Repository language en-US.** All artifacts in en-US; Portuguese only in catalogs.
- [x] **Tooling declared in `.autonomous.toml`.** Needs only the mise toolchains, Docker for `db` and the Playwright 1.65.2 browsers, all already declared.
- [x] **Spec Kit version, no `specify init --force`.** Untouched.
- [x] **Server domain logic has automated tests.** `AudioLink` table, `AudioInput` grammar, `AudioItem` changeset and DB constraints, save/stale/limit/ownership/cascade, list `audio_count`, `day_blocks` payload, ready-plan copy.
- [x] **Music-theory module and practice engine have client tests.** Practice engine: new `audio_model` and `audio_controller` suites plus extended `practice_material`, `practice_mute`, `practice_engine` covering the spec's US4 scenarios; music theory N/A (unchanged).
- [x] **Timing and audio limits demonstrated.** Vitest timing table (P2–P6) and the quickstart § 4 real-host measurement before merge.
- [x] **Manual verification outside tasks.** Real-host timing, real refusals, picture comparison and screen-reader pass listed under "Pre-merge manual verification" (quickstart § 4).
- [x] **PR review of accessibility, data exposure and design conformance.** Covered by axe/keyboard specs, ownership and log-sentinel tests, layout specs and the design-doc updates.

## Requirement traceability

| Requirement | Design | Verification |
|---|---|---|
| FR-001, US1-1..6, SC-001 | R-03, R-04 | LiveViewTest add flow; Playwright `audio-add` (scripted flow ≪ 30 s) |
| FR-002, US2-1/2/5, SC-002 | R-02 | ExUnit `audio_link_test` table; LiveViewTest forged hidden `http:` refused on Save; migrations test `CHECK`; Playwright `audio-errors` |
| FR-003, US2-3/4/6 | R-03 | ExUnit `audio_input_test`; Playwright errors keep typed values |
| FR-004 | R-01 | Schema has only url/start/end/name/kind/position; no upload endpoint |
| FR-005, US3-1 | R-04 | LiveViewTest toggle + save/reopen; Playwright `audio-manage` |
| FR-006, US3-3 | R-02, R-04 | ExUnit `domain/1`; LiveViewTest row texts (domain fallback, interval wording) |
| FR-007, US3-2 | R-01, R-04 | ExUnit 21 items refused; LiveViewTest limit note, remove order and focus |
| FR-008 | R-04 | ExUnit audio-only change stale; LiveViewTest Overwrite/Reload/recovery; Vitest dirty tuples; Playwright leave guard |
| FR-009, US5-1/2, SC-006 | R-05 | ExUnit `audio_count`; LiveViewTest material line EN/PT; Vitest summary line; Playwright `audio-summary` |
| FR-010 | R-10 | LiveViewTest/Vitest `<script>`-like name rendered as text; log sentinel |
| FR-011 | R-06 | ExUnit `day_blocks` audio; Vitest rows |
| FR-012, US4-1, SC-004 | R-07 | Vitest P1–P6; Playwright WAV plays/stops; manual real-host measurement |
| FR-013, US4-2/3/4, SC-005 | R-07, R-10 | Vitest P7, P12; Playwright HTML/404/abort notice and link attributes |
| FR-014, US4-5 | R-08 | Vitest `practice_mute`/`practice_engine`; Playwright `data-metronome-muted` |
| FR-014a | R-08 | Vitest P9; Playwright clip start pauses audio |
| FR-015, US4-6 | R-07 | Vitest P7 timer untouched; Playwright timer continues |
| FR-016, US5-3 | R-09 | ExUnit copy carries items, independent; duplicate keeps exercises |
| FR-017, SC-007 | R-06, data-model § 9 | ExUnit ownership (foreign exercise not found, foreign blocks excluded) |
| FR-018, SC-008 | R-12, contracts/ui-audio.md | `catalog_coverage_test`, Vitest catalog; Playwright axe, keyboard, 320/1920 layout |
| SC-003 | R-01 | ExUnit save/reopen equality of all fields and order |

## Project Structure

### Documentation (this feature)

```text
specs/025-backing-audio/
├── spec.md              # Feature spec (specify + clarify)
├── plan.md              # This file
├── research.md          # Phase 0 output (R-01 … R-12)
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/           # Phase 1 output
│   ├── exercises-context.md
│   ├── editor-form.md
│   ├── practice-audio.md
│   └── ui-audio.md
└── tasks.md             # Phase 2 output (/speckit-tasks, not created here)
```

### Source Code (repository root)

All directories already exist from 001–024 except `assets/js/audio_player/`. *(new)* marks files
this feature creates and *(changed)* marks files it modifies.

```text
config/config.exs                          # (changed) filter_parameters += "audio_items", "audio"
lib/fretmonk/
├── exercises.ex                           # (changed) preload audio_items, audio_count in list queries
├── exercises/
│   ├── exercise.ex                        # (changed) has_many :audio_items, audio_count virtual, put_audio_items
│   ├── audio_item.ex                      # (new) schema + changeset/3
│   ├── audio_link.ex                      # (new) validate/1, domain/1
│   └── audio_input.ex                     # (new) add-form changeset/apply
└── plans.ex                               # (changed) day_blocks with_audio; insert_copy copy_audio
lib/fretmonk_web/
├── components/exercise_components.ex      # (changed) audio_section, audio_row, summary line/rows, material_text/1
└── live/exercise_editor_live.ex           # (changed) audio assigns/events, save param, baseline, recovery
priv/
├── gettext/                               # (changed) default.pot, errors.pot, en + pt_BR .po
└── repo/migrations/                       # (new) <timestamp>_create_audio_items.exs
assets/
├── css/app.css                            # (changed) .audio-row, .audio-fields, .practice-audio* (tokens only)
├── js/audio_player/
│   ├── audio_model.ts                     # (new) pure interval/end/decide/display helpers
│   ├── controller.ts                      # (new) AudioController state machine
│   ├── html_audio_adapter.ts              # (new) <audio preload="none"> adapter
│   └── view.ts                            # (new) session rows, controls, failure notice
├── js/practice/material.ts                # (changed) audio part, single-medium rule, combined playback
├── js/practice/engine.ts                  # (changed) applyMediaMute
├── js/practice/metronome.ts               # (changed) mute reason "video" → "media"
├── js/practice/session.ts                 # (changed) PracticeBlock.audio
├── js/exercise_editor.ts                  # (changed) audioTuples dirty check, summary line + audio rows, audio:focus
├── js/i18n/locales/en.json, pt-BR.json    # (changed) audio.*, audio_player.*, material parts, switch label
└── test/                                  # (new) audio_model.test.ts, audio_controller.test.ts
                                           # (changed) practice_material, practice_mute, practice_engine,
                                           #           practice_metronome, exercise_editor, catalog
docs/system-design/
├── 03-domain-components.md                # (changed) § 15 built audio states and deviations
└── 06-screens.md                          # (changed) editor and session audio rows
test/
├── fretmonk/exercises/audio_link_test.exs, audio_input_test.exs   # (new)
├── fretmonk/exercises_test.exs, plans_test.exs, migrations_test.exs # (changed)
├── fretmonk/plans/copy_ready_plan_test.exs                         # (changed)
├── fretmonk_web/live/exercise_editor_live_test.exs, exercises_live_test.exs  # (changed)
├── fretmonk_web/exercise_components_test.exs, exercises_logging_test.exs, catalog_coverage_test.exs  # (changed)
└── support/exercises_fixtures.ex          # (changed) audio item attrs helper
e2e/
├── support/audio.ts                       # (new) WAV fixture + page.route helpers
└── tests/audio-{add,errors,manage,practice,summary,a11y,layout}.spec.ts  # (new)
```

**Structure Decision**: Keep the single Phoenix project at the repository root set up by 001.
Domain code goes into the existing `Fretmonk.Exercises` context (`lib/fretmonk/exercises/`), with
the practice payload and copy in `lib/fretmonk/plans.ex`. Web code goes into the existing
`lib/fretmonk_web/live/` and `lib/fretmonk_web/components/`. Client code goes into `assets/js/`:
a new `audio_player/` folder sits next to the existing `clip_player/`, `practice/`, `tablature/`
and `fretboard/`. Tests go into `test/`, `assets/test/` and `e2e/tests/`. No new top-level project
or service.

## Complexity Tracking

No constitution violation needs justification. This plan ran headless with no human to ask, so
its interpretations, assumptions and rejected alternatives are recorded here:

| Decision / assumption | Why | Simpler or alternative option rejected because |
|---|---|---|
| New `audio_items` table instead of a `jsonb` column (R-01) | Same shape as `video_clips` (ordered 0..20 list, cascade, count, copy); reuses the tested `cast_assoc` save/stale path | `jsonb` needs a second validation style and cannot reuse the clip editor pattern; a merged `media_items` table would rewrite 004's data |
| Unicode hosts refused; `xn--` hosts accepted; non-ASCII allowed in path/query (R-02) | Spec shows hosts in encoded form so look-alikes cannot disguise the source; no IDNA in the standard library | Adding `:idna` to convert hosts is a new dependency for a rare case; refusing all non-ASCII would reject legitimate file names |
| Link check only in Elixir (add form is a LiveView event) | The "client-side" add check and the Save check are the same function; no drift | A parallel TypeScript validator duplicates the grammar |
| Material line rebuilt from per-part catalog entries joined by a catalog separator (R-05); lone "Tablature" becomes "tablature" | A fourth part would need 16 combination keys × plural forms; per-part entries keep translations simple and the spec mandates the order | Keeping combination keys explodes the catalog; keeping the inconsistent capitalized lone part complicates the composition |
| Domain computed on the server for the payload (R-06) | One host-normalization implementation | A TS `new URL()` version can disagree with the Elixir parser |
| Plain `<audio>` element without `crossorigin`, not routed through Web Audio (R-07) | Cross-origin files without CORS still play; the metronome's `AudioContext` stays untouched | Web Audio routing outputs silence for non-CORS hosts; `fetch` + decode needs CORS and downloads the whole file first |
| 100 ms poll + `timeupdate` for end enforcement (R-07) | Keeps stop latency ≪ 1 s; times player control, not clicks, so the metronome stack rule is respected | Media fragments (`#t=`) handle the end inconsistently across browsers |
| Mute storage key kept (`…mute-video…`), only the label changes (R-08) | Spec: same switch, default and on-device storage | Renaming the key needs a migration for an invisible name |
| Editor row without "Open link"; session plays inline instead of an "Open" button (R-12) | Spec clarifications (editor list does not offer it; FR-012 embedded player) override design 03 § 15; documented in the same PR | Following the picture contradicts the spec |
| Playwright simulates audio hosts with `page.route` and a generated WAV (R-11) | Exercises the browser's real media pipeline offline and deterministically | A TLS fixture server adds a service; real hosts make CI flaky |
| Team templates carry no audio today; copy verified with a fixture template given audio rows (R-09) | Spec scope: template push format is not extended in this wave | Extending `templates.push` is out of scope |
