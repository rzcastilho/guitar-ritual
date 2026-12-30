---

description: "Task list for 065 Start practice without a connection"
---

# Tasks: Start practice without a connection

**Input**: Design documents from `/specs/065-offline-practice/`

**Prerequisites**: plan.md, spec.md, research.md (R-01..R-14), data-model.md, contracts/ (http-practice-week, http-sign-out-owed, service-worker-offline, ui-offline-practice), quickstart.md

**Tests**: Included. plan.md (Technical Context, R-14) and quickstart.md require ExUnit, Vitest and Playwright coverage. Browser specs are run only with `npm --prefix e2e run test:only -- <pattern>`; the full suite is never run (AGENTS.md). Final gate: `scripts/check.sh fast` plus the targeted `test:only` runs.

**Organization**: grouped by user story (US1..US5 from spec.md). Design-doc paths are relative to `specs/065-offline-practice/`; `data-model.md § n` names the section, `data-model.md Entity.field` is the citation for a constrained field (the canonical rule lives there; tasks do not restate it).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1..US5, only in user-story phases
- No new route or migration is added (plan.md Summary); the one new CSRF-free endpoint is justified in plan.md Complexity Tracking.

## Path Conventions

Phoenix app: server `lib/fretmonk/`, `lib/fretmonk_web/`; client `assets/js/`; tests `test/`, `assets/test/`, `e2e/tests/`; design docs `docs/system-design/`; texts `priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po` and `assets/js/i18n/locales/{en-US,pt-BR}.json`.

---

## Phase 1: Setup

**Purpose**: confirm the baseline before touching shared code.

- [X] T001 Read `specs/064-installable-app/` research R-13, the delivered `assets/js/sw.ts`, `assets/js/practice/{engine,store,outbox}.ts`, `assets/js/session_owner.ts`, `assets/js/two_press_delete.ts` and `lib/fretmonk_web/live/practice_live.ex`; run `npm --prefix assets test` and `mix test test/fretmonk_web/controllers/offline_test.exs test/fretmonk/practice_test.exs` to record a green baseline (no file change).

---

## Phase 2: Foundational (blocking prerequisites)

**Purpose**: device storage, the week read, the engine host seam and the new texts. No user story can start before this phase.

**⚠️ CRITICAL**: complete before Phase 3+.

