# Feature Specification: Design Conformance Audit Fixes

**Feature Branch**: `feature/031-design-conformance-audit`
**Created**: 2026-12-11
**Status**: Implemented
**Input**: GitHub issue #59, "Design system conformance audit (production, 2026-12-11): fixes
across all views", sections A to N (section F shipped with #64). Built manually (constitution
Principle VII): the issue lists every finding with its reference, and the work stays auditable
through these three artifacts.

## Clarifications

### Session 2026-12-11

- Q: The gallery picture shows a source control ("Planos da equipe", "Planos de usuários") and
  "Publicar um plano". Build them? → A: No. Publishing is not built; both are recorded as not
  built in `06-screens.md` section 8.
- Q: The landing headline and section headings stop at 72 and 44, while 03 §25.3 gives 84 and
  48. Change the tokens? → A: No. Keep the token bounds of 019 R-03 and record the choice.
- Q: "Iniciar" or "Ligar metrônomo" as the practice primary action? → A: "Iniciar". The
  metronome toggle is a secondary button.
- Q: The sign-in "Progresso" item advertised an unbuilt screen. → A: The Progress screen is built
  (027), so the item stays; the deviation note is updated.
- Q: The practice mute option uses a switch, which the design system lacks. → A: Use the toggle
  chip (02 §2.1).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - The gallery views look like their pictures (Priority: P1)

A user browses the gallery, opens a published plan and one of its exercises, and sees the
layout, components and text formats of `gallery.png` and `published-plan.png`: filter chips,
card grid with "Ver plano", a page header with a back link, the week as seven day columns, the
exercise list and "O que vem na cópia".

**Acceptance Scenarios**:

1. **Given** the gallery, **When** it loads, **Then** search, level and subject sit on one row as
   a field and chip groups, and each card has its tags, description, load and "Ver plano".
2. **Given** a published plan, **When** it opens, **Then** the back link sits directly above the
   title, the copy action is on the right of the header, and totals read "45 min" or "3h 05".
3. **Given** an exercise of the plan, **When** it opens, **Then** it shows a summary card and an
   instructions card with the back link "Voltar ao plano".

### User Story 2 - Shared components behave the same everywhere (Priority: P1)

Back links, durations, destructive buttons, chips, segmented controls and labels follow one
rule each across every screen.

**Acceptance Scenarios**:

1. **Given** any screen with a back link, **Then** it sits directly above the `h1`, left-aligned,
   in 13 with an arrow.
2. **Given** any duration, **Then** a block reads "15 min" and a total "45 min" or "3h 05", on the
   server and in the client.
3. **Given** a destructive button at rest, **Then** it is an outline button; danger colour appears
   only once it is armed.
4. **Given** a selected chip, **Then** only its background and border change.

### User Story 3 - Each screen fixes its own findings (Priority: P2)

Plan, My plans, the exercise editor, practice, the shell, the landing, sign-in and the text and
system pages each fix the findings listed for them in sections D to L of #59.

**Acceptance Scenarios**:

1. **Given** the exercise editor at the top of the page, **Then** only one "Salvar exercício" is in
   view.
2. **Given** a block with one tool in practice, **Then** the tool's name is a heading, not a
   single tab.
3. **Given** the 404, 500 or offline page, **Then** it has one centred column with the action as
   a primary button.

### User Story 4 - Drift fails a test (Priority: P2)

A page route with no registry row, or a registry route that departs from the four runtime rules,
fails the suite before merge.

**Acceptance Scenarios**:

1. **Given** a new page route with no row in `06-screens.md`, **Then** the registry test fails.
2. **Given** a registry route, **Then** the conformance audit visits it in both themes at 1440 and
   320; a registry route the audit does not visit fails the suite.

## Requirements *(mandatory)*

- **FR-001**: The gallery, the published plan and the gallery exercise follow their pictures or
  the recorded composition (#59 A, B, C).
- **FR-002**: Every back link is the shared back-link component in the page header (#59 M).
- **FR-003**: One duration formatter per side: block "N min"; total "N min" below 60, else
  "Hh MM" (04 §5.3).
- **FR-004**: Destructive buttons are outline at rest (02 §1.4).
- **FR-005**: The per-screen findings of #59 D, E, G, H, I, J, K and L are fixed or recorded in
  `06-screens.md` section 8.
- **FR-006**: The `06-screens.md` registry lists every page route with one of three statuses.
- **FR-007**: A test fails when a page route has no registry row.
- **FR-008**: A runtime audit checks, on every registry route in both themes at 1440 and 320:
  colours and font sizes resolve to tokens; at most one accent-filled control in view; danger
  colour only when armed or in error; one `h1`; every visible field has a visible label;
  uppercase only where documented; a back link directly above the `h1` and left-aligned.

## Success Criteria *(mandatory)*

- **SC-001**: Every checklist item of #59 sections A to N is fixed or recorded as a deviation.
- **SC-002**: The registry test and the conformance audit pass on every registry route.
