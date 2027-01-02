---

description: "Task list for feature 069: Pro tools and copied material"
---

# Tasks: Pro tools and copied material

**Input**: Design documents from `/specs/069-pro-only-tools/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 … R-12), data-model.md,
contracts/server-write-rules.md, contracts/client-capabilities.md, contracts/ui-pro-tools.md,
quickstart.md

**Tests**: Included. The constitution requires automated tests for server domain logic and the client
engine, and quickstart.md lists the checks each story needs.

**Organization**: Tasks are grouped by user story so each can be implemented and tested on its own.
Every tier value is read from `Fretmonk.Entitlements`; no task adds a migration, a tier value, a
capability, a price or a dependency (FR-001, FR-022, data-model.md "No migration").

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an unfinished task)
- **[Story]**: User story of spec.md (US1 … US6). Setup, Foundational and Polish tasks carry none
- Field citations name `data-model.md` and the exact `Entity.field`; the canonical constraint lives there

## Path Conventions

Phoenix monolith (plan.md "Source Code"): server in `lib/fretmonk/`, web in `lib/fretmonk_web/`, device
code in `assets/js/`, device tests in `assets/test/`, ExUnit in `test/`, browser tests in `e2e/tests/`,
texts in `priv/gettext/` and `assets/js/i18n/locales/`, design docs in `docs/system-design/`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Empty containers the later phases fill. No behavior yet.

- [X] T001 Create the Gettext domain `pro`: `priv/gettext/pro.pot` and `priv/gettext/{en,pt_BR}/LC_MESSAGES/pro.po` with the plural-forms headers of the existing `limits.po` files
- [X] T002 [P] Add placeholder spec files with a single `describe` each, named so existing Playwright projects select them (plan.md "Source Code", R-12): `e2e/tests/practice-metronome-pro.spec.ts`, `e2e/tests/practice-pro-tools.spec.ts`, `e2e/tests/exercises-pro-material.spec.ts`, `e2e/tests/fretboard-pro-material.spec.ts`, `e2e/tests/plan-pro-note-reader.spec.ts`; confirm with `npm --prefix e2e run check:groups` that each lands in exactly one group and `e2e/groups.json` stays unchanged
- [X] T003 [P] Create the empty client module `assets/js/pro_tools.ts` (exports declared per contracts/client-capabilities.md, bodies throw "not implemented") and import it from `assets/js/app.ts` only where later tasks need it (no import yet)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: The one derived list, the delivery of it to every screen, the shared client module (parse, Pro tag, explanation), the refusal notice and the test helpers.

**⚠️ CRITICAL**: No user story starts before this phase is done.

- [X] T004 Add `locked_tools/1` to `lib/fretmonk/entitlements.ex` per contracts/server-write-rules.md: sorted capability names in the Pro set and absent from the subject's set, `[]` on Pro and on an unknown tier; derive from the existing capability sets and write no capability name or tier value anywhere else (R-01, FR-001)
- [X] T005 [P] Unit-test `locked_tools/1` (Pro → `[]`, Free → the eight names, unknown tier → `[]`, `:view_*` never listed) in `test/fretmonk/entitlements_test.exs`
- [X] T006 [P] Extend the single-source scan in `test/fretmonk/entitlements_single_source_test.exs` to the new modules and to `assets/js/pro_tools.ts`: no capability-by-tier table, no tier name mapped to a capability, outside `lib/fretmonk/entitlements.ex` (FR-001, SC-010)
- [X] T007 [P] Add the `pro.*` keys to `assets/js/i18n/locales/en-US.json` and `assets/js/i18n/locales/pt-BR.json` per contracts/ui-pro-tools.md: `pro.tag`, `pro.close`, `pro.explain.lead`, one `pro.explain.<capability>` sentence for each of the eight Pro capabilities (what the tool does, no price, no purchase, no trial), and `pro.error.what_to_do`; extend `assets/test/catalog.test.ts` expectations so a missing key in either language fails (FR-004, FR-020)
- [X] T008 Implement `assets/js/pro_tools.ts` per contracts/client-capabilities.md: `parseLockedTools` (invalid or missing → empty set, FR-018), `isLocked`, `proTag(id)` (Tag of `02-components.md` §8, text `t("pro.tag")`), `openExplanation(anchor, cap)` (inline Informational notice `#pro-explanation`, `role="status"`, close button `#pro-explanation-close`, inserted in the flow after the anchor's row, focus stays on the anchor, at most one open, Escape and any other control close it, no focus trap), `closeExplanation()`; it holds only the control→capability mapping and `pro.explain.<capability>` keys, never a tier table, and never calls the metronome, timer, players, recorder, Note Reader or `assets/js/feature_use.ts` (R-06, R-07, FR-003, FR-023)
- [X] T009 [P] Vitest for `pro_tools.ts` in `assets/test/pro_tools.test.ts` (new): parse valid/invalid/missing, tag text in both locales, explanation opens inline after the anchor, one at a time, Escape/close/other control close it, `role="status"`, no `focus()` call moves focus off the anchor, no `feature_use` call, no price or purchase text in any `pro.explain.*` string
- [X] T010 Implement the server refusal notice `<.pro_notice>` in `lib/fretmonk_web/components/limit_components.ex` (Neutral Limit-style notice of feature 068: attrs `id`, `part`; `role="alert"`, `tabindex="-1"`, focus on appearance by the existing in-place-notice pattern; lead phrase naming the Pro part from the `pro` domain, then `pro.error.what_to_do`; no price, no purchase link) per R-09 and contracts/ui-pro-tools.md last row
- [X] T011 Fill the `pro` catalog in `priv/gettext/en/LC_MESSAGES/pro.po` and `priv/gettext/pt_BR/LC_MESSAGES/pro.po` (and `pro.pot`) with `pro.error.audio_changed`, `pro.error.region_changed`, `pro.error.caged_changed`, `pro.error.drawing_changed`, `pro.error.note_reader`, `pro.error.what_to_do` per contracts/ui-pro-tools.md; run `mix gettext.extract --merge` (FR-010, FR-020)
- [X] T012 [P] Component test for `<.pro_notice>` for every part in both locales in `test/fretmonk_web/components/limit_components_test.exs`: part named, what-to-do line present, `role="alert"`, no price or purchase element (FR-004, FR-010, FR-020)
- [X] T013 Deliver the locked list to the device: add `data-locked-tools` (JSON from `Entitlements.locked_tools(@current_scope)`, `[]` on Pro) on the practice engine root in `lib/fretmonk_web/live/practice_live.ex`, on the plan board root in `lib/fretmonk_web/live/plan_live.ex`, and on the fretboard editor, audio list and clip/audio preview hook elements in `lib/fretmonk_web/live/exercise_editor_live.ex` and `lib/fretmonk_web/components/exercise_components.ex`; no param, cookie or header is read for it (R-06, FR-012)
- [X] T014 Add `locked_tools` to the `GET /practice/week` body in `lib/fretmonk_web/controllers/practice_week_controller.ex`, omitted when empty like `max_kept_takes` (contracts/client-capabilities.md)
- [X] T015 Store and read the optional `locked_tools: string[]` in the kept week in `assets/js/practice/kept_week.ts` and its host wiring in `assets/js/practice/host.ts`; a kept week without the field means nothing locked (data-model.md §5, FR-018)
- [X] T016 [P] ExUnit for the delivery: week body has `locked_tools` on Free and omits it on Pro in `test/fretmonk_web/controllers/practice_week_controller_test.exs`; the three LiveViews render `data-locked-tools` with the Free list and `[]` on Pro in `test/fretmonk_web/live/pro_locked_tools_attr_test.exs` (new); a request carrying `tier`, `capabilities` or `locked_tools` params gets the stored tier's result (contracts/server-write-rules.md "Tier-naming input", FR-012)
- [X] T017 [P] Vitest for the kept week field (round trip, absent field → empty set) in `assets/test/kept_week.test.ts` and `assets/test/kept_week_host.test.ts`
- [X] T018 [P] Reuse the test seam `POST /__test__/tier` and the `set_tier` helpers of feature 068 (`test/support/free_tier_helpers.ex`); add `seed_pro_material/2` there (an exercise with 3 audio entries, a CAGED region at position 2, marks and 3 tablature variations, and a plan block with Note Reader on) for every later test (quickstart.md prerequisites)