- [X] T002 Upgrade IndexedDB `guitar-ritual` from version 2 to 3 in `assets/js/practice/store.ts`: add object stores `kept_weeks` (key `owner_id`) and `device` (key `name`) additively, leaving `day_states`, `outbox`, `streaks` unchanged; extend `PracticeStore.removeOwner` to delete the owner's `kept_weeks` record and the owner's `device` records (data-model.md § 1, § 2); mirror the two stores in the in-memory fallback `MemoryStore` (R-02, R-11). Cite data-model.md `KeptWeek.owner_id`.
- [X] T003 [P] Add Vitest cases for the v2→v3 upgrade and `removeOwner` covering both new stores in `assets/test/practice_store_v3.test.ts` (fake IndexedDB as in `assets/test/practice_streak_store.test.ts`).
- [X] T004 Add `Fretmonk.Practice.open_week/3` in `lib/fretmonk/practice.ex`: for the Monday–Sunday week containing a `date` that passes `date_in_window?/1`, return the seven `KeptDay` maps by reusing the per-day builders of `open/3`/`open_day/3` (no new content logic, no writes), plus the server day state per date, last streak snapshot, account locale and `confirmed_at`. Conform to data-model.md `KeptWeek.week_start`, `KeptWeek.week_end`, `KeptWeek.confirmed_at`, `KeptWeek.locale`, `KeptWeek.time_zone`, `KeptWeek.days`, `KeptWeek.streak`, `KeptDay.date`, `KeptDay.weekday`, `KeptDay.status`, `KeptDay.opening` (R-01). Every read scoped by `current_scope`.
- [X] T005 [P] Add ExUnit `test/fretmonk/practice_week_test.exs`: seven days Monday–Sunday, another user's plan never appears, `opening` for today equals the `load` reply for today minus `streak`, out-of-window date rejected (contracts/http-practice-week.md § Tests).
- [X] T006 Add `GET /practice/week` in `lib/fretmonk_web/router.ex` (scope piped through `:auth_json` plus `put_no_store`; next to the existing `:practice_json` scope) and `lib/fretmonk_web/controllers/practice_week_controller.ex` (`show/2`): params `date`, `tz` (invalid → `America/Sao_Paulo`); `200` body per contracts/http-practice-week.md including `schema` 1 (data-model.md `KeptWeek.schema`), `owner_id` (`KeptWeek.owner_id`) and a fresh `csrf_token` (`KeptWeek.csrf_token`); `401 {"status":"signed_out"}`, `422 {"status":"invalid"}`, `503 {"status":"retry"}`; `cache-control: no-store`; body never logged.
- [X] T007 [P] Add ExUnit `test/fretmonk_web/controllers/practice_week_controller_test.exs`: 200 with seven days and `cache-control: no-store`, 401 without session, 422 for bad or out-of-window date, owner isolation, `csrf_token` accepted by `POST /practice/facts`.
- [X] T008 Create `assets/js/practice/kept_week.ts`: types `KeptWeek`/`KeptDay` exactly as data-model.md § 1; `fetchKeptWeek(date, tz)`, `saveKeptWeek` (replace only on a `200` whose `owner_id` equals the current owner; any other outcome leaves the record unchanged, FR-002), `readKeptWeek(ownerId)`, `removeOthers(currentOwnerId)`, `usableForToday(week, ownerId, todayInZone, owedMarker)` (rule of data-model.md § 1 "Usable for offline start only when…"; a record whose `schema` differs from 1 is ignored — `KeptWeek.schema`), mirror `streak` into the `streaks` store (`KeptWeek.streak`). Uses `store.ts` from T002; text rendered later as plain text (FR-025).
- [X] T009 [P] Add Vitest `assets/test/kept_week.test.ts`: replace-on-200 only, failed/401/422/503 leaves record, `removeOthers`, `usableForToday` table (other owner, today outside week, owed marker, wrong schema, `status` empty/no_plan/ok).
- [X] T010 Create `assets/js/practice/host.ts` with the host interface (`load(date, weekday)`, `loadDay(date, weekday)`, `streak(date)`, `onConnection(cb)`) and `liveViewHost(hook)` wrapping the existing `pushEvent` calls with unchanged behaviour (R-05); refactor `assets/js/practice/engine.ts` so the `PracticeEngine` hook is a thin adapter over an exported `mountPracticeEngine(el, host)`; fact production, `session_id`, dates and timing code untouched (Principle III). Register nothing new in `assets/js/app.ts` yet.
- [X] T011 [P] Add Vitest `assets/test/host.test.ts` for `liveViewHost` (events and reply routing equal to the pre-refactor calls) and run the existing practice Vitest files to prove no regression (`npm --prefix assets test -- practice`).
- [X] T012 [P] Add every new client text in PT and EN (with plurals) to `assets/js/i18n/locales/en-US.json` and `assets/js/i18n/locales/pt-BR.json`: `practice.offline.plan_from`, `practice.offline.plan_updated`, `practice.offline.media`, `practice.offline.not_kept`, `practice.offline.refused`, `offline.notice.back_to_practice`, `account.sign_out.pending_warning` (plural), `account.sign_out.confirm`, `account.sign_out.cancel` — wording from contracts/ui-offline-practice.md; add the matching entries to `docs/system-design/strings.en-US.json` and `strings.pt-BR.json` (FR-028). Run `npm --prefix assets test -- catalog`.
- [X] T013 [P] Add the server-rendered shell/menu texts (shell heading/notice unchanged keys reused; sign-out warning container label if rendered server-side) in `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/pt_BR/LC_MESSAGES/default.po`, then `mix gettext.extract --merge`.

**Checkpoint**: storage v3, week read, kept-week module, host seam and texts ready.

---

## Phase 3: User Story 1 — Open today's practice with no connection (P1) 🎯 MVP

