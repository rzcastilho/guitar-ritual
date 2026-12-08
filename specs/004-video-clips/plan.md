# Implementation Plan: Video Clips in the Exercise

**Branch**: `feature/004-video-clips` (feature id `004-video-clips`) | **Date**: 2026-12-08 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/004-video-clips/spec.md`

## Summary

Let a guitarist store exact intervals of YouTube videos ("clips") inside an exercise, in the 003
editor of the Phoenix 1.8 / LiveView app (Elixir 1.20.5, OTP 28.5, Node 24.23 from `mise.toml`;
PostgreSQL 18 as compose service `db`). A new table `video_clips` (video id, start/end seconds,
name, loop, position; `ON DELETE CASCADE` from `exercises`) belongs to the existing
`GuitarRitual.Exercises` context; every rule is enforced in a changeset and by a database `CHECK`,
and `UNIQUE (exercise_id, position)` + `position BETWEEN 0 AND 19` makes the 20-clip limit a
database guarantee (R-02). Clips are part of the exercise's all-or-nothing Save: the draft list is
rendered as inputs *inside* `#exercise-form`, so Save/Overwrite/Save-as-new send it with the other
fields, `cast_assoc` replaces the stored list in one transaction, the optimistic lock makes
clip-only changes stale-detectable, LiveView form recovery restores the draft after a reconnect,
and the 003 dirty-tracking hook covers add/remove/toggle (R-03, R-05). A separate `#clip-form`
(inputs associated with `form="clip-form"`) validates link and times server-side with every
message at once, assigns locale-aware default names ("Clip N") and never counts as an unsaved
change (R-04, R-06, R-08, R-09). Title, thumbnail and availability come from YouTube's key-less
oEmbed endpoint via Req inside `start_async`, with a hard 3 s ceiling, never stored and never
blocking (R-10). The editor summary and the library list show "N videos" from Gettext plurals
(R-12). No new dependencies (R-15).

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; TypeScript ~5.9 bundled by esbuild; Node 24.23.0 — all from `mise.toml` (unchanged).

**Primary Dependencies**: Existing only — Phoenix 1.8.17, Phoenix LiveView 1.2.15 (`start_async`/`handle_async`, `phx-auto-recover`, `form`-attribute ownership), Ecto SQL 3.15 (`cast_assoc` with 3-arity `with`, `preload_order`, deferred unique, check constraints), Req 0.7.5 (oEmbed lookup; `Req.Test` in tests), Gettext ~> 1.0. Oban 2.24.2 is present but not used (lookups are interactive, not durable — R-10). No new Hex or npm packages (R-15).

**Storage**: PostgreSQL 18 (compose `db`, `localhost:5432`, `pg_isready` healthcheck so `docker compose up --wait` returns when ready; `psql`/`pg_dump`/`pg_restore` via `docker compose exec db`). One new table `video_clips` with five `CHECK`s and a deferrable unique index ([data-model.md](./data-model.md)). Availability/title/thumbnail are never stored.

**Testing**: ExUnit (DataCase, ConnCase, LiveViewTest, CaptureLog, `Req.Test` stubs) against compose `db`; Vitest + happy-dom for the hook changes; Playwright 1.65.2 (`@playwright/test` pinned to `1.65.2`) + `@axe-core/playwright` against the `MIX_ENV=e2e` build with test-only fake oEmbed/thumbnail routes (R-11). Single entry point `scripts/check.sh`; `mix precommit` before handover ([quickstart.md](./quickstart.md)).

**Target Platform**: Same as 001–003 — Linux container (`mix release`) on one node + managed PostgreSQL; desktop, tablet and phone browsers 320–1920 px. Outbound HTTPS from the node to `www.youtube.com` (oEmbed); browsers load thumbnails from `i.ytimg.com`.

**Project Type**: Web application — single Phoenix/LiveView project at the repository root, client TypeScript in `assets/`.

**Performance Goals**: Clip visible in the list < 1 s after "Add clip" (one LiveView round trip; SC-004); lookup never delays add/save and resolves or degrades to "unknown" within 3 s (FR-013); editor open with 20 clips issues ≤ 20 parallel lookups (one per distinct video); library list with 500 exercises stays < 100 ms with the per-exercise count subquery (003 R-16 budget, index-covered).