**Checkpoint**: Free accounts get a locked list on every screen; a Pro account renders nothing new.

---

## Phase 3: User Story 1 - A copied plan works whole on Free (Priority: P1) 🎯 MVP

**Goal**: Everything a Free account copies arrives complete and is displayed and practiced as on Pro; only the player's tools stay Pro.

**Independent Test**: On a Free account, copy a gallery plan with backing audio, a CAGED diagram, a region, a drawing and 3 tablature variations; open the exercise in practice: shapes, regions and marks display, every tablature variation switches, audio plays at normal speed.

- [X] T019 [P] [US1] ExUnit that `Plans.copy_ready_plan/4`, `Plans.copy_publication/4`, `Plans.duplicate_plan/3` and team template import carry `exercise_audio_items` (data-model.md `exercise_audio_items.url`, `exercise_audio_items.start_seconds`, `exercise_audio_items.end_seconds`, `exercise_audio_items.name`, `exercise_audio_items.kind`, `exercise_audio_items.loop`, `exercise_audio_items.position`), `exercises.fretboard["region"]`, `exercises.fretboard["marks"]` and `blocks.tools` unchanged for a Free account, in `test/fretmonk/plans_pro_tools_test.exs` (new); fix any copy path that goes through `Exercise.changeset/3` with the user's entitlements by copying at the row level (R-04, FR-006, FR-013)
- [X] T020 [P] [US1] ExUnit that reading an exercise with Pro material (`Exercises.get_exercise/2`, the practice material loader) returns every audio entry, region, mark and tablature variation for a Free account, in `test/fretmonk/exercises_pro_material_test.exs` (new): no tier branch on read (FR-006, FR-016)
- [X] T021 [P] [US1] LiveView test in `test/fretmonk_web/live/practice_pro_material_test.exs` (new): a Free account's `/practice` and `/exercises/:id` render the fretboard region, shape, marks, all tablature tabs and every audio row of an exercise carrying Pro material, with the same element ids as on Pro
- [X] T022 [US1] Vitest on the fretboard view and the practice material view in `assets/test/fretboard_view.test.ts` and `assets/test/material_view.test.ts`: with a locked list containing `edit_caged`, `edit_fretboard_regions`, `edit_drawings`, a stored region and marks are still drawn and all tablature variations remain selectable (FR-006); fix `assets/js/fretboard/view.ts` or `assets/js/material_view.ts` if a lock hides display
- [X] T023 [US1] Browser spec in `e2e/tests/practice-pro-tools.spec.ts`: a Free account (placed with `/__test__/tier`) copies a seeded gallery plan, opens `/practice`, sees region, shape and marks drawn, switches through the 3 tablature variations, and plays the backing audio at 1× (SC-004); run with `npm --prefix e2e run test:only -- practice-pro-tools`
- [X] T024 [US1] Add the customize-a-team-template scenario to `e2e/tests/exercises-pro-material.spec.ts`: on Free, customize a template with fretboard material and audio, material arrives displayed (needs the baseline of T028 to save; the display part passes without it) (FR-006, US1-6)