**Goal**: with a kept week, `/practice` opens today's blocks offline (or after 5 s without an answer), every device tool works, video/audio say they need a connection.

**Independent Test**: sign in, open `/practice` online (kept week refreshed), go offline, open `/practice` → blocks, timer, metronome, instructions, tablature, fretboard, chords; same with a route delayed by more than 5 s; empty day shows "nothing planned today".

### Tests for User Story 1

- [X] T014 [P] [US1] Add Vitest `assets/test/sw_route.test.ts` for the pure routing function `swRoute(request, state)` extracted from `sw.ts` (table in contracts/service-worker-offline.md § Navigation routing: `/practice` race 5 000 ms, other paths network-error-only, non-navigation untouched, owed-marker rows).
- [X] T015 [P] [US1] Add Vitest `assets/test/offline_shell.test.ts` for the boot decision table (contracts/service-worker-offline.md § Shell boot decision) and `assets/test/kept_week_host.test.ts` for `keptWeekHost` answering `load`/`loadDay` from the kept week (`ok`, `empty`, `no_plan`).
- [X] T016 [P] [US1] Add Playwright `e2e/tests/practice-offline-start.spec.ts` (`context.setOffline(true)` with service workers allowed; and a route delaying `/practice` over 5 s): blocks appear in order within 3 s (FR-029), timer starts with no network request, metronome runs, media notice `#practice-media-offline-<block_id>` shown, empty day state, installed-app start address `/practice`, no kept week → offline notice; plus an `@timing` offline timing probe (Principle III, plan.md Constitution Check III): with the context offline on the kept-plan `/practice`, run the metronome at 120 bpm with the same measurement as `e2e/tests/practice-metronome-timing.spec.ts` and assert every click interval within 5 ms. Lands in the `practice` project by prefix.

### Implementation for User Story 1

- [X] T017 [US1] Rebuild `lib/fretmonk_web/controllers/page_html/offline.html.heex` (and `offline/2` in `lib/fretmonk_web/controllers/page_controller.ex`) as the account-free app shell: link digested `app.css`/`app.js`, `body[data-offline-shell]`, `data-precache` listing the runtime static files (AudioWorklet modules, chime/metronome samples, fonts), top bar, `#practice-offline-root`, existing `#offline-notice` with `#try-again` (R-03; no account data, no new route). Update `test/fretmonk_web/controllers/offline_test.exs` accordingly.
- [X] T018 [US1] Extend `assets/js/sw.ts`: cache `fm-offline-v3` (delete older `fm-offline-*` on activate) holding `/offline` and every linked or `data-precache` `/assets/...` URL; atomic refresh on `{type:"refresh-shell"}` and `{type:"language-changed"}` (new cache replaces the old only when every file fetched); extract `swRoute` (T014) with the 5 000 ms race for `/practice` (late answer discarded), cached shell on network error for every other navigation, cache-first GETs of cached URLs; no `clients.claim()` (064 FR-013/FR-014). Make T014 pass.
- [X] T019 [US1] Add `keptWeekHost(week)` to `assets/js/practice/host.ts`: `load`/`loadDay` answer from `KeptDay.opening` and `KeptDay.status` of the requested date (same payload shape as the `load` reply), `streak` from `KeptWeek.streak`, `onConnection` from `connection.ts` (`assets/js/states/connection.ts`) (R-05). Day-state merge for resume is US2.
- [X] T020 [US1] Create `assets/js/offline_shell.ts`: boot decision per contracts/service-worker-offline.md (path `/practice` + usable week + today `ok` → `mountPracticeEngine(#practice-offline-root, keptWeekHost)`; `empty` → "nothing planned today" state; otherwise `#offline-notice`); language from `KeptWeek.locale` with fallback to the cached shell language (R-10); today computed in `KeptWeek.time_zone`. Wire it in `assets/js/app.ts` when `body[data-offline-shell]`. Make T015 pass.
- [X] T021 [US1] In `assets/js/practice/engine.ts` (and `render.ts` if the media sections live there): offline media notice `#practice-media-offline-<block_id>` in place of video and audio (neutral notice, 02 §8; R-13), loading the YouTube IFrame API / audio source lazily in place on `online`; timers and tools untouched.
- [X] T022 [US1] Wire refresh triggers in `assets/js/app.ts` (R-07): call `refreshKeptWeek()` (a debounced 2 s, idle-time, `cache: "no-store"` wrapper around `fetchKeptWeek`/`saveKeptWeek` in `assets/js/practice/kept_week.ts`) after `phx:page-loading-stop` on `/practice`, `/plan`, `/plans`, `/exercises*` when signed in and online, and on window event `phx:kept-week-stale`; post `{type:"refresh-shell"}` to the worker on each connected page load; never delays or interrupts practice (FR-002).
- [X] T023 [P] [US1] Push `kept-week-stale` after successful saves in `lib/fretmonk_web/live/plan_live.ex`, `lib/fretmonk_web/live/plans_live.ex` and `lib/fretmonk_web/live/exercise_editor_live.ex` (`push_event/3`, socket rebound) and add the listener in `assets/js/app.ts` (extends T022; edit `app.ts` after T022).
- [X] T024 [US1] Make the server-side `/practice` unchanged in protocol: confirm `lib/fretmonk_web/live/practice_live.ex` needs no change beyond the adapter (no edit expected); run `npm --prefix e2e run test:only -- practice-offline-start offline` and fix findings in T017–T022.

