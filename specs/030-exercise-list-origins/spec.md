# Feature Specification: Exercise List Origins

**Feature Branch**: `feature/030-exercise-list-origins`
**Created**: 2026-12-11
**Status**: Implemented
**Input**: GitHub issue #64, "Exercise list: distinguish templates from own exercises, warn that
Customize creates a new exercise, add origin filter", and section F of issue #59. Built manually
(constitution Principle VII): the issue was ready to build and the work stays auditable through
these three artifacts.

## Clarifications

### Session 2026-12-11

- Q: Is a notice added in the editor when customizing a template? → A: No. The list-level message
  is accepted: the "Team templates" group sentence and the "you have your own version" note on the
  template row. The editor is out of scope.
- Q: Does an exercise copied with a ready-made plan count as "customized from a template"? → A:
  Yes. It is a copy of team templates; its row reads "customized from a template" and, for copies
  made from now on, the template row reads "you have your own version".
- Q: Where does "Clear filters" sit when the picture shows none? → A: Beside the status line,
  shown only while a filter is active (recorded as a deviation in `06-screens.md` section 7).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Tell own exercises from templates (Priority: P1)

A user opens the exercise list and sees two groups, "My exercises" first and "Team templates"
second, each with a heading and one sentence. Own rows and template rows differ by group,
background, tag ("Yours" or "Template" with a copy icon), origin words and actions at once.

**Acceptance Scenarios**:

1. **Given** a user with one own exercise and two templates, **When** the list opens, **Then** the
   "My exercises" group comes first with the own row tagged "Yours" and reading "created by you",
   and the "Team templates" group lists both templates tagged "Template" and reading "Fretmonk
   team".
2. **Given** a user with no own exercise, **When** the list opens, **Then** the "My exercises"
   group shows "You don't have exercises of your own yet. Create a new one or customize a
   template."
3. **Given** a template row, **Then** it offers only "Customize"; an own row offers "Edit" and
   "Delete", and "Delete" is an outline button until it is armed.

### User Story 2 - Customizing copies (Priority: P1)

**Acceptance Scenarios**:

1. **Given** a template, **When** the user customizes and saves it, **Then** a new exercise is
   listed under "My exercises" reading "customized from a template", the template stays listed,
   and its row reads "Fretmonk team · you have your own version".
2. **Given** that copy, **When** the user deletes it, **Then** the template row no longer reads
   "you have your own version".
3. **Given** a copy of a template, **When** the plan screen's side library opens, **Then** the
   template is still listed.

### User Story 3 - Filter by origin (Priority: P2)

**Acceptance Scenarios**:

1. **Given** the list, **When** the user picks "My exercises" or "Templates" under "Show", **Then**
   only that group shows, with its heading, and the address carries `origin`.
2. **Given** an origin chosen, **When** the page is reloaded or the user returns with "Back to
   list", **Then** the same origin is chosen.
3. **Given** a search text or category, **Then** each origin option's count and the status line
   follow it: "13 exercises: 2 yours, 11 templates", or only the chosen origin ("2 exercises: 2
   yours").
4. **Given** any active filter, **When** the user presses "Clear filters", **Then** search,
   category and origin return to their defaults.
5. **Given** filters that leave a group with no row, **Then** the group keeps its heading and shows
   "None of your exercises match this filter." or "No templates match this filter."

### Edge Cases

- A template id that is missing, hidden or not a template never becomes the recorded source of a
  new exercise; the exercise then reads "created by you".
- A template that is later removed leaves its copies as they are; their recorded source is cleared.
- Copies made with a ready-made plan before this feature have no recorded template; they still
  read "customized from a template", but their templates do not show the own-version note.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The list MUST show the groups, tags, origin words and actions of
  `03-domain-components.md` section 16.
- **FR-002**: An own exercise saved from a template's Customize MUST record that template.
- **FR-003**: An exercise copied with a ready-made plan MUST record the template it came from.
- **FR-004**: A template row MUST state "you have your own version" when the user has an exercise
  that records it, computed in the list query (no query per row).
- **FR-005**: The origin filter MUST combine with search and category, live in the address and be
  reset by "Clear filters"; its counts MUST follow search and category.
- **FR-006**: The search field MUST have a visible label; the defaults and material columns MUST
  start at the same position on every row; "New exercise" MUST have an 8-point gap between icon
  and text; the category dot MUST be a leading column centred on the row (#59 section F).
- **FR-007**: The row's default duration MUST use the shared duration formatter (#59 section M).
- **FR-008**: All new copy MUST exist in pt-BR and en.

### Key Entities

- **Exercise.template_id**: the team template an own exercise was copied from; empty for
  exercises created from scratch and for templates.

## Success Criteria *(mandatory)*

- **SC-001**: The ExUnit and Playwright suites cover the filter, the groups, the row variants and
  the own-version note, and pass.
- **SC-002**: At 1440 points the defaults and material columns of own and template rows start
  within 1 point of each other.

## Assumptions

- Copies made before this feature are not backfilled with their template.
