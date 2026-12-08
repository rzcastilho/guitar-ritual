# Implementation Plan: Video Clip Player

**Branch**: `feature/007-clip-player` (feature id `007-clip-player`) | **Date**: 2026-12-08 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/007-clip-player/spec.md`

## Summary

Show an exercise's YouTube clips (004) in the practice session and let the author preview them in
the exercise editor, with one device-side player that enforces each clip's start, end and loop
within 1 s, offers play/pause, back to start, loop override, speed 0.5×/0.75×/1× and "Open on
YouTube", and degrades to plain-language failure messages without ever stalling the session.

Server: the only change is that `Plans.day_blocks/2` returns each block's `exercise_id` and
ordered `clips` (one extra query, no N+1), so the existing `load`/`load_day` replies carry the
material; nothing is persisted and no new event or fact exists (R-08, contracts/
practice-protocol-delta.md). The editor's clip rows gain a "Preview" button and an ignored
`#clip-preview` hook container (R-11).

Client: a new `assets/js/clip_player/` package — pure `clip_model.ts` (effective end, elapsed,
`decide()` loop/finish/to-start, `watchUrl`), `ClipController` over a `VideoAdapter` seam with an
injected clock (R-04, R-05), a lazy single-injection IFrame API loader with a 10 s timeout (R-01,
R-06), the YouTube adapter on the privacy-enhanced host (R-02), and the DOM view. Limits are kept
by a 250 ms visible-tab watchdog plus `endSeconds`/`ENDED` events and an immediate check on
returning to the foreground (R-03). The practice engine's `render()` is refactored to stable
slots so the iframe is never re-created by timer re-renders; a `Material` class owns the
persistent `#practice-material` section, stops playback on block change/summary/leave (R-07,
R-17). The 1 s limits are verified by Vitest with a simulated player and clock, by Playwright with
a fake IFrame API injected through `page.route`, and by a documented real-platform measurement
(R-15, R-16).

**Headless assumptions** (no human to ask; recorded with rejected alternatives in Complexity
Tracking): privacy-enhanced `youtube-nocookie.com` host; error code `2` counts as "unavailable";
the IFrame API script is injected at runtime by `app.js` code (not a layout tag); the player's
English texts ship in real catalogs (`en.json`, `priv/gettext/en`) next to pt-BR (FR-015, R-14).

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; TypeScript ~5.9 bundled by esbuild; Node 24.23.0 — all from `mise.toml` (unchanged).

**Primary Dependencies**: Existing only — Phoenix ~> 1.8, Phoenix LiveView ~> 1.1 (hooks, `phx-update="ignore"`), Ecto SQL + Postgrex, Gettext, Oban (untouched by this feature). Client platform APIs: YouTube IFrame Player API (`https://www.youtube.com/iframe_api`, loaded at runtime, constitution stack row "Video"), `MutationObserver`, Page Visibility API; existing `i18n/catalog.ts`, `practice/timer.ts` `Clock`. No new Hex or npm packages (R-18).

**Storage**: PostgreSQL 18 (compose service `db`, `localhost:5432`, `pg_isready` healthcheck so `docker compose up --wait` returns once it accepts connections; `psql`/`pg_dump`/`pg_restore` via `docker compose exec db`). Reads existing `video_clips`; **no migration**. Player state lives only in memory on the device ([data-model.md](./data-model.md) § 3).

**Testing**: ExUnit (DataCase for `Plans.day_blocks/2` clips + ownership, LiveViewTest `render_hook` for `load` replies and editor preview markup, catalog coverage) against compose `db`; Vitest + happy-dom with `FakeVideo` adapter and fake clock for `clip_model`, `ClipController`, `youtube_api`, `practice/material`, `practice/engine`, `clip_preview`; Playwright 1.65.2 (`@playwright/test` pinned to `1.65.2`) + `@axe-core/playwright` against the `MIX_ENV=e2e` build with a fake IFrame API fulfilled via `page.route` and `page.clock`; opt-in real-platform spec for the Principle III measurement. Single entry point `scripts/check.sh`; `mix precommit` before handover ([quickstart.md](./quickstart.md)).

**Target Platform**: Same as 001–006 — Linux container (`mix release`) on one node + managed PostgreSQL; current desktop, tablet and phone browsers 320–1920 px.