**Checkpoint**: US1 independently testable — offline `/practice` works from a kept week.

---

## Phase 4: User Story 2 — Offline results kept, shown pending, sent once (P1)

**Goal**: facts made offline survive reload/close, show as pending, are sent once, in order, on reconnect with no action.

**Independent Test**: offline, complete a block, log a tempo, finish session; reload offline; reconnect → facts sent once, Progress shows them on the practiced day; second window and dropped reply create no duplicates.

### Tests for User Story 2

- [X] T025 [P] [US2] Add ExUnit `test/fretmonk/practice_fact_idempotency_test.exs`: for each kind (`day_state`, `block_completed`, `block_restarted`, `session_completed`, `tempo_logged`, `tempo_deleted`) post the same fact twice → stored once; a fact for a deleted block/exercise/plan is accepted on its own `date` (US3/FR-011); a fact dated six days earlier is accepted (R-12). Fix server only if a case fails.
- [X] T026 [P] [US2] Add Vitest `assets/test/outbox_kept_week_csrf.test.ts`: on the shell the outbox `csrfToken` option reads `KeptWeek.csrf_token`; a `401` marks the owner's facts held (FR-021); `422` removes and reports once (FR-022); extend `assets/test/practice_outbox.test.ts` only where behaviour changed.
- [X] T027 [P] [US2] Add Playwright `e2e/tests/practice-offline-sync.spec.ts`: offline complete block + tempo + finish session → pending marks and waiting tag count; reload offline keeps them; reconnect → sent once and cleared; two windows and a dropped reply → once in Progress on the practiced day; reconnect with no window open sends at next opening. Uses `/test-support` fact readers (`/practice/sessions`, `/practice/tempo-entries`).

### Implementation for User Story 2

- [X] T028 [US2] In `assets/js/practice/outbox.ts` feed the `csrfToken` option from the owner's `KeptWeek.csrf_token` when no `csrf-token` meta exists (shell); keep order, single-sender lock, remove-only-after-confirmation unchanged (R-06; data-model.md § 3 reused as is — no new fact kind, FR-032).
- [X] T029 [US2] Implement offline resume in `keptWeekHost.load` (`assets/js/practice/host.ts`): merge, for `(owner, today, weekday)`, the server day state inside `KeptDay.opening` with the device `day_states` record when its `saved_at` is newer (data-model.md § 4, FR-031).
- [X] T030 [US2] End-of-session summary offline in `assets/js/practice/engine.ts` / `streak.ts`: streak from the last `KeptWeek.streak` plus the session just finished, or the "appears when the connection returns" text of spec 062 (FR-033).
- [X] T031 [US2] Storage failure and refusal texts in `assets/js/practice/engine.ts`: when `store.persistent === false` and offline, adding a fact shows `#practice-alert` with `practice.offline.not_kept`; with a connection nothing is shown (FR-023, R-11); a fact refused for good (`422`) shows `practice.offline.refused` once (FR-022).
- [X] T032 [US2] Run `npm --prefix assets test -- practice kept_week host` and `mix test test/fretmonk/practice_fact_idempotency_test.exs`, then `npm --prefix e2e run test:only -- practice-offline-sync practice-offline practice-tempo-offline`; fix findings.

