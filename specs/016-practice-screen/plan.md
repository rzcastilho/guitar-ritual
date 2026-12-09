# Implementation Plan: Practice Session Screen

**Branch**: `feature/016-practice-screen` (feature id `016-practice-screen`; breakdown `008-design-system/007-practice-screen`) | **Date**: 2026-12-09 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/016-practice-screen/spec.md`

## Summary

This feature rebuilds the practice session (`/practice`) on the design system: DS-03 § 5–8 and § 14, DS-02 § 2.3, § 5, § 8 and § 9, and DS-04 § 1.2 and § 4. It changes presentation and client interaction only. The following stay as they are:

- the server protocol (`load` / `load_day` replies),
- the `Practice` and `Plans` contexts,
- the stored data,
- the offline outbox,
- the metronome scheduler, the timer clock and the clip controller.

There is no migration.

What changes, by story:

- **Layout** (US1, US6): three flex-wrap columns in source order: block list (260), current block and material (440, grows), tools (340). They stack on their own in that order, with no fixed breakpoint, and there is no page scroll from 320 to 1920. The 64 rem page cap is removed.
- **Block list** (US2):
  - Each block is a button with an order number, which becomes a check on the accent background when the block is completed.
  - It shows the name and the line "Técnica · 15 min · Pendente". The state is always a word.
  - A 2-pt border is always present, and it turns accent and gains the lighter background for the block in focus.
  - The 8-pt progress bar with "{done} de {total} min" stays in the header.
- **Timer card** (US1):
  - Content, in order: an overline (the only uppercase text), the `h2` name, the instructions, a notes well, and the 96-pt "MM:SS" time.
  - Transport: previous (48, circular), a large Start/Pause, next (48). Previous and next are new.
  - Below the transport: the time-up notice (`role=status`, polite, announced once), then Restart (outline) and Complete (secondary).
- **Middle column** (US3, US4): below the timer card, the clip player moves to the 014 *design* layout. The tempo log card comes after it, with the origin and target line, "Registrar 96 bpm limpo" and date/value tokens.
- **Tools column** (US3, US4):
  - A full-width tab set (`role=tablist`), shown even with one tab. Only "Metrônomo" exists in this wave.
  - The metronome panel inside it is restyled: 18-pt beat circles with **no transition**, a 72-pt tempo, a −5/−1/+1/+5 grid, a 2/3 "Ligar metrônomo" beside a 1/3 "Tap", and a pill time-signature control.
  - A block without built tools shows one sentence with an inline link to the plan. The "coming soon" list is removed.
- **Summary** (US5): the emphasis card (accent border) in place of the timer card.

**Approach** (each decision is in [research.md](./research.md)):

- R-01 splits a pure `practice/render.ts` out of `engine.ts`.
- R-02 to R-04 cover the layout, the list item and the progress bar.
- R-05 is the shared `MM:SS` `formatClock`.
- R-06 to R-09 cover the timer card, the polite notice, previous/next and completion focus.
- R-10 and R-11 cover the tab set and the metronome move.
- R-12 makes the beat paint without a transition.
- R-13 to R-15 cover the tempo log card, the design player and the emphasis summary.
- R-16 is the catalog.
- R-17 adds a `@tokens-only practice-screen` CSS block.
- R-18 covers the tests.

**Headless assumptions.** No human was available to ask. Each assumption records the alternative it rejected.

- *Metronome toggle semantics*: the visible text changes ("Ligar/Parar metrônomo"), so `aria-pressed` and `#metronome-state` are dropped. A changing label combined with a pressed state is an ARIA anti-pattern.
  - Rejected: keeping `aria-pressed` alongside the new labels.
- *Time-up announcement*: only the notice's own `role=status` announces it. It is inserted empty and filled once, and later rebuilds insert it pre-filled. The assertive `#practice-alert` is no longer used for time-up.
  - Rejected: keeping the assertive alert (the spec says polite), or announcing through `#practice-status` as well (risk of a double announcement).