**Checkpoint**: A Free copy is whole and practicable. MVP of the data-safety half.

---

## Phase 4: User Story 2 - Saving an exercise never damages its Pro material (Priority: P1)

**Goal**: A Free save that keeps Pro parts as stored succeeds; a removal is allowed; any change is refused as a whole with nothing stored and the typed text kept.

**Independent Test**: On a Free account, edit only the instructions of an exercise with audio and a CAGED diagram: stored, Pro parts identical. Remove the CAGED region: removed. Change an audio title: refused, nothing saved.

- [X] T025 [US2] Create `lib/fretmonk/exercises/pro_material.ex` with `project/1` and `validate/3` per contracts/server-write-rules.md and R-02: audio projection of `exercise_audio_items.url`, `exercise_audio_items.start_seconds`, `exercise_audio_items.end_seconds`, `exercise_audio_items.name`, `exercise_audio_items.kind`, `exercise_audio_items.loop` in `exercise_audio_items.position` order (new list must be an order-preserving subsequence of the baseline; renumbering ignored); region projection of `exercises.fretboard["region"]` (`whole` → `:whole` with settings ignored; `frets` → `{frets, from, to}`; `caged` → `{caged, shape, position}`; `nps` → `{nps, position}`); marks projection of `exercises.fretboard["marks"]` as a `MapSet` of `{string, fret, type}` (new set must be a subset); each check runs only for a capability the entitlements lack and adds one error (`audio_items`, or `fretboard` with `pro.error.region_changed`, `pro.error.caged_changed` or `pro.error.drawing_changed`); a `nil` diagram and absent params pass (FR-008, FR-009, FR-010)
- [X] T026 [P] [US2] Unit tests in `test/fretmonk/exercises/pro_material_test.exs` (new): identical re-send in a different format or mark order accepted; removal of one or all audio entries, region reset to whole neck, removal of marks and clearing the diagram accepted; add, edit of each audio field, reorder, region kind/settings change, mark added/moved/retyped refused; whole-neck dormant settings ignored; scale/root/chord change keeps region and marks and is accepted; every check is a no-op on Pro; a property-style test over random removals and reorders (R-12)
- [X] T027 [US2] Call `ProMaterial.validate/3` from `Exercise.changeset/3` in `lib/fretmonk/exercises/exercise.ex` after the existing casts, validations and the 068 growth checks, passing the baseline and the entitlements as new arguments; keep the arity change confined to the callers in `lib/fretmonk/exercises.ex` (data-model.md "Validation order", R-02)
- [X] T028 [US2] Pass the baseline in `lib/fretmonk/exercises.ex`: `update_exercise/4` uses the stored exercise (audio items and `exercises.fretboard` preloaded), `create_exercise/3` without a template uses an empty baseline, `create_exercise/3` with a visible `template_id` uses the team template's audio items and diagram (R-03, data-model.md "Baseline"); read the entitlements with `Entitlements.for_user_id/1` at write time, never from params (FR-012); keep `{:read_only, ...}`, `{:limit, ...}` and `{:error, :stale, latest}` shapes unchanged
- [X] T029 [US2] Context tests on Free and Pro in `test/fretmonk/exercises_pro_material_test.exs`: instructions-only edit keeps every Pro part byte-for-byte and in order (SC-005); removal of one audio entry keeps the others; changed audio title returns `{:error, %Ecto.Changeset{}}` with `pro.error.audio_changed` and stores nothing, not even the other changes; same save on Pro succeeds (FR-015); a read-only exercise (068) is still refused by `refuse_read_only/2` with no exception (FR-019); two concurrent saves from the same `lock_version` end in one of two outcomes (FR-021)
- [X] T030 [US2] Template baseline test in `test/fretmonk/exercises_pro_material_test.exs`: create with a visible `template_id` on Free stores the template's audio and diagram unchanged; same create with a different or invisible template, or with extra audio, is refused (R-03)
- [X] T031 [US2] Show the refusal in `lib/fretmonk_web/live/exercise_editor_live.ex` and `lib/fretmonk_web/components/exercise_components.ex`: when the changeset carries a `pro.error.*` error render `<.pro_notice>` with the matching part and move focus to it; the form re-renders from the submitted params so typed text is kept; translate the error key through the `pro` domain (R-09, FR-010)
- [X] T032 [P] [US2] LiveView test in `test/fretmonk_web/live/exercise_editor_pro_test.exs` (new): a stale form submitting a changed audio title or a changed region on Free shows `#pro-notice` with `role="alert"`, keeps the typed name and instructions, stores nothing; a valid instructions-only save shows no notice and keeps the Pro parts; the same stale form on Pro saves
- [X] T033 [US2] Browser spec in `e2e/tests/exercises-pro-material.spec.ts`: on Free, edit instructions of a seeded exercise and save (audio list and diagram identical), remove one audio row (others unchanged), then submit a changed title via a stale form and see the refusal with text kept; run with `npm --prefix e2e run test:only -- exercises-pro-material`
- [X] T034 [US2] Note Reader keep and remove on the plan: in `test/fretmonk/plans_pro_tools_test.exs` assert that on Free a block that has `:note_reader` (data-model.md `blocks.tools`) keeps it after renaming the plan and editing another block, and that `set_tool` with `"on" => false` removes it (US2-7, US2-8, FR-011)

