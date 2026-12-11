---

description: "Task list for Design Conformance Audit Fixes"
---

# Tasks: Design Conformance Audit Fixes

**Input**: `specs/031-design-conformance-audit/spec.md`, `plan.md`

**Tests**: Included (ExUnit, Vitest and Playwright).

## Phase 1: Gallery (US1, #59 A, B, C)

- [x] T001 Plan exercises with material counts in `lib/fretmonk/gallery.ex`.
- [x] T002 Filters, cards, week, exercise list, "O que vem na cópia" and the exercise view in
  `lib/fretmonk_web/components/gallery_components.ex`; styles in `assets/css/app.css`.
- [x] T003 Gallery LiveView tests for the new markup and totals.

## Phase 2: Shared components (US2, #59 M)

- [x] T004 `back_link/1` and the page header `back` slot in `shell_components.ex`; used by the
  gallery, My plans, the exercise editor and the text pages.
- [x] T005 Duration formatters on the server (`duration.ex`) and the client (`i18n/format.ts`),
  with `duration.*` catalog texts; every inline format removed.
- [x] T006 Outline destructive buttons at rest; chips keep their text when selected; rectangular
  and pill segmented classes.

## Phase 3: Per-screen findings (US3, #59 D to L)

- [x] T007 Plan: block editor text buttons, stepper and label sizes, stat token, origin tag,
  "Meus planos" text link.
- [x] T008 My plans: back link in the header, outline Delete, total format.
- [x] T009 Exercise editor: back link in the header; bottom bar sticks only once the header Save
  has scrolled out of view.
- [x] T010 Practice: overline and heading sizes, single-tool heading, mute toggle chip, secondary
  metronome toggle.
- [x] T011 Shell: account menu trigger height, theme label size, theme options on one row.
- [x] T012 Landing: 1240 container, 880 questions column, two-column feature grid, sentence-case
  demo labels.
- [x] T013 Terms and privacy: back link above the title, notice lead phrase; 404, 500 and offline
  share one system-page layout with a primary-button action.

## Phase 4: Registry and guards (US4, #59 M, N)

- [x] T014 Rewrite the `06-screens.md` registry with three statuses and record the deviations in
  section 8; document the back link, text link and segmented classes in `02-components.md`.
- [x] T015 `test/fretmonk_web/screen_registry_test.exs`: every page route has a registry row.
- [x] T016 `e2e/support/conformance.ts` and `e2e/tests/gallery-conformance-audit.spec.ts`: every
  registry route in both themes at 1440 and 320.

## Phase 5: Verification

- [x] T017 `mix precommit`, Vitest, and the Playwright suite.
- [x] T018 Compare every touched screen with its picture at 1440 and check it at 320.