**Checkpoint**: US1 + US2 deliver a complete, safe offline session (MVP complete).

---

## Phase 5: User Story 3 — A plan changed on another device is no problem (P2)

**Goal**: offline session runs from the kept plan, facts are accepted, the newer plan replaces it after reconnect without disturbing a running block.

**Independent Test**: keep a week on device A; change today's block on B (or delete the exercise); finish a session offline on A; reconnect → facts accepted on the practiced day, A shows B's plan, finished session not reopened.

### Tests for User Story 3

- [X] T033 [P] [US3] Add Playwright `e2e/tests/practice-offline-plan-change.spec.ts`: second browser context edits/deletes today's block; offline session finished on the first; reconnect → facts accepted on the right day, new plan shown within 5 s with no block running, "plan from" line gone, no reload (page navigation counter), finished session not reopened or moved; connection returning with a timer/metronome/tuner/recorder running changes nothing (SC-009).
- [X] T034 [P] [US3] Add Vitest `assets/test/offline_replace_plan.test.ts` for the replace decision: no replacement while a timer, metronome, tuner or recorder is active; replacement when idle; late `/practice` answer never swaps the screen.

### Implementation for User Story 3

- [X] T035 [US3] In `assets/js/offline_shell.ts` and `assets/js/practice/engine.ts`: on `online`, call `refreshKeptWeek()`; when the engine reports no running block and no active metronome, tuner or recorder, re-render in place from the refreshed week (no `location.reload()`), drop `#practice-plan-from`, announce `practice.offline.plan_updated` politely through `#practice-status`, and enable video and audio in place; while busy, defer until idle (FR-006, FR-011, FR-013, R-06).
- [X] T036 [US3] Verify server acceptance of facts for changed/removed blocks, exercises, plans and deleted accounts per FR-011 and the edge cases (T025 cases); fix `lib/fretmonk/practice.ex` `record_fact/2` only if a case fails, keeping the fact on its own `date`.
- [X] T037 [US3] Run `npm --prefix assets test -- offline_replace_plan offline_shell` and `npm --prefix e2e run test:only -- practice-offline-plan-change`; fix findings.

**Checkpoint**: US3 works on top of US1/US2.

---

## Phase 6: User Story 4 — Sign-out and shared devices keep the plan private (P2)

**Goal**: sign-out removes everything of the account (except recorder takes), warns first when facts wait, works offline and is finished at the server later; another account never sees the first's data.

**Independent Test**: keep a week, add pending facts offline, sign out → warning with count, Stay signed in changes nothing, Sign out anyway clears `kept_weeks`, outbox of the account and `fretmonk-owner`, recorder takes remain; offline sign-out then online `/practice` → sign-in; second account sees nothing of the first.

### Tests for User Story 4