**Checkpoint**: No Free save can damage or alter Pro material; refusals are whole and announced.

---

## Phase 5: User Story 3 - Choosing a Pro tool explains and never interrupts (Priority: P1)

**Goal**: On Free the speed trainer, clip and audio speed and Note Reader stay visible, marked "Pro", and open an inline explanation without touching the session.

**Independent Test**: On Free, with the metronome at 80 BPM and the timer counting, choose "Speed trainer": explanation appears, timer keeps counting and stays visible, mode stays Fixed, tempo stays 80; Escape closes it.

- [X] T035 [US3] Metronome mode in `assets/js/practice/render.ts` and `assets/js/practice/metronome.ts`: parse the locked list once at mount (via `pro_tools.ts`); when `speed_trainer` is locked, keep the "Speed trainer" radio in place with `proTag`, `aria-describedby` and `data-pro-locked="true"`, prevent the selection before change (click, Space, arrow) and call `openExplanation`; the mode stays `fixed`, no engine, timer, tempo or `feature_use` call (R-08, FR-002, FR-003, FR-012, FR-023)
- [X] T036 [P] [US3] Clip speed in `assets/js/clip_player/view.ts` and `assets/js/clip_player/controller.ts`: when `clip_speed` is locked, mark the speed group with the Pro tag, keep 1× selected, make every other option open the explanation and leave the rate at 1; play, pause, restart, seek and loop unchanged (R-08, FR-007, FR-023)
- [X] T037 [P] [US3] Audio speed in `assets/js/audio_player/view.ts` and `assets/js/audio_player/controller.ts`: same behavior as T036 for `audio_speed`
- [X] T038 [US3] Note Reader well in `assets/js/practice/render.ts` and `assets/js/practice/note_reader.ts`: when `note_reader` is locked, show the well with `proTag`, make "Start Note Reader" open the explanation instead of requesting the microphone; the block's timer, metronome, tuner, recorder, clips, tablature and diagrams are untouched (R-08, FR-011, US3-4)
- [X] T039 [US3] Close the explanation on block change and session end in `assets/js/practice/engine.ts` (one `closeExplanation()` call at the existing block-transition and end hooks; no timing code touched, constitution III) (Edge Cases, FR-003)
- [X] T040 [US3] Keep the mount-time list for the life of the session in `assets/js/practice/host.ts`: a tier change mid-session never re-reads it, so a trainer run, a speed set or an open Note Reader that started on Pro finishes (FR-017); take the list from `data-locked-tools`, or from the kept week when started offline (FR-018)
- [X] T041 [P] [US3] Vitest in `assets/test/pro_tools_metronome.test.ts` (new): with a locked list, selecting the speed trainer by click, Space and arrow leaves `mode === "fixed"`, tempo unchanged, zero engine or `feature_use` calls, explanation opened, Pro tag text in both locales; with an empty list nothing is rendered (FR-015)
- [X] T042 [P] [US3] Vitest in `assets/test/clip_view.test.ts` and `assets/test/audio_controller.test.ts`: locked speed keeps rate 1 and opens the explanation on another option; play, loop and seek still work; unlocked behaves as before
- [X] T043 [P] [US3] Vitest in `assets/test/note_reader_controller.test.ts`: locked "Start Note Reader" requests no microphone and opens the explanation; unlocked unchanged
- [X] T044 [US3] Browser spec `e2e/tests/practice-metronome-pro.spec.ts`: on Free, run a block at 80 BPM, choose "Speed trainer"; assert `#pro-explanation` is inside the metronome well, the timer keeps counting without a skipped second and stays fully visible (bounding boxes do not overlap), `data-metronome-mode="fixed"`, tempo 80, Escape closes it, a second explanation replaces the first; repeat at 320 points width (SC-002, SC-003); run with `npm --prefix e2e run test:only -- practice-metronome-pro`
- [X] T045 [US3] Browser spec `e2e/tests/practice-pro-tools.spec.ts`: on Free, choose clip speed and audio speed (rate stays 1, loop and playback continue), and open a block with Note Reader on (well marked "Pro", explanation opens, rest of the block works); on Pro none of these marks or explanations exist (SC-001, SC-011)
- [X] T046 [US3] Wording check in `test/fretmonk_web/live/pro_wording_test.exs` (new): every `pro.*` string in both locale files and in the `pro` Gettext domain contains no price, currency symbol, "buy", "purchase", "trial" or link, and every message exists in both languages (FR-004, FR-020)

