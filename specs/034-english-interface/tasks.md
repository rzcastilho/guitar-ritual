# Tasks: English Interface

**Input**: Design documents from `specs/034-english-interface/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 … R-12), data-model.md, contracts/ (`language-resolution.md`, `live-events.md`, `ui-language-control.md`, `catalogs-and-formats.md`), quickstart.md

**Tests**: Included. The spec requires automated checks (FR-005 parity, FR-011 pseudo-language layout, FR-012 stub language), and the plan lists test files for every area.

**Organization**: Tasks are grouped by user story so each story can be implemented and tested on its own.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1 to US4, from spec.md
- Paths are relative to the repository root. Server code is in `lib/fretmonk/` and `lib/fretmonk_web/`, client code in `assets/js/`, Vitest in `assets/test/`, ExUnit in `test/`, Playwright in `e2e/`.
- "Cite" lines point to the canonical constraint in `data-model.md`; they are not restated here.

---

## Phase 1: Setup

**Purpose**: Configuration and file renames every later task relies on.

- [X] T001 Add `config :fretmonk, :languages` (pt-BR first, then en-US) and `config :fretmonk, :default_language` in `config/config.exs`, with the entry fields and rules of data-model.md "Supported language" (`code`, `gettext`, `content`, `native_name`)
- [X] T002 [P] Rename `assets/js/i18n/locales/en.json` to `en-US.json` and update every import and reference (`assets/js/i18n/catalog.ts`, `assets/test/catalog.test.ts`, any other importer found with a repository grep for `locales/en`)
- [X] T003 [P] Make existing tests keep Portuguese (research R-11): add `accept-language: pt-BR` to `build_conn/0` in `test/support/conn_case.ex` and set `use.locale: "pt-BR"` in `e2e/playwright.config.ts`

---

## Phase 2: Foundational (blocking prerequisites)

**Purpose**: The language list, the locale-resolution plumbing, the catalog fallback and complete en catalogs. Every story needs these.

**⚠️ CRITICAL**: No user story work starts until this phase is complete.

- [X] T004 Create `lib/fretmonk/languages.ex` (`Fretmonk.Languages`): `all/0`, `codes/0`, `supported?/1`, `fetch!/1`, `source/0`, `default/0`, `gettext_locale/1`, `content/1`, `from_accept_language/1`, all reading the config from T001 at runtime; implement the parsing rules of research R-02 and the table in `contracts/language-resolution.md`
- [X] T005 [P] Unit tests for `Fretmonk.Languages` covering every row of the Accept-Language table (including 1 KB / 20-entry truncation, invalid weights, case-insensitivity) in `test/fretmonk/languages_test.exs`
- [X] T006 Update `lib/fretmonk_web/gettext.ex`: remove the `locales:` restriction so every `priv/gettext` directory compiles, and override `handle_missing_translation/5` and `handle_missing_plural_translation/7` to return the interpolated `pt_BR` text (research R-06)
- [X] T007 [P] Fill the 27 empty en msgstrs (10 in `priv/gettext/en/LC_MESSAGES/default.po`, 17 in `priv/gettext/en/LC_MESSAGES/errors.po`) and add the `page_title.*` gaps found by `mix gettext.extract --merge`
- [X] T008 [P] Update `assets/js/i18n/catalog.ts`: `LOCALES` registers `pt-BR` and `en-US`; `t()`/`tn()` look up the active catalog, then `pt-BR`, then return the key (log outside production), per `contracts/catalogs-and-formats.md`
- [X] T009 Create `lib/fretmonk_web/plugs/locale.ex` (`FretmonkWeb.Plugs.Locale`): session `"locale"` when supported, else `Languages.from_accept_language/1`; call `Gettext.put_locale/2` and assign `:locale`; add it to `lib/fretmonk_web/endpoint.ex` after `Plug.Session` and before the router
- [X] T010 Add `UserAuth.put_locale/2` and call it right after `fetch_current_scope` in the `:browser`, `:auth_json` and `:practice_json` pipelines (`lib/fretmonk_web/router.ex`, `lib/fretmonk_web/user_auth.ex`): signed in uses the account language and writes session `"locale"`; signed out uses the browser rule and clears the session key on sign-out (`contracts/language-resolution.md` "Outputs of resolution")
- [X] T011 Call `Gettext.put_locale/2` with the scope user's `locale` and assign `:locale` in `UserAuth.on_mount(:require_authenticated)` in `lib/fretmonk_web/user_auth.ex`
- [X] T012 [P] Make `<html lang>` follow the active language: `lib/fretmonk_web/components/layouts.ex` (`html_lang/0` returns the assigned code), `lib/fretmonk_web/components/layouts/root.html.heex`, and remove the hard-coded `pt-BR` in `lib/fretmonk_web/controllers/page_html/offline.html.heex`
- [X] T013 Add a catalog parity test in `test/fretmonk_web/catalog_parity_test.exs`: every `.pot` msgid in `default` and `errors` has a non-empty msgstr in every configured language, and every configured language has `assets/js/i18n/locales/<code>.json`; add `gettext.extract --check-up-to-date` to the `precommit` alias in `mix.exs`
- [X] T014 [P] Extend `assets/test/catalog.test.ts`: every file in `locales/` is registered in `LOCALES`, identical key sets and plural shapes, non-empty values, pt-BR runtime fallback, and `fretboard.note.*` identical across languages

**Checkpoint**: Locale is resolved on every request and LiveView mount; catalogs are complete and checked. Stories can start.

---

## Phase 3: User Story 1 - Use Fretmonk in English (Priority: P1) 🎯 MVP

**Goal**: Interface language follows the browser for signed-out visitors and the account for signed-in users; new accounts start with the detected language, existing accounts keep Portuguese.

**Independent Test**: Open the product with `Accept-Language` set to English, Portuguese, Spanish and none: the interface (and `<html lang>`) is English, Portuguese, English, English. An English account signing in from a `pt-BR` browser sees English.

### Tests for User Story 1

- [X] T015 [P] [US1] Plug and pipeline tests for precedence, error pages and `<html lang>` in `test/fretmonk_web/plugs/locale_test.exs`
- [X] T016 [P] [US1] Accounts tests: new account gets the detected language, an existing account keeps `pt-BR` on conflict, invalid locale rejected, in `test/fretmonk/accounts_test.exs`
- [X] T017 [P] [US1] Playwright detection spec (`pt-BR`, `en-US`, `es-ES`, no header; account language overrides browser; second context) in `e2e/tests/i18n-detection.spec.ts`

### Implementation for User Story 1

- [X] T018 [US1] Update `lib/fretmonk/accounts/user.ex`: `identity_changeset/2` no longer casts `locale` and validates it with `validate_inclusion(:locale, Languages.codes())`; locale is set by the context. Constraints per data-model.md `users.locale`
- [X] T019 [US1] Add `User.locale_changeset/2` (casts `locale`, inclusion in `Languages.codes()`) in `lib/fretmonk/accounts/user.ex`; follows data-model.md `users.locale`
- [X] T020 [US1] Change `Accounts.sign_in_with_identity/2` in `lib/fretmonk/accounts.ex` to take the detected language and set `locale` on insert only; leave `:locale` out of the upsert `on_conflict: {:replace, …}` list (research R-04; data-model.md `users.locale`)
- [X] T021 [US1] Pass the resolved locale to `sign_in_with_identity` in `lib/fretmonk_web/controllers/auth_controller.ex`
- [X] T022 [US1] Verify and fix any remaining untranslated server or client string on the signed-out and signed-in screens (empty states, validation, flash, page titles, accessible names) against the registry routes in `docs/system-design/06-screens.md`; add missing keys to both catalogs. Extend `catalog_coverage_test.exs` (locale `xx`) as needed

**Checkpoint**: US1 works alone: English and Portuguese are chosen from browser or account.

---

## Phase 4: User Story 2 - Switch language from the account menu (Priority: P1)

**Goal**: A signed-in user changes language from the account menu at once, the choice is saved, and nothing in progress is lost.

**Independent Test**: Switch pt-BR to en-US in the menu, reload and sign in from a second context: English in both. With the exercise editor holding typed text and a practice timer running, the text stays and the timer keeps counting. An injected save failure restores the previous language with a notice.

### Tests for User Story 2

- [X] T023 [P] [US2] `Accounts.update_locale/2` tests (`{:ok, user}`, `{:error, :invalid}`, `{:error, :db_error}` from the `:locale_save` seam) in `test/fretmonk/accounts_test.exs`
- [X] T024 [P] [US2] LiveView tests for the `language:set` replies, same-as-stored, invalid code, fault seam, and the control markup (ids in `contracts/ui-language-control.md`, absent when signed out) in `test/fretmonk_web/live/language_switch_test.exs`
- [X] T025 [P] [US2] Vitest tests for the `LanguageControl` hook (optimistic change, `seq`, rollback on `ok:false` / 5 s timeout, rejoin window, no resend for the selected option) in `assets/test/language_control.test.ts`
- [X] T026 [P] [US2] Vitest tests that each subscriber re-renders on `fm:language-changed` with state unchanged, one per module, in `assets/test/language_rerender.test.ts`
- [X] T027 [P] [US2] Playwright switch spec (≤ 2 interactions, editor fields/clips/tablature survive, running timer keeps counting, reload and second context keep the choice, injected failure) in `e2e/tests/i18n-switch.spec.ts`
- [X] T070 [P] [US2] Playwright offline-facts case (FR-010): with the practice session offline and facts queued in the outbox (`assets/js/practice/outbox.ts`), switch language, then reconnect; the queued facts survive the switch and the LiveView rejoin and are all delivered once, in `e2e/tests/i18n-switch.spec.ts`

### Implementation for User Story 2

- [X] T028 [US2] Add `Accounts.update_locale/2` in `lib/fretmonk/accounts.ex` with the `maybe_fail!(:locale_save, …)` seam, mirroring `update_theme/2`; states per data-model.md `users.locale`
- [X] T029 [US2] Handle `language:set` in `lib/fretmonk_web/live/frame_hooks.ex` per `contracts/live-events.md` (reply shapes, update `current_scope.user`, `Gettext.put_locale/2`, log `locale_save_failed` with `user_id` only)
- [X] T030 [US2] Add the test seam `POST /__test__/account/fail-next-locale-save` in `lib/fretmonk_web/router.ex` and `lib/fretmonk_web/controllers/test_support_controller.ex` (test-route builds only)
- [X] T031 [P] [US2] Add `account.language.{label,saved,saving,not_saved,announce}` to both server catalogs (`priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po`, `default.pot`) and both client catalogs (`assets/js/i18n/locales/{pt-BR,en-US}.json`)
- [X] T032 [US2] Add `language_control/1` to `lib/fretmonk_web/components/account_menu.ex` as the first preference in `account_menu/1`, following `contracts/ui-language-control.md` (segmented control, `native_name` labels, ids, `aria-pressed`, `phx-update="ignore"`, 44-point targets, signed-in only)
- [X] T033 [US2] Create `assets/js/i18n/language_control.ts` (`LanguageControl` hook): optimistic `<html lang>` change, `fm:language-changed` event, `language:set` push with `seq`, saving indicator after 300 ms, success path (service worker message, `liveSocket` rejoin), failure rollback and announcement
- [X] T034 [US2] Register the hook in `assets/js/app.ts`; make `assets/js/states/connection.ts` suppress the offline banner during the `languageRejoin` window (≤ 5 s); make `assets/js/sw.ts` refresh the cached `/offline` page on `{type: "language-changed"}`
- [X] T035 [P] [US2] Subscribe to `fm:language-changed` (re-render labels from the current model, no state reset, unsubscribe on destroy) in `assets/js/practice/`
- [X] T036 [P] [US2] Same for the plan board in `assets/js/plan/`
- [X] T037 [P] [US2] Same for `assets/js/tablature/` and `assets/js/fretboard/`
- [X] T038 [P] [US2] Same for `assets/js/exercise_editor.ts`, and confirm `phx-auto-recover` restores fields, clips, audio, tablature and fretboard drafts across the rejoin
- [X] T039 [P] [US2] Same for `assets/js/clip_player/` and `assets/js/audio_player/`
- [X] T040 [P] [US2] Same for save indicators, connection/offline states and theme control announcements in `assets/js/states/`
- [X] T041 [P] [US2] Update `docs/system-design/02-components.md` § 6.3 (language preference in the account menu list) and `docs/system-design/04-patterns.md` § 6.3 ("The control is the first preference of the account menu (02 § 6.3)")

**Checkpoint**: US1 and US2 both work; the account language is switchable and persistent.

---

## Phase 5: User Story 3 - Localized formats, names and content (Priority: P2)

**Goal**: Plurals, dates, times, numbers and ordinals follow the language; music names are translated while note names and intervals stay identical; team content shows in the interface language with whole-item Portuguese fallback; gallery search and plan copy use the shown language.

**Independent Test**: In each language, a screen with counts, dates, a template with no English text and an own Portuguese exercise shows correct plurals and formats, Portuguese fallback for the template, and unchanged own text.

### Tests for User Story 3

- [X] T042 [P] [US3] Vitest tests for `formatDecimal`, `formatSpeed`, `formatTime`, `formatDayMonth`, `formatRelativeDay`, `formatOrdinal` in both languages in `assets/test/format.test.ts`
- [X] T043 [P] [US3] ExUnit tests for `FretmonkWeb.Format.decimal/2` and `ordinal/1` in `test/fretmonk_web/format_test.exs`
- [X] T044 [P] [US3] Tests for `Templates.localize/2` (whole-item fallback, no mixed fields), library name search and order on the localized `name_key`, in `test/fretmonk/templates_test.exs`
- [X] T045 [P] [US3] Tests for `Gallery.localize/2`, search on the shown text, and `fetch_for_copy` in `test/fretmonk/gallery_test.exs`; copy in the copier's language with fallback in `test/fretmonk/plans_test.exs`
- [X] T071 [P] [US3] Tests that a push writes `exercise_template_texts.name_key` (via `NameKey.normalize/1`) and `gallery_plan_texts.search_text` for every text row, and that a re-push updates them after a name or title change, in `test/fretmonk/team_content_test.exs`
- [X] T046 [P] [US3] Playwright content spec (template with no en text shows in Portuguese, own exercise unchanged, gallery search by English title, copy creates English names, scale/chord names translated with note names equal) in `e2e/tests/i18n-content.spec.ts`

### Implementation for User Story 3

- [X] T047 [US3] Generate the migration with `mix ecto.gen.migration localize_team_content` in `priv/repo/migrations/`: add `exercise_template_texts.name_key` and `gallery_plan_texts.search_text`, the generated `gallery_plan_texts.search_document` and its GIN index `gallery_plan_texts_search_index`, backfilling with `NameKey.normalize/1`; column definitions per data-model.md `exercise_template_texts.name_key`, `gallery_plan_texts.search_text`, `gallery_plan_texts.search_document`
- [X] T048 [US3] Update the Ecto schemas for the new columns (`name_key` on the template text schema, `search_text` on the gallery text schema; `search_document` is read-only) under `lib/fretmonk/`, per data-model.md `exercise_template_texts.name_key`, `gallery_plan_texts.search_text`
- [X] T049 [US3] Write `name_key` and `search_text` on every push in `lib/fretmonk/team_content.ex` (data-model.md `exercise_template_texts.name_key`, `gallery_plan_texts.search_text`)
- [X] T050 [US3] Add `Templates.localize/2` in `lib/fretmonk/templates.ex` (one query, all text fields from the language row or all from the main row); change library name search and order to `coalesce(t.name_key, e.name_key)` for template rows; remove the `@display_language "pt"` constant
- [X] T051 [US3] Add `Gallery.localize/2` in `lib/fretmonk/gallery.ex`; make the gallery filter left-join the user's language text and match `coalesce(t.search_document, p.search_document)`; add `fetch_for_copy(lang)`; remove the `@display_language "pt"` constant
- [X] T052 [US3] Call the localize overlays with `Languages.content(scope.user.locale)` in every read path that shows team text: exercise library and editor template view, plan and practice payloads, gallery list, plan page and gallery exercise page (LiveViews and controllers under `lib/fretmonk_web/`)
- [X] T053 [US3] Update `Plans.copy_ready_plan/4` in `lib/fretmonk/plans.ex` to copy the localized item (plan title, `origin.source_title`, exercise `name`/`name_key`/`instructions`) for the copier's content language, then run `ReadyCopy.assign_names/3` on those names (research R-09; data-model.md `exercise_template_texts.name_key`)
- [X] T054 [P] [US3] Create `lib/fretmonk_web/format.ex` (`FretmonkWeb.Format` with `decimal/2`, `ordinal/1`) and add `format.ordinal.*` keys to the server catalogs
- [X] T055 [P] [US3] Extend `assets/js/i18n/format.ts` with the formatters of `contracts/catalogs-and-formats.md` (all via `Intl` and `currentLocale()`), and add `format.ordinal.{one,two,few,other}` to both client catalogs (pt-BR has only `other`)
- [X] T056 [US3] Replace inline `toLocaleString`/`DateTimeFormat` calls with the new formatters in `assets/js/clip_player/view.ts`, `assets/js/audio_player/view.ts`, `assets/js/practice/engine.ts` and `assets/js/practice/render.ts`; keep durations, tempos, media times and timers unchanged
- [X] T057 [P] [US3] Complete en values for scale, chord, category, level and weekday keys (`fretboard.scale.*`, `fretboard.chord.*`, `category.*`, `progress.month.*`, …) on both sides and add the test that `fretboard.note.*` and interval labels from `formulas.json` match across languages (research R-08)
- [X] T058 [P] [US3] Correct the "Dó, Ré, Mi in Portuguese" bullet in `docs/system-design/04-patterns.md` § 6.1 to "letter names (C, F♯, B♭) in both languages"

**Checkpoint**: US1 to US3 work; formats, music terms and team content are right in both languages.

---

## Phase 6: User Story 4 - Layout tolerates longer text and new languages (Priority: P3)

**Goal**: Every registry route fits strings 40% longer, and a third language needs only catalogs plus one list entry.

**Independent Test**: The pseudo-language layout spec passes for every registry route at 320 and 1440; the stub-language tests pass with no production file changes.

### Tests for User Story 4

- [X] T059 [P] [US4] Playwright pseudo-layout spec in `e2e/tests/i18n-pseudo-layout.spec.ts`: every registry route (reuse `VISITS` and `registryRoutes()` from `e2e/support/conformance.ts`), signed out and in, at 320 and 1440, using `expectLayoutSound`; a registry route without a visit fails
- [X] T060 [P] [US4] ExUnit stub-language test (`async: false`, `Application.put_env/3` adds `es-ES`) proving detection, a third menu option, `language:set` saving `es-ES`, `<html lang="es-ES">`, in `test/fretmonk_web/language_stub_test.exs`
- [X] T061 [P] [US4] Vitest stub-language test registering an `es-ES` catalog and asserting `formatDecimal(0.75)` is `0,75` and `formatTime` is 24 h, in `assets/test/language_stub.test.ts`

### Implementation for User Story 4

- [X] T062 [US4] Add the `qps-ploc` pseudo-language on the server, only when `Application.compile_env(:fretmonk, :test_routes)` is true: missing-translation callbacks in `lib/fretmonk_web/gettext.ex` return the pt_BR text expanded by 40% in `⟦…⟧` with placeholders intact; honor session `"pseudo_locale"` in `lib/fretmonk_web/plugs/locale.ex` and `UserAuth.on_mount`; add `POST /__test__/locale/pseudo` to `lib/fretmonk_web/router.ex` and the test support controller
- [X] T063 [P] [US4] Create `assets/js/i18n/pseudo.ts` (`pseudoize`, rules in `contracts/catalogs-and-formats.md`) and register `qps-ploc` in `catalog.ts` only when `<html lang>` is `qps-ploc` at boot; add a Vitest test in `assets/test/pseudo.test.ts`
- [X] T064 [US4] Add a `VISITS` entry for every registry route that lacks one in `e2e/support/conformance.ts`, then fix every overflow, clipping or overlap that T059 reports (buttons grow, chips wrap, segmented controls wrap to two rows) in the affected components and styles
- [X] T065 [US4] Confirm no pseudo-language or stub language is reachable in a `prod` build (compile-time guard check) and that `Languages` needs no code change for a third language

**Checkpoint**: All four stories are done.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [X] T066 [P] Run the full Playwright suite with `use.locale: "pt-BR"` and fix Portuguese-assertion regressions in `e2e/tests/`
- [X] T067 [P] Run `docs/system-design/` consistency check: `02-components.md` § 6.3, `04-patterns.md` § 5.3/§ 6; `06-screens.md` registry rows unchanged
- [X] T068 Run the `quickstart.md` validation sections 1 to 3 and fix any failure
- [X] T069 Run `mix precommit` (compile with warnings as errors, gettext check, format, tests) plus `cd assets && npm run typecheck && npm test`, and fix any pending issue

---

## Dependencies & Execution Order

### Phase dependencies

- **Setup (1)**: no dependencies
- **Foundational (2)**: after Setup; blocks all stories
- **US1 (3)** and **US2 (4)**: after Foundational; US2 reuses `User.locale_changeset/2` from T019, so do T018 to T019 first (or in the same pass)
- **US3 (5)**: after Foundational; `Templates.localize/2` needs the account locale from T011
- **US4 (6)**: after Foundational; T059 benefits from all earlier copy work, T062 needs T009 and T011
- **Polish (7)**: after the desired stories

### Within stories

- T001 → T004 → T005/T006/T009; T009 and T010 and T011 before US1 tests
- T018 → T019 → T020 → T021; T028 → T029 → T032 → T033 → T034; T070 after T033 and T034
- T047 → T048 → T049 → T050/T051 → T052 → T053; T071 before T049
- T062 before T064

### Parallel opportunities

- Setup: T002 and T003 in parallel
- Foundational: T005, T007, T008, T012, T014 in parallel once T004 is done
- US2: T035 to T041 touch different files and run in parallel after T033
- US3: T042 to T046 and T071 tests, and T054, T055, T057, T058 in parallel

## Parallel Example: User Story 2

```text
# After T033, the per-module subscribers touch different directories:
Task: "Subscribe to fm:language-changed in assets/js/practice/"
Task: "Subscribe to fm:language-changed in assets/js/plan/"
Task: "Subscribe to fm:language-changed in assets/js/tablature/ and assets/js/fretboard/"
Task: "Subscribe to fm:language-changed in assets/js/clip_player/ and assets/js/audio_player/"
```

## Implementation Strategy

### MVP first (US1)

1. Phase 1 and Phase 2
2. Phase 3 (US1): detection and account language
3. Validate with `i18n-detection.spec.ts` and the plug tests

### Incremental delivery

1. US1 → English interface is chosen automatically (MVP)
2. US2 → explicit switch without losing work (also P1; ship together with US1 for launch)
3. US3 → formats, music terms and team content
4. US4 → layout guarantee and extensibility proof

## Notes

- Constrained fields cite `data-model.md` and their `Entity.field`; do not restate the constraints.
- Commit after each task or logical group. `mix precommit` is the final gate.

### Pre-merge manual verification

- Run `mix phx.server`, sign in with the simulated provider, switch to English, and compare the screens with their pictures in `06-screens.md` § 2 at 1440 and 320 points wide; record the result in the PR.
- Open the account menu in both languages and compare its composition with `02-components.md` § 6.3; record the result in the PR.