**Constraints**: Owner check through the parent exercise on every read/write (FR-015); only video id, start, end, name, loop, position stored (FR-011); untrusted names/titles/links rendered as plain text, outbound URLs built only from the validated id (FR-018); no clip data in logs or measurement (FR-019); every string from Gettext with plurals (FR-016); AA accessibility (FR-017); no inline scripts or third-party JS (AGENTS.md); no video playback (007).

**Scale/Scope**: Constitution target (1 node, ≤ 1,000 users, 100 concurrent). This feature: 1 table, 1 migration, 5 new Elixir modules (`VideoClip`, `ClipInput`, `ClipTime`, `YouTubeLink`, `YouTube`), 2 changed LiveViews, 1 new + 1 changed TS module, 2 test-only routes, ~40 Gettext keys, ≤ 20 clips per exercise.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.2.0. Pre-research evaluation and post-design re-check give the same result: **PASS**, no violations. Complexity Tracking records assumptions and rejected alternatives only.

**Principles**

- [x] **I. Practice never stalls** — No practice session here; the applicable parts hold: platform lookups never block add/save and degrade to "unknown" in ≤ 3 s (R-10); a failed save keeps the clip list and typed clip fields (003 R-06 path unchanged); the draft survives reconnects via `phx-auto-recover` (R-05); offline add shows a what-to-do message and keeps typing (R-16).
- [x] **II. Server for durable data, device for timing/audio** — Clips live in PostgreSQL as source of truth, written only inside the scope-checked exercise save; no clip id is ever accepted from the client (R-03, R-07). No timing/audio on the device in this feature.
- [x] **III. Timing and audio accuracy (NON-NEGOTIABLE)** — N/A for this feature: it stores and displays clip limits only; the "start/stop/loop within 1 s" limit is verified in 007 (clip player), as the spec's scope boundary states. Stored times are exact whole seconds, so 007 receives precise limits.
- [x] **IV. Privacy and untrusted content** — Names, links and oEmbed titles rendered only via HEEx escaping; typed links never stored; outbound URLs rebuilt from the validated 11-char id; look-alike/userinfo hosts refused; `filter_parameters` += `clip`, `clips`, `url`; sentinel CaptureLog test; no measurement events (R-04, R-14, contracts/observability.md).
- [x] **V. Accessible and bilingual by construction** — Ordered list with text-only information (name, title, interval, duration, "Unavailable" mark with icon + text), native checkbox for "Loop clip" (state announced), named Remove/Open actions, errors tied via `aria-describedby`, polite `#clip-status`, server-decided focus moves, 44 px targets, axe at 320/1920 px; all strings Gettext with `ngettext` plurals and a catalog-driven default name (R-09, R-12, R-13, contracts/ui-clips.md).
- [x] **VI. Agnostic specs, technical decisions in the plan** — `spec.md` stays technology-free (YouTube is a fixed source constraint); all choices live here and in research.md. Simplest fit: no new dependency, no cache, no background job, replace-all save, server-side validation only (R-03, R-10, R-15).
- [x] **VII. Autonomous development by default** — Built by the autonomous tool; every FR/scenario maps to an automated ExUnit, Vitest or Playwright check (traceability below); platform doubles are deterministic test-only routes and `Req.Test` stubs compiled only into test/e2e builds (R-11).

**Technology Stack**