**Checkpoint**: Practice is uninterrupted by any Pro tool on Free.

---

## Phase 6: User Story 4 - Pro material cannot be created on Free by any route (Priority: P2)

**Goal**: The editor and plan board show every creation tool marked "Pro" and refuse to start it; the server refuses every write that adds Pro material or turns Note Reader on.

**Independent Test**: On Free, a new exercise shows audio, regions, CAGED and drawing sections marked "Pro" and opening the explanation; a hand-made save adding audio is refused and nothing is stored.

- [X] T047 [US4] Server rule for Note Reader in `lib/fretmonk/plans.ex` `run_op("set_tool", ...)`: read the stored tier with `Entitlements.for_user_id/1`; turning `:note_reader` on without the capability returns `{:invalid, %{tool: "pro.error.note_reader"}}` and writes nothing; already on with `"on" => true` is `{:ok, %{}}`; `"on" => false` always allowed; other tools unchanged (R-05, contracts/server-write-rules.md, data-model.md `blocks.tools`)
- [X] T048 [P] [US4] Tests for T047 in `test/fretmonk/plans_pro_tools_test.exs`: Free refusal with nothing written, idempotent on, off allowed, metronome/tuner/recorder toggles unchanged on Free, Pro unchanged; a `set_tool` request carrying a `tier` param still gets the stored tier's result; two simultaneous toggles end in one consistent state (FR-021)
- [X] T049 [US4] Show the refusal on the plan board: render the `pro.error.note_reader` result in the board's existing error line in `lib/fretmonk_web/live/plan_live.ex` and `assets/js/plan/sync.ts` (R-09)
- [X] T050 [US4] Plan board chip in `assets/js/plan/render.ts` (`#block-note_reader`): when off and `note_reader` is locked, show `proTag`, open the explanation and send no `set_tool`; when on, it can be turned off; the metronome, tuner and recorder chips stay free (R-08, US4-3)
- [X] T051 [P] [US4] Vitest for the chip in `assets/test/plan_render.test.ts` (extend or create): locked off → explanation and no op sent; locked on → off op sent; unlocked unchanged
- [X] T052 [US4] Audio list in `lib/fretmonk_web/components/exercise_components.ex` and `assets/js/audio_preview.ts` / `assets/js/exercise_editor.ts`: when `add_backing_audio` is locked, "Add" carries the Pro tag and opens the explanation instead of the inline form; existing rows keep play and remove, and their kind toggle and loop chip carry the Pro tag and open the explanation (R-08, contracts/ui-pro-tools.md)
- [X] T053 [US4] Fretboard editor in `assets/js/fretboard/editor.ts` and `assets/js/fretboard/view.ts`: Fret range, CAGED shape and Notes per string options carry the Pro tag and open the explanation (Whole neck stays free and removes the region); the stored region's steppers, shape and position carry the Pro tag; Manual mode chip on a diagram with no marks, the mark-type palette and "Start from current scale/chord" carry the Pro tag and open the explanation; clicking an existing mark removes it, Clear stays available; scale, chord, root, extras, highlights and labels are untouched (R-08, FR-008, FR-005); capabilities are mapped per control (`edit_fretboard_regions` for fret range and notes-per-string, `edit_caged` for CAGED, `edit_drawings` for manual)
- [X] T054 [P] [US4] Vitest in `assets/test/fretboard_editor.test.ts`, `assets/test/audio_preview.test.ts` and `assets/test/exercise_editor.test.ts`: locked controls open the explanation and change no model state; removal paths work; free controls unmarked; nothing locked (empty list) renders no tag
- [X] T055 [P] [US4] Create-route tests in `test/fretmonk/exercises_pro_material_test.exs`: on Free, `create_exercise/3` with an audio entry, a `frets`/`caged`/`nps` region or a mark is refused with nothing stored; a whole-neck diagram without marks is accepted; manual-mode diagram without marks is accepted (plan.md assumption); the same on Pro succeeds; `update_exercise/4` adding any Pro part on Free is refused (FR-012, SC-006)
- [X] T056 [P] [US4] LiveView test in `test/fretmonk_web/live/exercise_editor_pro_test.exs`: new-exercise page on Free renders `data-locked-tools`, audio, region, CAGED and manual sections with their Pro tags, and the scale and chord tools without any; on Pro none of those tags exist
- [X] T057 [US4] Browser specs: `e2e/tests/exercises-pro-material.spec.ts` (audio "Add" opens `#pro-explanation`, no row added), `e2e/tests/fretboard-pro-material.spec.ts` (region options, CAGED and Manual open the explanation and change nothing; removing a region and a mark works; changing the root keeps the stored CAGED E shape at position 2), `e2e/tests/plan-pro-note-reader.spec.ts` (chip marked "Pro", opens explanation, plan unchanged after reload; turning it off works); run each with `npm --prefix e2e run test:only -- <name>`