**Project Type**: Web application — single Phoenix/LiveView project at the repository root, client TypeScript in `assets/`, browser tests in `e2e/`.

**Performance Goals**: Clip start/stop/loop within 1 s of the limits while visible (SC-001; watchdog 250 ms); position text refreshed ≥ 1/s; session first render and timer unaffected by player load (SC-003 — API requested only after the day renders); `load` payload grows by ≤ 600 clip rows (30 blocks × 20) and stays one round trip.

**Constraints**: No server round trip per playback event and nothing about the player sent or stored (Principle II, FR-017); session keeps working when the platform is blocked, slow (10 s timeout) or offline (Principle I, FR-010, FR-012); clip names via `textContent`, URL built only from the validated id + start (Principle IV, FR-016); preview never changes the draft — no named form controls in the player (R-10); iframe never moved or re-created by engine re-renders (R-07); every string from Gettext / `pt-BR.json`; no inline scripts; `phx-update="ignore"` on hook containers; no global keyboard shortcuts.

**Scale/Scope**: Constitution target (1 node, ≤ 1,000 users, 100 concurrent). Per screen: one player instance; ≤ 20 clips per exercise. This feature: 1 context read function changed, 1 component changed (+ 1 hook container), 6 new TypeScript modules (`clip_player/{youtube_api,clip_model,controller,view,youtube_adapter}.ts`, `clip_preview.ts`) + `practice/material.ts`, `practice/engine.ts` and `practice/session.ts` changed, ~30 client catalog keys and 2 Gettext keys, 0 tables, 0 routes.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.2.0. Pre-research evaluation and post-design re-check give the same result:
**PASS**, no violations. Complexity Tracking records the choices that add complexity and the
headless assumptions with their rejected alternatives.

**Principles**

- [x] **I. Practice never stalls** — The IFrame API is requested only after the day is rendered; loading/failure live inside a fixed-size box; unavailable vs couldn't-load messages without codes, "Try again"/"Open on YouTube"; timer, block list, completion and the 006 outbox never wait on the player (R-01, R-06, R-07; failure Playwright specs).
- [x] **II. Server for durable data, device for timing/audio** — Clips stay server-owned (read via the owner-scoped `Plans.day_blocks/2`); all player control runs in `ClipController` on the device with no per-event round trip and no new fact or event (R-03, R-08, contracts/practice-protocol-delta.md).
- [x] **III. Timing and audio accuracy (NON-NEGOTIABLE)** — Video start/stop/loop within 1 s: 250 ms watchdog + `endSeconds`/`ENDED` + visibility re-check (R-03); automated Vitest verification with simulated player and clock, Playwright with `page.clock`, and the documented ≥ 10-run real-platform measurement logged in `docs/operations/performance-log.md` (R-16, quickstart § 5). The player never touches the timer's clock; metronome/tuner N/A (not in this feature).
- [x] **IV. Privacy and untrusted content** — Clip names rendered with `textContent`; "Open on YouTube" URL built only from the re-validated stored id and integer start, `rel="noopener noreferrer"` (R-12); privacy-enhanced embed host (R-02); no microphone, nothing published, no measurement events.
- [x] **V. Accessible and bilingual by construction** — Native buttons ≥ 44 px with visible focus, accessible names naming the clip, `aria-pressed` toggles, `aria-current` + text badge for the selected clip, `<progress>` with text equivalent, polite status region, reduced motion, 320–1920 px, no color-only state, no global shortcuts; every player text ships in both Portuguese and English catalogs — client `pt-BR.json` + `en.json` (registered in `catalog.ts`) and Gettext `pt_BR` + `en` `default.po` for `clip.preview*` — with interpolation, verified by catalog tests in both languages (R-13, R-14, ui-clip-player.md).
- [x] **VI. Agnostic specs, technical decisions in the plan** — `spec.md` stays technology-free (only YouTube, fixed by the source); choices live here and in research.md. Simplest fit: no table, no new package, no new route or event, one extra query (R-18).
- [x] **VII. Autonomous development by default** — Built by the autonomous tool; every FR/scenario maps to an ExUnit, Vitest or Playwright check (traceability below); platform double is a Playwright route fulfilment in `e2e/support`, never in production code (R-15).

**Technology Stack**