- [x] **Backend** — Elixir + Phoenix; clips added to the existing `GuitarRitual.Exercises` context (exercise-library component); platform lookup in a new `GuitarRitual.YouTube` integration module (R-01).
- [x] **Database** — PostgreSQL 18; full-text search N/A (gallery, wave 006).
- [x] **CRUD screens** — Clip editing is part of the Exercises LiveView editor; the count shows in the Exercises list LiveView.
- [x] **Practice engine** — N/A: no practice session; the editor hook is a plain LiveView hook.
- [x] **Metronome / Tuner / Recorder** — N/A: not touched.
- [x] **Video (YouTube IFrame Player API)** — N/A in this feature: nothing is played (007 embeds the IFrame Player); this feature only stores the id/limits the player will use and reads oEmbed metadata for display (spec Assumptions, R-10).
- [x] **Offline queue (IndexedDB)** — N/A: clip edits are library data, not practice facts; offline add/save fail visibly and keep values (R-16).
- [x] **Tablature/fretboard editors, Music theory module** — N/A: wave 003; the material summary gains only the video count.
- [x] **Background jobs** — Oban unchanged and N/A: lookups are interactive display data, cancelled with the LiveView; nothing needs retry-until-confirmed (R-10).
- [x] **Identity** — Reuses 002 `Scope`; clip ownership through the parent exercise (R-07).
- [x] **Languages** — Gettext keys (pt-BR `.po`) for every clip string, message, default name and plural; editor summary gets pre-pluralised strings via `data-material-counts`, so the client holds no duplicate strings (R-12).
- [x] **Deployment** — Same single node + managed PostgreSQL; one migration; requires outbound HTTPS to `www.youtube.com` (documented in `docs/operations/production-config.md`); backup/restore scripts unchanged (quickstart § 6).
- [x] **Library versions pinned in lockfiles** — No changes to `mix.lock`, `assets/package-lock.json` or `e2e/package-lock.json`.

**Development workflow and gates**

- [x] **Repository language en-US** — All plan artifacts are en-US; Portuguese only in `.po` files.
- [x] **Tooling declared in `.autonomous.toml`** — Needs only mise toolchains, Docker (`db`) and Playwright 1.65.2 browsers, all already declared; no internet access needed by tests (R-11).
- [x] **Spec Kit version / no `specify init --force`** — Untouched.
- [x] **Server domain logic has automated tests** — Link/time/input tables, default-name rule, replace-all save, limit, cascade, ownership, stale on clip-only change, lookup mapping (quickstart § 2).
- [x] **Music-theory/practice-engine client tests** — N/A (neither touched); hook changes have Vitest suites.
- [x] **Timing/audio limits demonstrated** — N/A: no timing/audio; video timing limits are demonstrated in 007.
- [x] **PR review of accessibility and data exposure** — New clip UI covered by axe + keyboard Playwright walks; data exposure covered by ownership matrix, XSS-shaped name/title rendering, look-alike-host refusal and log-sentinel tests.

## Requirement traceability

| Requirement | Design | Verification |
|---|---|---|
| FR-001 / US1-1, US1-2, US1-7 | R-05, R-06, R-09 | LiveViewTest add via `#clip-form`; Playwright `clips-add` |
| FR-002, SC-002 / US1-6, US2-1 | R-04 | `youtube_link_test.exs` accept/refuse tables (data-model § 3) |
| FR-003 / US2-2, US2-5 | R-08 | `clip_time_test.exs` grammar + 720:00 boundary |
| FR-004, SC-003 / US2-1…7 | R-09 | `clip_input_test.exs`; LiveViewTest errors + values kept + `clip:focus_invalid`; Playwright `clips-errors` |
| FR-005 / US1-3, US1-4, US3-4 | R-09 | `next_default_clip_name` table (EN + pt-BR); LiveViewTest |
| FR-006 / US1-5 | R-02, R-03 | Context test: same video twice + other video, order kept |
| FR-007 | R-08, R-13 | LiveViewTest row text "2:15–3:00" / "0:45"; no edit/reorder controls |
| FR-008 / US3-1, US3-2 | R-05 | LiveViewTest toggle + save + reload; Playwright |
| FR-009 / US3-3, US3-5 | R-05 | LiveViewTest `remove_clip` order; save + reopen |
| FR-010, SC-006 | R-03, R-05 | Context replace-all/transaction test with `FaultInjection`; two-editor stale test with clip-only change; Vitest dirty; Playwright `clips-leave` |
| FR-011 | R-02 | Migration/schema test: column list; typed link absent from DB |
| FR-012, SC-005 / US4-1…3 | R-10, R-13 | `youtube_test.exs` 401/403/404/400 → unavailable; LiveViewTest unavailable row; Playwright `unavail0001` new tab |
| FR-013, SC-004 / US4-4 | R-10 | Stub slower than `lookup_timeout` → unknown, add returns first; Playwright `slowvid0001` |
| FR-014, SC-007 / US5 | R-12 | `exercises_live_test.exs` counts + pt-BR plural; Vitest material text; Playwright `clips-summary` |
| FR-015, SC-009 | R-07 | Ownership matrix: foreign exercise open/update with clips → not found; no clip-id API |
| FR-016 | R-09, R-12 | `catalog_coverage_test.exs` extended to the clip section; `mix gettext.extract --check-up-to-date` |
| FR-017, SC-008 | R-13 | Playwright `clips-a11y` (axe 320/1920, keyboard, 44 px, forced colors) |
| FR-018 | R-04, R-14 | XSS-shaped name and oEmbed title render as text; `href` equals `watch_url(id)` |
| FR-019 | R-14 | Logging sentinel test |
| FR-020 | R-02, R-09 | LiveViewTest 20-clip limit + forged add; context 21-clip refusal; DB position check |
| FR-021 | R-09, R-13 | LiveViewTest pushed `clip:focus` ids + `#clip-status` text; Playwright focus assertions |
| SC-001 | R-06 | Playwright: paste + times + Enter completes well under 30 s |