**Checkpoint**: A Free account cannot create Pro material from the screen or by any request.

---

## Phase 7: User Story 5 - The daily loop stays whole (Priority: P2)

**Goal**: Nothing in the free daily loop carries a Pro mark or explanation, and nothing of it is slower or blocked.

**Independent Test**: On Free, a full session (timer, fixed metronome, tuner, clip loop at 1×, tempo log, diagrams, publishing) shows no "Pro" tag and no `#pro-explanation`.

- [X] T058 [P] [US5] LiveView test in `test/fretmonk_web/live/free_daily_loop_test.exs` (new): on Free, `/practice`, `/plan`, `/exercises/:id` and `/gallery` render no Pro tag outside the eight Pro controls (assert the exact set of `[data-pro-locked]` elements and that timer, fixed metronome, tuner, recorder, clip play/loop/seek, tempo log, scale and chord diagram controls, chord list and tablature variations are not among them) (FR-005, SC-007)
- [X] T059 [P] [US5] ExUnit in `test/fretmonk/publications_pro_material_test.exs` (new): a Free account publishes a plan whose exercises hold unchanged Pro material and a block with Note Reader; publishing succeeds as on Pro and the publication content is identical to the Pro result (FR-014)
- [X] T060 [P] [US5] ExUnit in `test/fretmonk/exercises_pro_material_test.exs`: on Free, creating and editing scale and chord diagrams (mode, root, scale, chord, extras, highlights, labels, strings, mirroring), chord lists, clips and tablatures with variations is accepted; deleting an exercise or plan with Pro material is accepted; data export includes every Pro part (FR-005, FR-008, Edge Cases)
- [X] T061 [US5] Browser spec in `e2e/tests/practice-pro-tools.spec.ts`: on Free, a full session (timer, fixed metronome, tuner, clip loop at 1×, tempo log, tablature variations) shows 0 `.tag` with "Pro" on those controls and 0 `#pro-explanation`; viewing scale/chord diagrams and publishing a plan work (SC-007)