- [x] **Backend** — Elixir + Phoenix; change confined to the existing `GuitarRitual.Plans` read function and `GuitarRitualWeb.ExerciseComponents`.
- [x] **Database** — PostgreSQL 18, read-only use of `video_clips`; full-text search N/A (gallery only).
- [x] **CRUD screens** — Exercise editor stays a LiveView; the preview is a hook inside it with `phx-update="ignore"`.
- [x] **Practice engine** — Material and player are TypeScript inside the existing `PracticeEngine` hook (`phx-update="ignore"`, `disconnected`/`reconnected` unchanged); no round trip per event.
- [x] **Metronome / Tuner / Recorder** — N/A: not part of this feature; the player changes no other tool's sound (FR-021).
- [x] **Video** — YouTube IFrame Player API for start, end, loop and speed, exactly the mandated choice (R-01).
- [x] **Offline queue (IndexedDB)** — N/A for new facts: the player produces none; the 006 outbox is untouched and keeps working while the player fails.
- [x] **Tablature/fretboard editors, Music theory module** — N/A: not touched (audio/tablature material arrives in wave 003).
- [x] **Background jobs (Oban)** — N/A: no asynchronous server work in this feature.
- [x] **Identity** — Reuses the 002 `Scope`; clips are reachable only through the signed-in user's own plan blocks and exercises.
- [x] **Languages** — Gettext keys `clip.preview`, `clip.preview_named` (server, `pt_BR` and `en` `default.po`) and `clip_player.*` in `assets/js/i18n/locales/pt-BR.json` and `en.json` (client).
- [x] **Deployment** — Same single node + managed PostgreSQL; no migration; backup/restore unaffected.
- [x] **Library versions pinned in lockfiles** — No changes to `mix.lock`, `assets/package-lock.json`, `e2e/package-lock.json`.

**Development workflow and gates**

- [x] **Repository language en-US** — All plan artifacts in en-US; Portuguese only in `pt_BR` `.po` and `pt-BR.json` (English texts in contracts are the `en` catalog texts).
- [x] **Tooling declared in `.autonomous.toml`** — Needs only the mise toolchains, Docker (`db`) and Playwright 1.65.2 browsers, all declared; the real-platform measurement needs only internet access on a developer machine.
- [x] **Spec Kit version / no `specify init --force`** — Untouched.
- [x] **Server domain logic has automated tests** — `Plans.day_blocks/2` clips, order, empty list, ownership; LiveView `load` reply; editor markup (quickstart § 2).
- [x] **Music-theory/practice-engine client tests** — Clip player and material have Vitest suites covering the spec's acceptance scenarios with a simulated player and clock (quickstart § 3); music theory N/A.
- [x] **Timing/audio limits demonstrated** — 1 s video limits: automated tests plus the real-platform measurement recorded in `docs/operations/performance-log.md` before merge (quickstart § 5).
- [x] **PR review of accessibility and data exposure** — Practice material and editor preview covered by axe + keyboard walks at 320/1280/1920 px; data exposure by the ownership test and XSS-shaped clip name check.
- [x] **Wave 006 gallery gate** — N/A: no gallery content.

## Requirement traceability