## Project Structure

### Documentation (this feature)

```text
specs/004-video-clips/
├── spec.md              # Feature spec (specify + clarify)
├── plan.md              # This file
├── research.md          # Phase 0 output (R-01 … R-16)
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/           # Phase 1 output
│   ├── exercises-context.md
│   ├── youtube-lookup.md
│   ├── http-routes.md
│   ├── ui-clips.md
│   └── observability.md
└── tasks.md             # Phase 2 output (/speckit-tasks, not created here)
```

### Source Code (repository root)

Existing directories from 001–003; *(new)* marks files this feature creates, *(changed)* files it modifies.

```text
config/
├── config.exs                         # (changed) filter_parameters += clip, clips, url; :youtube defaults
├── test.exs                           # (changed) :youtube req_options Req.Test plug, lookup_timeout 200
└── e2e.exs                            # (changed) :youtube oembed_url/thumbnail_base → /__test__/youtube/*
lib/guitar_ritual/
├── exercises.ex                       # (changed) preload clips, clip_count, next_default_clip_name/2
├── exercises/
│   ├── exercise.ex                    # (changed) has_many :clips, cast_assoc, clip_count virtual
│   ├── video_clip.ex                  # (new) schema + changeset/3 (data-model § 1)
│   ├── clip_input.ex                  # (new) add-form validation (data-model § 3)
│   ├── clip_time.ex                   # (new) m:ss parse/format (R-08)
│   └── youtube_link.ex                # (new) link → id, watch_url (R-04)
└── youtube.ex                         # (new) oEmbed lookup + thumbnail_url (contracts/youtube-lookup.md)
lib/guitar_ritual_web/
├── router.ex                          # (changed) test-only /__test__/youtube/oembed and /thumb routes
├── components/exercise_components.ex  # (changed) clip_row, clip_fields, data-material-counts on summary_panel
├── controllers/test_support_controller.ex  # (changed) fake oEmbed + thumbnail actions
└── live/
    ├── exercise_editor_live.ex        # (changed) @clips draft, add/remove/recover events, start_async lookups
    └── exercises_live.ex              # (changed) "N videos" material text
priv/
├── gettext/                           # (changed) default.pot, errors.pot, pt_BR default.po/errors.po
└── repo/migrations/                   # (new) <timestamp>_create_video_clips.exs
assets/
├── css/app.css                        # (changed) clip section, rows, thumb box/placeholder, switch, mark
├── js/app.ts                          # (changed) register clip focus handling if split from the editor hook
├── js/exercise_editor.ts              # (changed) clips in baseline/dirty, material count, clip-form offline intercept
├── js/video_clips.ts                  # (new) clip:focus / clip:focus_invalid handlers used by the editor hook
└── test/exercise_editor.test.ts, test/video_clips.test.ts   # (changed / new)
docs/operations/production-config.md   # (changed) outbound HTTPS to www.youtube.com; thumbnails from i.ytimg.com
test/
├── guitar_ritual/exercises/youtube_link_test.exs, clip_time_test.exs, clip_input_test.exs  # (new)
├── guitar_ritual/youtube_test.exs                                       # (new)
├── guitar_ritual/exercises_test.exs                                     # (changed) clips, limit, cascade, stale, count
├── guitar_ritual_web/live/exercise_editor_live_test.exs                 # (changed) clip flows
├── guitar_ritual_web/live/exercises_live_test.exs                       # (changed) video counts
├── guitar_ritual_web/exercises_logging_test.exs                         # (changed) clip sentinel
├── guitar_ritual_web/catalog_coverage_test.exs                          # (changed) clip section
├── guitar_ritual/production_build_test.exs                              # (changed) youtube test routes absent
└── support/exercises_fixtures.ex                                        # (changed) clip attrs helper
e2e/
├── support/clips.ts                   # (new) add-clip helpers, fake ids
└── tests/clips-*.spec.ts              # (new) add, errors, loop-remove, availability, summary, leave, a11y
```