- [X] T038 [P] [US4] Add ExUnit `test/fretmonk_web/controllers/session_controller_owed_test.exs`: `204` deletes the session token and later requests are signed out; `204` twice (no session); `403` without `X-Fretmonk-Sign-Out: owed`; `403` with `Sec-Fetch-Site: cross-site` (contracts/http-sign-out-owed.md § Tests).
- [X] T039 [P] [US4] Add Vitest `assets/test/sign_out_guard.test.ts`: 0 pending → proceeds at once; N > 0 → `#sign-out-warning` with count and plural, nothing removed before `#sign-out-confirm`; `#sign-out-cancel`/Escape restores button and focus; closing the menu disarms; offline path writes `device.sign_out_owed` and does not submit; extend `assets/test/session_owner.test.ts` for confirmed sign-out clearing the owner and expiry not clearing it (FR-021), and `removeOthers` on account change (FR-020).
- [X] T040 [P] [US4] Add Playwright `e2e/tests/account-sign-out-offline.spec.ts`: warning with count (SC-007), stay signed in, sign out anyway clears account data but keeps recorder takes, offline sign-out then online `/practice` → sign-in screen, second account sees nothing of the first, first account's held facts not sent for the second and sent when the first signs in again (US4 AS6). Lands in the `account` project by prefix.
- [X] T041 [P] [US4] Extend `assets/test/sw_route.test.ts` (T014 file) with the owed-sign-out rows: marker present + network → `POST /sign-out/device` first, marker deleted on `204`/`401`; marker + network error → cached shell.

### Implementation for User Story 4

- [X] T042 [US4] Add `POST /sign-out/device` in `lib/fretmonk_web/router.ex` under its own pipeline (`accepts ["json"]`, `:fetch_session`, `:fetch_current_scope`, no `:protect_from_forgery`) and `owed_sign_out/2` in `lib/fretmonk_web/controllers/session_controller.ex`: requires header `X-Fretmonk-Sign-Out: owed` and `Sec-Fetch-Site` equal to `same-origin` when present, else `403`; `204` after deleting the session token exactly as `DELETE /sign-out` does (live sockets disconnected, cookie cleared), `204` when no session. Make T038 pass.
- [X] T043 [US4] Create `assets/js/sign_out_guard.ts` (external hook `SignOutGuard`, pattern of `assets/js/two_press_delete.ts`): count the owner's pending outbox facts; press 1 with N > 0 shows `#sign-out-warning`, `#sign-out-confirm` (danger outline, the only danger colour) and `#sign-out-cancel` in place with focus on the warning text; proceeding runs `removeOwner`, clears streak and owner key (`assets/js/session_owner.ts`), then submits the form; offline writes `device.sign_out_owed` `{owner_id, at}` (data-model.md § 2), shows the shell signed-out notice and does not submit (R-09, FR-018, FR-019). Register in `assets/js/app.ts` hooks. Make T039 pass.
- [X] T044 [US4] Update `lib/fretmonk_web/components/account_menu.ex`: sign-out form gets `phx-hook="SignOutGuard"` with a unique id and the warning slot (`#sign-out-warning`, `#sign-out-confirm`, `#sign-out-cancel`; 44 px targets, accessible names, polite announcement; contracts/ui-offline-practice.md § Sign-out warning); keep the delivered one-step behaviour when N = 0.
- [X] T045 [US4] In `assets/js/session_owner.ts` clear the owner on confirmed sign-out (never on expiry) and call `removeOthers(current)` from `assets/js/practice/kept_week.ts` when `initSessionOwner().changed` before anything else runs (FR-020, R-08); other owners' outbox facts stay held.
- [X] T046 [US4] In `assets/js/sw.ts` read `device.sign_out_owed` before every navigation (IndexedDB from the worker): with a marker and a network answer call `POST /sign-out/device` with the required header, delete the marker on `204`/`401`, then fetch the navigation; with a network error serve the cached shell (contracts/service-worker-offline.md). Make T041 pass. `assets/js/offline_shell.ts` treats an owed marker as "no usable kept week" (`usableForToday`, FR-015).
- [X] T047 [US4] Run `mix test test/fretmonk_web/controllers/session_controller_owed_test.exs test/fretmonk_web/controllers/session_controller_test.exs`, `npm --prefix assets test -- sign_out_guard session_owner sw_route`, and `npm --prefix e2e run test:only -- account-sign-out-offline`; fix findings.

**Checkpoint**: US4 independently verifiable; privacy gate satisfied.

---

## Phase 7: User Story 5 — Plan age line and the way back from other screens (P3)

**Goal**: the offline practice screen says when the plan was last confirmed; other offline screens show the notice with "Back to today's practice" when a kept plan covers today.

**Independent Test**: open practice offline → "Plan from …" line; open `/plan` offline → notice with the link; after sign-out → notice without it; plan older than six days shows the date.