| Requirement | Design | Verification |
|---|---|---|
| FR-001 / US1-1, US1-2 | R-07, R-08, R-09 | Vitest material: first clip cued paused, pick → play; Playwright practice-clips |
| FR-002 / US1-4 | R-07 | Vitest material hidden for `[]`, summary, rest; Playwright |
| FR-003, FR-019, SC-001 / US2-1, US2-7 | R-03, R-04 | Vitest `decide` + controller (fake clock, hidden → visible); Playwright `page.clock`; quickstart § 5 measurement |
| FR-004 / US2-6 | R-04, ui § 2 | Vitest `0:12 / 0:30`; Playwright `#practice-player-position`, `#practice-player-progress` |
| FR-005 / US2-3, US2-4, US2-5 | R-09, R-13 | Vitest rates (availability, kept, reset); Playwright speed + back to start |
| FR-006, SC-005 / US2-2 | R-10 | Vitest loop reset on select/focus; Playwright: exercise still loop on in editor, no request |
| FR-007, FR-011 / US1-3, US5-3 | R-03, R-04 | Vitest loop/finish/"Play again", short video; Playwright `short000001` |
| FR-008, FR-016 / US3-1 | R-12 | Vitest `watchUrl`; Playwright popup URL `&t=135s`, session paused; XSS clip name literal |
| FR-009 / US4-1…4 | R-11 | Vitest clip_preview; LiveViewTest markup; Playwright clips-preview (no request before Preview, unsaved clip, remove closes, not dirty) |
| FR-010, SC-003 / US1-5 | R-01, R-07 | Playwright delayed/aborted API: timer starts, block completes; Vitest no API call before render |
| FR-012, SC-004 / US5-1, US5-2, US5-4 | R-06 | Vitest error mapping + 10 s timeout + offline + retry; Playwright practice-clips-failures |
| FR-013 / US6-1…3 | R-08 | ExUnit `day_blocks` fresh values; Vitest no `io.push` on focus; Playwright practice-clips-reopen |
| FR-014, SC-006 | R-13 | axe + keyboard Playwright at 320/1280/1920, 20 clips, reduced motion |
| FR-015 | R-14 | Catalog tests: every `clip_player.*` key in `pt-BR.json` and `en.json`, `clip.preview*` in `pt_BR` and `en` `.po`; Vitest view in English |
| FR-017 | R-05, R-10 | Vitest: no `fetch`/`pushEvent` from controller; Playwright: no requests to app routes during playback |
| FR-018 | R-04, R-05, R-16 | Vitest suites + quickstart § 5 log entry |
| FR-020 | R-17 | Vitest material stop on focus/summary/destroy; Playwright block switch |
| FR-021 | — | Out of scope; no code touches other tools' sound |

## Project Structure

### Documentation (this feature)

```text
specs/007-clip-player/
├── spec.md              # Feature spec (specify + clarify)
├── plan.md              # This file
├── research.md          # Phase 0 output (R-01 … R-18)
├── data-model.md        # Phase 1 output (no schema change; device-only playback state)
├── quickstart.md        # Phase 1 output
├── contracts/           # Phase 1 output
│   ├── practice-protocol-delta.md
│   ├── clip-player-module.md
│   └── ui-clip-player.md
├── checklists/
└── tasks.md             # Phase 2 output (/speckit-tasks, not created here)
```

### Source Code (repository root)

Existing directories from 001–006; *(new)* marks files this feature creates, *(changed)* files it modifies.

```text
lib/guitar_ritual/
└── plans.ex                                  # (changed) day_blocks/2 adds exercise_id + ordered clips
lib/guitar_ritual_web/
└── components/exercise_components.ex         # (changed) clip_row "Preview" button; #clip-preview hook container
priv/gettext/                                 # (changed) default.pot, pt_BR/LC_MESSAGES/default.po, en/LC_MESSAGES/default.po (new): clip.preview, clip.preview_named
assets/
├── css/app.css                               # (changed) .clip-material, .clip-picker, .clip-player, .clip-preview (44 px, 16:9, reduced motion)
├── js/app.ts                                 # (changed) register ClipPreview hook
├── js/clip_player/                           # (new)
│   ├── youtube_api.ts                        #   lazy single-injection loader, 10 s timeout (R-01, R-06)
│   ├── clip_model.ts                         #   pure timing rules, formatting, watchUrl (R-04)
│   ├── controller.ts                         #   ClipController state machine + watchdog (R-03, R-05)
│   ├── view.ts                               #   DOM of ui-clip-player.md § 2
│   └── youtube_adapter.ts                    #   VideoAdapter over YT.Player (nocookie host) (R-02)
├── js/clip_preview.ts                        # (new) ClipPreview editor hook (R-11)
├── js/practice/material.ts                   # (new) material section + clip picker (R-07)
├── js/practice/engine.ts                     # (changed) stable render slots; Material focus/hide/pause/destroy
├── js/practice/session.ts                    # (changed) PracticeBlock.clips mapping
├── js/i18n/locales/pt-BR.json                # (changed) clip_player.* keys
├── js/i18n/locales/en.json                   # (new) clip_player.* English texts; registered in js/i18n/catalog.ts (changed)
└── test/clip_model.test.ts, clip_controller.test.ts, youtube_api.test.ts,
    practice_material.test.ts, clip_preview.test.ts            # (new)
    practice_engine.test.ts, practice_session.test.ts, catalog.test.ts  # (changed)
test/
├── guitar_ritual/plans_test.exs, plans/ownership_test.exs          # (changed) clips in day_blocks
├── guitar_ritual_web/live/practice_live_test.exs                   # (changed) load reply clips
├── guitar_ritual_web/live/exercise_editor_live_test.exs            # (changed) preview markup
├── guitar_ritual_web/catalog_coverage_test.exs                     # (changed)
└── support/plans_fixtures.ex                                       # (changed) blocks with clipped exercises
lib/guitar_ritual_web/controllers/test_support_controller.ex       # (changed) seed_plan accepts clips per exercise (test-only routes)
e2e/
├── support/fake_youtube_iframe_api.js        # (new) fake YT.Player served via page.route (R-15)
├── support/clip_player.ts                    # (new) route installers (fake / abort / hang), measurement helpers
├── support/plans.ts                          # (changed) seedPlan with clips
└── tests/practice-clips*.spec.ts, clips-preview.spec.ts, clip-player-real.spec.ts  # (new)
docs/operations/performance-log.md            # (changed) video 1 s measurement entry (quickstart § 5)
```