- *Previous/next at the ends*: these buttons use `aria-disabled` (focusable, click ignored), not native `disabled`, so keyboard focus is not lost on the last step. After a press, focus stays on the button while it is enabled.
  - Rejected: native `disabled`, and moving focus to the heading on every press.
- *Origin and target wording*: the existing two sentences and ids (`#metronome-origin`, `#metronome-target`) are kept and moved into the tempo log header line.
  - Rejected: the design's single `session.tempoHint` sentence, which drops the date of the last clean tempo and breaks the 008 tests.
- *Material card*: the existing heading key (`clip_player.material.heading`) is kept as the card's `h2`, and the tablature section is out of scope (not built).
  - Rejected: adding "Material do exercício" with no tablature to show.
- *Summary view*: the tools column, material and log slots are empty and hidden; the list stays.
  - Rejected: keeping the last block's tools visible beside the summary, which would be stale context.
- *Clip player position text*: the design layout has no `#practice-player-position`. Assertions move to `#practice-player-elapsed`.
  - Rejected: a third player layout.
- *Progress bar location*: it stays in the engine header above the columns, at the right as in `session.png`. The spec says "above the list".
  - Rejected: moving it inside the list column.
- *Time format*: `MM:SS` applies everywhere `formatClock` is used: timer, list remaining time and status text. There is a single clock format.
  - Rejected: padding the big timer only.

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9 and HEEx (only the shell; unchanged). TypeScript ~5.9 bundled by esbuild (LiveView hook `PracticeEngine` in `assets/js/practice/`). CSS via the Tailwind v4 CLI, keeping `@import "tailwindcss" source(none)`. Node 24.23.0 for Vitest and Playwright. All versions are pinned in `mise.toml`, `mix.lock`, `assets/package-lock.json` and `e2e/package-lock.json`, none of which change.

**Primary Dependencies**: Existing only.
- Phoenix ~> 1.8 and Phoenix LiveView ~> 1.1: hook with `phx-update="ignore"`, `pushEvent` replies, `disconnected`/`reconnected`.
- Ecto/Postgrex and Gettext.
- Web Audio API: metronome look-ahead scheduler (unchanged).
- YouTube IFrame Player API: clip controller (unchanged).
- IndexedDB: outbox and store (unchanged).
- 012 state modules: `LoadState`, `cardSkeleton`, `loadFailed`, `SaveIndicator`, connection/pending.
- 014 design clip-player layout.
- Shared `.card`, `.well`, `.notice`, `.chip` and button styles.
- Oban and Req are untouched.
- Client tests use Vitest with happy-dom. Browser tests use `@playwright/test` 1.65.2 with `@axe-core/playwright`.
- No new Hex or npm package.

**Storage**: PostgreSQL 18 as the Docker Compose service `db` (`compose.yaml`, `localhost:5432`). Its `pg_isready` healthcheck means `docker compose up --wait` returns only once the server accepts connections. `psql`, `pg_dump` and `pg_restore` run via `docker compose exec db`. There is no schema change and no migration. Day state, tempo entries and facts are read and written through the unchanged `Practice` context and the client IndexedDB outbox ([data-model.md](./data-model.md)).

**Testing**:
- **ExUnit** against compose `db`:
  - `practice_live_test.exs` (shell unchanged, kept green).
  - `catalog_coverage_test.exs` (added, revalued and removed `practice.*` keys).
  - `stylesheet_tokens_test.exs` (new `practice-screen` describe).
- **Vitest**:
  - New: `practice_render.test.ts`.
  - Updated: `practice_engine.test.ts`, `practice_session.test.ts` (`adjacentBlock`), `practice_timer.test.ts` (`MM:SS`), `practice_material.test.ts` (design player), `catalog.test.ts`.
- **Playwright 1.65.2**:
  - New: `practice-screen.spec.ts`.
  - Updated: `practice-{a11y,timer,tools,today,leave,plan-change,summary,clips,clips-a11y,clips-failures,metronome,metronome-a11y,metronome-mute,metronome-timing,tempo-log,tempo-origin}.spec.ts` and `e2e/support/practice.ts`.