### Tests for User Story 5

- [X] T048 [P] [US5] Extend `assets/test/format.test.ts` with `formatConfirmedAt(iso, now, locale, tz)` cases: weekday + time within six days, date + time after, PT and EN, device zone.
- [X] T049 [P] [US5] Add Playwright `e2e/tests/offline-notice-back-to-practice.spec.ts`: with a kept plan `/plan`, `/` and other paths offline show `#offline-notice` and `#offline-notice-back-to-practice` linking `/practice`; no link without kept plan, after sign-out, or when today is outside the kept week; link opens the offline practice. Lands in the `shell` project by prefix. Add the `#practice-plan-from` assertions (shown only in kept-plan mode, absent online) to `practice-offline-start.spec.ts`.

### Implementation for User Story 5

- [X] T050 [US5] Add `formatConfirmedAt` to `assets/js/i18n/format.ts` (the one formatter for the line, VIII rule 3), driven by `KeptWeek.confirmed_at`, `KeptWeek.locale` and `KeptWeek.time_zone`. Make T048 pass.
- [X] T051 [US5] Render `#practice-plan-from` in `assets/js/practice/engine.ts` directly below the offline banner (`practice.offline.plan_from`, muted text token, no accent, no `role="status"`), only on the kept-week host and removed when the live plan replaces it (contracts/ui-offline-practice.md).
- [X] T052 [US5] In `assets/js/offline_shell.ts` show `#offline-notice-back-to-practice` (`.primary-button`, the page's only accent fill, `href="/practice"`, `offline.notice.back_to_practice`) when a usable kept week has today and the path is not `/practice`; no link otherwise (FR-014, FR-015, FR-030); add the markup slot (hidden by default) in `lib/fretmonk_web/controllers/page_html/offline.html.heex`.
- [X] T053 [US5] Run `npm --prefix assets test -- format offline_shell` and `npm --prefix e2e run test:only -- offline-notice-back-to-practice practice-offline-start`; fix findings.

**Checkpoint**: all five stories complete.

---

## Phase 8: Polish & cross-cutting

- [X] T054 [P] Update design docs in the same change (FR-028, Principle VIII): `docs/system-design/06-screens.md` rows "Practice session" and "Offline" (kept-plan mode, media offline notice, back-to-practice link) and the account menu composition (sign-out warning); `docs/system-design/03-domain-components.md` §26 (offline states, "Plan from" line, sign-out warning); confirm `strings.*.json` keys from T012.
- [X] T055 [P] Add Playwright `e2e/tests/practice-offline-layout.spec.ts` (lands in the `practice` project by prefix) automating the measurable layout checks of every new or changed screen state (Principle VIII, FR-027, SC-008): kept-plan `/practice` offline (`#practice-plan-from`, `#practice-media-offline-<block_id>`), `/offline` with `#offline-notice-back-to-practice`, and the account menu with `#sign-out-warning` open (`#sign-out-confirm`, `#sign-out-cancel`). At 320 px and 1440 px wide, in both themes and PT and EN: no horizontal overflow (`document.documentElement.scrollWidth <= clientWidth`), every interactive element at least 44 × 44 px, and each new element's left/right edges aligned to its page container; also keyboard reachability with visible focus. Fix findings in the touched files.
- [X] T056 Run `npm --prefix e2e run test:only -- practice-offline-layout conformance-audit offline account-install-app system-states-offline practice-metronome-timing practice-summary practice-streak-summary account-menu a11y brand shell landing-isolation audit-045-layout i18n-pseudo-layout design-conformance-layout` (the new specs plus the delivered specs affected by T010's engine mount refactor, T017's rebuilt `/offline` shell and T044's account menu, and the conformance audit for `/practice` and `/offline`); fix regressions.
- [X] T057 Run `npm --prefix e2e run check:groups -- --union`; if the `practice`, `account` or `shell` group exceeds 400 tests, split by feature area in `e2e/groups.json` (never copy the list elsewhere).
- [X] T058 Final gate: run `mix precommit` and `scripts/check.sh fast`, then re-run T056's `test:only` command together with the feature's new specs (`npm --prefix e2e run test:only -- practice-offline-start practice-offline-sync practice-offline-plan-change account-sign-out-offline offline-notice-back-to-practice`); fix all findings. Do not run the full browser suite (AGENTS.md). Real-hardware and picture checks are listed under "Pre-merge manual verification" at the end of this file.
  - Final gate result (2026-12-30): `mix precommit` and `scripts/check.sh fast` green (a few timing-sensitive tests flaked under load and passed alone); the new specs, T056 specs, offline/install-app/sign-out specs, practice-metronome-timing and conformance-audit green; `i18n-pseudo-layout` 32/32 green (`--workers=1`). Accepted known failure: `audit-045-layout.spec.ts:617` (L5, L7), same 56.84375 px offset on `main` (CI run 52547954435, 2026-12-29), not caused by this feature.

---

## Dependencies & Execution Order

- Phase 1 → Phase 2 (blocks all stories) → Phases 3–7 → Phase 8.
- Inside Phase 2: T002 → T003, T008; T004 → T005, T006 → T007; T008 needs T002; T010 independent of T004; T012, T013 independent.
- **US1 (P1)**: needs Phase 2. T017/T018/T019 independent of each other, T020 needs T017+T019, T021 needs T010, T022 needs T008, T023 edits `app.ts` after T022.
- **US2 (P1)**: needs US1 (offline start) for its e2e; T028–T031 need T010/T019; T025/T026 need only Phase 2.
- **US3 (P2)**: needs US1 and US2 (T035 builds on T020, T028).
- **US4 (P2)**: needs Phase 2 and T018 (T046 edits `sw.ts`); otherwise independent of US2/US3. T045 follows T043.
- **US5 (P3)**: needs US1 (shell, engine). T050 independent; T051 and T052 edit files also touched by US1/US3 — run after them.
- Same-file tasks are not [P]: `assets/js/app.ts` (T022, T023, T043, T020), `assets/js/practice/engine.ts` (T010, T021, T030, T031, T035, T051), `assets/js/practice/host.ts` (T010, T019, T029), `assets/js/sw.ts` (T018, T046), `assets/js/offline_shell.ts` (T020, T035, T052).

## Parallel Execution Examples

- Phase 2 after T002: T003 ‖ T004; then T005 ‖ T006 ‖ T008 ‖ T010 ‖ T012 ‖ T013 (distinct files).
- US1 tests: T014 ‖ T015 ‖ T016. US1 code: T017 ‖ T018 ‖ T019 ‖ T021.
- US2 tests: T025 ‖ T026 ‖ T027.
- US4: T038 ‖ T039 ‖ T040 ‖ T041 (tests) then T042 ‖ T043 (server vs client) ‖ T044.
- With two developers after Phase 2: one takes US1→US2→US3→US5, the other US4 (only T046 waits for T018).

## Implementation Strategy

- **MVP = Phase 1 + Phase 2 + US1 + US2** (offline start plus safe pending facts; a start without facts kept would lose work, Principle I). Validate at that checkpoint with T016, T027, T032.
- Increment 2: US3 (plan change handling), US4 (privacy gate — must ship before the feature goes out, Principle IV).
- Increment 3: US5 (trust line and notice link), then Phase 8.
- Each phase ends with a targeted run (`test:only`, never the full suite); the last task runs `mix precommit` and `scripts/check.sh fast`.

### Pre-merge manual verification

Not checkbox tasks; the operator performs them on real hardware before merging (quickstart.md "Pre-merge manual verification") and records the results in the PR.

- Mid-range phone, airplane mode: today's blocks visible and the timer startable within 3 s (FR-029, SC-001); record the measured time
- Same phone, 30-minute offline session: metronome within 5 ms per click by the documented 064/052 measurement procedure (SC-002, Principle III)
- Compare `/practice` (kept-plan mode), `/offline` (with the back-to-practice link) and the account menu sign-out warning with their pictures at 1440 px wide, and check them at 320 px wide, in both themes (Principle VIII)