**Checkpoint**: Free generosity (PR-1) is pinned by tests.

---

## Phase 8: User Story 6 - Pro material survives changes of tier (Priority: P2)

**Goal**: Moving between tiers deletes and alters nothing; a session in progress is never interrupted; a device with no tier behaves as Pro.

**Independent Test**: Pro account with material → Free (material shown, marked, unchangeable) → Pro (all editable, identical).

- [X] T062 [US6] Round-trip test in `test/fretmonk/exercises_pro_material_test.exs`: Pro account with `seed_pro_material/2` → set Free (every stored Pro part still equal to its `ProMaterial.project/1` before) → set Pro → full edit of every Pro part accepted and stored (FR-016, SC-008)
- [X] T063 [P] [US6] Vitest in `assets/test/pro_tools_session.test.ts` (new): a session mounted with a locked list keeps it when the page's `data-locked-tools` changes mid-session; one mounted unlocked keeps its trainer run, speed and Note Reader open until the session ends (FR-017, SC-009)
- [X] T064 [P] [US6] Vitest in `assets/test/kept_week_host.test.ts`: offline start uses the kept week's `locked_tools`; a kept week without the field and a failed read both mean nothing locked and render no Pro tag or refusal (FR-018)
- [X] T065 [US6] Browser spec in `e2e/tests/practice-pro-tools.spec.ts`: flip the account to Free through `/__test__/tier` while a session runs (session continues unlocked, facts recorded), then reload (tools now marked); flip back to Pro (marks gone, editors editable); load the practice page offline with the Free kept week (marks and explanation present) (SC-008, SC-009)

**Checkpoint**: Tier changes are lossless and never interrupt practice.

---

## Phase 9: Polish & Cross-Cutting Concerns

- [X] T066 [P] Record the two Pro uses as variants in `docs/system-design/02-components.md` §8 (Tag "Pro" beside a control; Informational notice as inline in-flow explanation, no dialog) and add the Free states to the Practice session, Exercise editor and Plan rows of `docs/system-design/06-screens.md` (Principle VIII, plan.md "Screens touched")
- [X] T067 [P] Add the `pro.*` strings to `docs/system-design/strings.en-US.json` and `docs/system-design/strings.pt-BR.json` if the design strings files list product strings, keeping both files in sync (FR-020)
- [X] T068 Extend `e2e/tests/design-conformance-free-limits.spec.ts` to the Free states of the three touched screens (tag from the documented Tag, notice from the documented Informational notice, contrast, focus visible, no overlay over the timer) at 1440 and 320 points; run with `npm --prefix e2e run test:only -- design-conformance-free-limits`
- [X] T069 [P] Accessibility checks in `e2e/tests/practice-pro-tools.spec.ts` or the existing a11y spec of the group: Pro tags are text, controls stay focusable with `aria-describedby`, the explanation is `role="status"` and closed by Escape without a focus trap, the refusal is `role="alert"` (FR-003, FR-020, Principle V)
- [X] T070 [P] Language re-render: extend `assets/test/language_rerender_practice.test.ts`, `assets/test/language_rerender_plan.test.ts`, `assets/test/language_rerender_editors.test.ts` (and `language_rerender_players.test.ts`) so a language switch re-renders Pro tags and an open explanation in the new language
- [X] T071 Run `npm --prefix e2e run check:groups` and confirm the five new specs fit their groups and `e2e/groups.json` is unchanged
- [X] T072 Walk through every scenario of `quickstart.md` against the running app (`/run` skill), including a Pro account that sees no difference (SC-011); fix any divergence
- [X] T073 Run `mix precommit`, `npm --prefix assets test` and `scripts/check.sh fast`, then the targeted `test:only` runs of every spec this feature adds or affects (constitution: "adds or affects"): the new specs of this feature plus the existing specs covering the modules edited in T035–T039 and the editor/plan surfaces — `practice-metronome`, `practice-metronome-timing`, `practice-metronome-trainer`, `practice-metronome-a11y`, `practice-metronome-mute`, `practice-note-reader`, `practice-note-reader-a11y`, `clip-player-real`, `clips-preview`, `clips-loop-remove`, `clips-a11y`, `audio-practice`, `audio-a11y`, `fretboard-region`, `fretboard-manual`, `plan-block`, `exercises-editor`; fix all findings. Do not run the full browser suite (AGENTS.md)

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: none.
- **Foundational (Phase 2)**: after Setup; blocks all stories. T004 before T005, T006, T013, T014; T008 before T009 and every client story task; T010/T011 before T031 and T049.
- **US1 (Phase 3)**: after Phase 2. Independent of US2 except T024's save step (needs T028).
- **US2 (Phase 4)**: after Phase 2. T025 → T027 → T028 → T029/T030/T031 → T032/T033.
- **US3 (Phase 5)**: after Phase 2 (client only; no server dependency beyond the delivered list).
- **US4 (Phase 6)**: after Phase 2; T055 and T056 need T025–T028 (US2); T047 needs nothing from US2.
- **US5 (Phase 7)**: after US2, US3 and US4 are in (it asserts the final set of Pro marks).
- **US6 (Phase 8)**: after US2 and US3.
- **Polish (Phase 9)**: after all stories.