**Structure Decision**: Keep the single Phoenix project at the repository root established by 001 and extended by 002/003. Clip domain code goes into the existing `GuitarRitual.Exercises` context under `lib/guitar_ritual/exercises/`, the platform client into `lib/guitar_ritual/youtube.ex`; web code into the existing `lib/guitar_ritual_web/live/` and `lib/guitar_ritual_web/components/`; client code into `assets/js/`; tests into the existing `test/`, `assets/test/` and `e2e/tests/` trees. No new top-level project or service.

## Complexity Tracking

No constitution violations. Recorded assumptions and rejected alternatives (headless plan, no human to ask):

| Decision / assumption | Why | Simpler or alternative option rejected because |
|---|---|---|
| Clip rows are inputs of `#exercise-form`; draft also held in `@clips` (R-05) | One save path (Save/Overwrite/Save as new), draft survives reconnect via form recovery, 003 dirty tracking reused | Server-only list is lost on remount; client-owned JSON list duplicates validation/naming in TS |
| Add-clip inputs use `form="clip-form"` pointing to a sibling empty form (R-06) | Forms cannot nest; keeps 003 Save/alert layout and ids; `Enter` adds instead of saving | Moving Save outside the form is more invasive; `phx-click` cannot carry input values |
| Plain list assign for clips instead of a LiveView stream (AGENTS.md prefers streams) | ≤ 20 items, the full list is needed on the server for default names, limit, async updates and save | A stream cannot be enumerated for naming/saving and would need a parallel list anyway; memory is trivial at 20 items |
| Replace-all clip save via `cast_assoc` without ids (R-03) | Simplest correct all-or-nothing write; no tamperable ids | Diffing by id adds code and an id-ownership check for no user-visible gain |
| Separate `video_clips` table instead of `jsonb` embeds (R-02) | Per-field `CHECK`s like 003, DB-enforced 20-clip limit, queryable by 006/007 | Embeds need jsonpath checks and awkward counts |
| YouTube oEmbed (no key), status codes 400/401/403/404 = unavailable (R-10) | No credentials exist in the pipeline; one call gives title + availability | Data API v3 needs a key and quota; client-side lookup puts the 3 s rule and CORS risk in the browser |
| No lookup cache (R-10) | Spec: availability looked up each time the editor opens | A cache adds invalidation and would serve stale availability |
| Default name in the locale active at add time, stored as a plain name (spec clarification) | Only the name is stored (FR-011) | A "generated" flag would add storage the spec forbids |
| Thumbnails loaded by the browser directly from `i.ytimg.com`, `referrerpolicy="no-referrer"` | Display-only, no redistribution of video (FR-011); the platform is a fixed constraint | Proxying images adds bandwidth and caching for no requirement |
| Offline add shows a message instead of queueing (R-16) | Clips are library data, not practice facts | Offline queueing duplicates server validation in TS |