**Structure Decision**: Keep the single Phoenix project at the repository root established by
001-skeleton and extended through 006. Server changes stay in existing modules
(`lib/guitar_ritual/plans.ex`, `lib/guitar_ritual_web/components/exercise_components.ex`); no new
context, because clips are read through the plan's blocks. Client code goes into `assets/js/`:
the shared player in a new `assets/js/clip_player/` subfolder beside the existing
`assets/js/plan/` and `assets/js/practice/`, the session integration in `assets/js/practice/`,
the editor hook at `assets/js/clip_preview.ts` next to `assets/js/video_clips.ts`. Tests go into
the existing `test/`, `assets/test/` and `e2e/tests/` + `e2e/support/` trees. No new top-level
project or service.

## Complexity Tracking

No constitution violations. Recorded design choices that add complexity, headless assumptions and
rejected alternatives:

| Decision / assumption | Why needed | Simpler or alternative option rejected because |
|---|---|---|
| English catalogs ship with the player's keys only (`en.json`, `priv/gettext/en`) (R-14) | FR-015 requires player texts in Portuguese and English; translating the screens of 001–006 is outside this feature | Stub-only English in tests — FR-015/Principle V not met in production; translating every screen now — scope of a product-wide language feature |
| IFrame API script injected at runtime from `app.js` code (R-01) | The mandated YouTube IFrame Player API cannot be bundled; AGENTS.md forbids vendor `src` tags in layouts, not runtime loading | Vendoring the stub — it downloads the real widget anyway; plain embed iframe — no position, speed or error events |
| Engine `render()` refactored to stable slots (R-07) | `replaceChildren` on every timer action would re-create the iframe and stop the video | Re-inserting a saved node — DOM moves reload iframes; separate hook outside the engine — cross-hook coordination for focus changes |
| 250 ms watchdog in addition to `endSeconds`/`ENDED` (R-03) | API has no timeupdate; `endSeconds` is lost after some seeks and doesn't handle seeks before start | `endSeconds` only — misses FR-019; rAF polling — stops in background tabs |
| `VideoAdapter` seam + `FakeVideo` (R-05) | FR-018 requires simulated player + clock tests | Mocking `window.YT` in each test — brittle, couples tests to API shape |
| Fake IFrame API through Playwright `page.route` (R-15) | CI cannot reach YouTube; deterministic error/duration cases needed | Test-only Phoenix route + configurable script URL — adds a production config branch |
| Speed as `aria-pressed` buttons, not radios (R-10, R-13) | The clip list lives inside `#exercise-form`; named inputs would be serialised as draft changes | Radio group — would mark the editor dirty / reach `sync_loops/2` |
| Assumption: privacy-enhanced `youtube-nocookie.com` host (R-02) | Principle IV spirit, same API behavior | `www.youtube.com` host — sets tracking cookies before any play |
| Assumption: error code `2` (invalid parameter) → "video unavailable" (R-06) | For a validated 11-char id it means the video does not exist ("nonexistent" in FR-012) | Treating it as "couldn't load" — would offer a pointless "Try again" |
| Assumption: preview reads the draft from the DOM at click time and closes via `MutationObserver` (R-11) | Unsaved clips and toggled loop exist only in the DOM/LiveView assigns; removal can come from remove, discard or reload-latest | Server `preview_clip` event — round trip per preview; `push_event` on remove only — misses other paths |