### User Story Dependencies

- **US1 (P1)**: starts right after Foundational; MVP of the copied-material promise.
- **US2 (P1)**: starts right after Foundational; carries the whole server comparison rule, which US4 reuses.
- **US3 (P1)**: starts right after Foundational; independent of US1 and US2.
- **US4 (P2)**: UI marks independent; server tests reuse US2's `ProMaterial`.
- **US5 (P2)** and **US6 (P2)**: verify the finished behavior; depend on the earlier stories.

### Within Each Story

Server rule → context tests → LiveView wiring → client behavior → Vitest → browser spec. Tests are written
alongside the code they pin and run red-to-green before the browser spec.

### Parallel Opportunities

- Foundational: T005, T006, T007, T009, T012, T016, T017, T018 in parallel once their code task is done.
- US1: T019, T020, T021 in parallel.
- US2 and US3 can run on two tracks (server vs client) after Phase 2.
- US3: T036 and T037 (two players), T041, T042, T043 in parallel.
- US4: T048, T051, T054, T055, T056 in parallel.
- US5: T058, T059, T060 in parallel.

### Parallel Example: User Story 3

```text
T035 metronome mode (render.ts, metronome.ts)
T036 clip speed (clip_player/)      T037 audio speed (audio_player/)       [P] with each other
T041, T042, T043 Vitest files                                              [P] with each other
```

---

## Implementation Strategy

### MVP First (US1 + US2 + US3, all P1)

1. Phase 1 and Phase 2 (locked list on every screen, shared client module).
2. US2 first on the server: it is the data-safety rule that must exist before any Free account can be
   created for real; then US1 tests, then US3 for the practice screen.
3. Validate with `quickstart.md` scenarios 1–3, then stop: nothing more is needed for Pro accounts,
   which never see any of it (FR-015).

### Incremental Delivery

1. Foundational → locked list delivered, invisible on Pro.
2. + US1 and US2 → copied and edited material is safe.
3. + US3 → practice screen explains without interrupting.
4. + US4 → creation closed on every route.
5. + US5 and US6 → daily loop and tier round trip pinned by tests.
6. Polish → docs, conformance, `scripts/check.sh fast`.

### Notes

- No task adds a tier value, a capability, a migration or a dependency; any literal capability name
  outside `lib/fretmonk/entitlements.ex` is only a *control → capability name* lookup (R-06).
- Verification of the 1440/320 visual comparison is pre-merge (plan.md, constitution VIII); see
  "Pre-merge manual verification" below.
- Commit after each task or logical group; stop at any checkpoint to validate the story alone.

### Pre-merge manual verification

- Compare the Free states of the three touched screens against their pictures at 1440 and 320
  points (Principle VIII, plan.md "Screens touched"): Practice session (`/practice`) against
  `docs/system-design/screens/session.png`, Exercise editor (`/exercises/new`, `/exercises/:id`)
  against `docs/system-design/screens/exercise-editor.png`, Plan (`/plan`, `/plan/:id`) against
  `docs/system-design/screens/plan.png`; check the "Pro" tag, the inline explanation and that
  nothing covers the practice timer; record the results in the PR description.