- Entry points: `scripts/check.sh` and `mix precommit` ([quickstart.md](./quickstart.md)).

**Target Platform**: Same as 001–015: a Linux container (`mix release`) on one node plus managed PostgreSQL. Clients are current desktop, tablet and phone browsers from 320 to 1920 points wide. Flex-wrap, native `<progress>` pseudo-elements, `role=tablist` and `requestAnimationFrame` are all supported there.

**Project Type**: Web application. It is a single Phoenix project at the repository root:
- LiveView shell in `lib/guitar_ritual_web/live/practice_live.ex`.
- Client practice engine in `assets/js/practice/`.
- Clip player in `assets/js/clip_player/`.
- Styles in `assets/css/app.css`.
- Browser tests in `e2e/`.

**Performance Goals**:
- The session is usable within 2 s of opening (SC-008, existing spec).
- Live timer updates still rewrite only `#practice-timer` and one `.practice-remaining` every 250 ms.
- The beat indicator paints in the same animation frame as the click's `heardAt`: probe lateness ≤ 1 frame (≈ 17 ms), with no CSS transition.
- Click spacing stays within 5 ms with no drift of one click over 10 min (Principle III, unchanged scheduler).
- Tab switches and previous/next redraw locally with no server round trip.

**Constraints**:
- No change to stored data, reply payloads, fact idempotency, timer clock or metronome scheduler.
- WCAG 2.x AA: 44-pt targets (48 for transport and the metronome primary button), visible focus, announced selection/toggle/tab state, `aria-live=off` on the timer, a polite time-up notice, no information by color alone, reduced motion.
- 320–1920 with no page-level sideways scroll and no fixed breakpoint. The shell's existing `(max-width: 480px)` margin rule is the only width rule.
- No inline `<script>`; only `app.js` and `app.css`.
- Every string comes from the client catalog in pt-BR and en, with no concatenated fragments. The inline plan link is split from one sentence with a `{link}` placeholder.
- User text is set with `textContent`.
- Earlier 006/007/008/012 suites keep passing. They are updated only where they assert deliberately changed copy, format or markup (SC-003).

**Scale/Scope**:
- The constitution's target (1 node, ≤ 1,000 users, 100 concurrent) is unaffected.
- **Client**: 1 hook controller slimmed (`engine.ts`), 1 new renderer (`practice/render.ts`), small pure additions to `session.ts` (`adjacentBlock`, `toolTabs`) and `timer.ts` (`formatClock`), and a one-line `material.ts` change to the design layout.
- **CSS**: 1 new `@tokens-only practice-screen` block plus a layout-lengths section, replacing ≈ 600 legacy practice, metronome and tempo-log lines, and 1 shared `.card-emphasis` modifier.
- **Catalog**: 9 new, ~11 revalued and 4 removed client keys. 0 server keys.
- **Tests**: ~3 ExUnit, ~6 Vitest and ~17 Playwright files touched.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Checked against constitution v1.3.0, before research and again after the Phase 1 design. The result did not change: **PASS**, with no violations (Complexity Tracking is empty).

- [x] **I. Practice never stalls**: The timer, metronome, outbox and clip failure handling are untouched.
  - The new markup is drawn on the device. Previous/next and tabs work offline.
  - Pending facts keep their "not saved yet" text and dashed tokens.
  - The clip failure box keeps saying what happened and what to do, without stalling the timer or metronome. This is verified in `practice-clips-failures.spec.ts` and `practice-offline.spec.ts`.
- [x] **II. Durable data on the server, timing and audio on the device**: The server keeps owning plans, day state and tempo entries through unchanged `load`/`load_day` replies and idempotent `/practice/facts`, all scoped by `current_scope`. Everything this feature adds runs in the hook with no round trip per event: layout, tabs, previous/next, notice, beat paint.
- [x] **III. Timing and audio accuracy**: The scheduler is not modified. The only timing-related change removes the 80 ms CSS transition from the beat marks, so the indicator paints on the click's frame.
  - The existing timing spec (5 ms spacing, 10-min drift) stays the automated verification.
  - A new assertion checks `transition-duration: 0s` and probe lateness ≤ 1 frame.
  - The timer-after-background behavior is unchanged and still covered.
- [x] **IV. Privacy and untrusted content**: No data is collected, logged or published. Exercise names, instructions, notes and clip names are set with `textContent`. The inline plan link is built from catalog text nodes and an anchor, with no `innerHTML`.
- [x] **V. Accessible and bilingual by construction**: Every control is named (previous/next, tabs, step buttons, token delete). States are exposed: `aria-pressed` on blocks, `aria-selected` with roving tabindex on tabs, a switch on mute, and `aria-disabled` at the ends.
  - Touch targets are 44/48 pt, focus is visible, reduced motion is respected, and the timer is silent with a polite notice.
  - Nothing depends on color alone. The state is a word, and completion also shows a check.
  - The screen works from 320 to 1920 with axe AA in both themes.
  - All copy is in pt-BR and en catalogs ([contracts/catalog-keys.md](./contracts/catalog-keys.md); checklist in [contracts/ui-practice-screen.md § 9](./contracts/ui-practice-screen.md)).
- [x] **VI. Agnostic specs, technical decisions in the plan; simplest solution**: spec.md stays technology-free, and the decisions live here and in research.md. The design reuses the existing hook, the 014 design player, the 012 states and the shared card/well/notice styles. There is no new dependency, table, route, context, service or event.
- [x] **VII. Autonomous development by default**: The autonomous pipeline builds this feature. Every acceptance scenario maps to an ExUnit, Vitest or Playwright check ([quickstart.md § 4](./quickstart.md)). The human-only checks are listed for `### Pre-merge manual verification` (quickstart § 5).
- [x] **Technology Stack**:
  - TypeScript practice engine as a LiveView hook (`phx-update="ignore"`, `disconnected`/`reconnected`).
  - Web Audio look-ahead metronome, unchanged, with `setTimeout` not timing clicks.
  - YouTube IFrame player.
  - IndexedDB outbox.
  - Gettext plus the client catalog in PT/EN.
  - PostgreSQL via compose.
  - Oban is not involved. No deviation and no amendment.
- [x] **Repository language**: Every artifact of this feature is written in en-US. Portuguese appears only as catalog values and test expectations.
- [x] **Quality gates: automated tests**:
  - The practice engine changes have Vitest tests, including the spec's acceptance scenarios: renderer, `adjacentBlock`, `toolTabs`, `formatClock`, notice-once, tab keys.
  - Server domain logic is unchanged, and its ExUnit suites stay green.
  - Playwright covers each user story and SC-001 to SC-008.
- [x] **Quality gates: PR review of accessibility and data exposure**: One reworked screen. The review checklist is [contracts/ui-practice-screen.md § 9](./contracts/ui-practice-screen.md). There is no new data exposure.
- [x] **Timing/audio features demonstrate Principle III limits**: The feature touches the beat indicator's paint. `practice-metronome-timing.spec.ts` (spacing, drift, probe lateness) runs as part of the gate, and the real-device listening check is in the pre-merge manual list.
- [x] **Tooling declared in `.autonomous.toml`**: No new tool. Elixir, Erlang and Node come from `mise.toml`, PostgreSQL via `compose.yaml`, and Playwright 1.65.2 Chromium is already declared.
- [x] **Spec Kit / constitution integrity**: `specify init --force` is not run, and this feature does not touch `.specify/`.
- [x] **Human-only verification kept out of task lists (v1.3.0)**: The visual comparison with `session.png`, the screen-reader pass, the real-device beat/click check and the real-window resize are bullets for `### Pre-merge manual verification`. Everything automatable is a task.
- [x] **Wave 006 gallery gate**: N/A. This feature does not touch the gallery, which is not built yet.

## Project Structure

### Documentation (this feature)

```text
specs/016-practice-screen/
├── plan.md              # This file
├── research.md          # Phase 0: starting point + decisions R-01 – R-18
├── data-model.md        # Phase 1: stored entities (unchanged), client view state, transitions, formats
├── quickstart.md        # Phase 1: validation guide (ExUnit, Vitest, Playwright, manual pre-merge list)
├── contracts/
│   ├── ui-practice-screen.md  # DOM structure, ids and roles: frame, list item, timer card, tools tabs,
│   │                          #   metronome, tempo log, material, summary, a11y checklist
│   ├── interactions.md        # server events (unchanged) and client interactions with focus/announcements
│   └── catalog-keys.md        # client keys: new, revalued, removed (no server keys)
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks — not created here)
```

### Source Code (repository root)

```text
lib/guitar_ritual_web/live/
└── practice_live.ex                    # unchanged shell (h1, no-plan, status/alert regions, hook root)

assets/js/practice/
├── render.ts                           # NEW: pure renderers — header/progress, block list item, timer card
│                                       #   (overline, notes well, transport, notice), tools column (tablist,
│                                       #   no-tools sentence), metronome panel, tempo log card, summary
├── engine.ts                           # controller: 3-column frame (#practice-blocks-column, #practice-main
│                                       #   + #practice-log-slot, #practice-tools-column), prev/next, tab state
│                                       #   + keys, notice-once flag, no time-up write to #practice-alert
├── session.ts                          # + adjacentBlock(), toolTabs()/BUILT_TOOLS
├── timer.ts                            # formatClock → MM:SS
└── material.ts                         # createClipPlayerView(..., {layout: "design"}); card heading
assets/js/i18n/locales/{pt-BR,en}.json  # per contracts/catalog-keys.md
assets/css/app.css                      # NEW @tokens-only practice-screen block + "layout lengths (016)" section;
                                        #   legacy .practice-*/.metronome-*/.tempo-log* rules and the 64rem cap
                                        #   removed; .card-emphasis added to shared-components

test/guitar_ritual_web/{catalog_coverage,stylesheet_tokens}_test.exs   # updated
test/guitar_ritual_web/live/practice_live_test.exs                     # kept green
assets/test/practice_render.test.ts                                    # NEW
assets/test/practice_{engine,session,timer,material}.test.ts, catalog.test.ts   # updated
e2e/tests/practice-screen.spec.ts                                      # NEW
e2e/tests/practice-*.spec.ts                                           # updated copy/format/ids (see Testing)
e2e/support/practice.ts                                                # helpers: toolTab(), transport(), columns()
```

**Structure Decision**: A single Phoenix project at the repository root, unchanged.
- The server shell stays in `lib/guitar_ritual_web/live/practice_live.ex` with no change. No domain code in `lib/guitar_ritual/` changes.
- The client work is in `assets/js/practice/` (new `render.ts`; updated `engine.ts`, `session.ts`, `timer.ts`, `material.ts`), reusing `assets/js/clip_player/view.ts` in its existing design layout.
- Styles are in `assets/css/app.css`.
- Catalogs are in `assets/js/i18n/locales/`.
- Client tests are in `assets/test/`, server tests in `test/guitar_ritual_web/`, and browser tests in `e2e/tests/` and `e2e/support/`.
- There is no migration, and no new context, route, live session or dependency.

## Complexity Tracking

There are no Constitution Check violations, so nothing needs a justification.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| — | — | — |

Some design choices go beyond the minimum without violating the constitution:

- **Renderer split (R-01).** The renderer moves out of `engine.ts` into `practice/render.ts`. This keeps the controller reviewable and lets Vitest test the markup without audio or a socket.
- **`BUILT_TOOLS` constant (R-10).** It lets later waves (tuner, recorder, fretboard) add a tab by adding a name and a panel. Building the generic tab set now costs nothing extra, because the strip must already appear with a single tab.
- **Notice-once flag (R-07).** It exists so that rebuilding the timer card while the block is at zero does not announce the notice again.
