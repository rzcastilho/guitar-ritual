# Feature Specification: Fretmonk logo animation in three places

**Feature Branch**: `feature/026-logo-animation`
**Created**: 2026-12-10
**Status**: Implemented
**Input**: GitHub issue #45, "Add the Fretmonk logo animation: landing first visit, first sign-in, session end"

## User Scenarios & Testing

### User Story 1 - First visit to the landing page (Priority: P1)

A visitor opening the landing page for the first time in this browser sees the brand animation play once in the hero and end on the lockup; then the headline, paragraph and buttons appear.

**Acceptance Scenarios**:

1. **Given** a browser that has never visited the landing page, **When** it opens `/`, **Then** the full animation plays once in the hero and the hero content appears when it ends.
2. **Given** a browser that has seen it, **When** it opens or reloads `/`, **Then** the hero shows at once and nothing plays.
3. **Given** a browser whose storage cannot be read or written, **When** it opens `/`, **Then** the visit counts as a return and nothing plays.
4. **Given** the animation is playing, **When** the visitor presses "Skip" or Escape, **Then** the finished hero shows and focus moves to its heading.
5. **Given** the animation is playing, **Then** the top bar ("Sign in", "Start free") is visible and usable.
6. The heading and calls to action are in the document from the start, and the hero does not change size when the animation ends.

### User Story 2 - First sign-in welcome (Priority: P1)

The first time an account signs in, the full animation plays once as a welcome over its first page.

**Acceptance Scenarios**:

1. **Given** a new account, **When** it signs in, **Then** the welcome plays over the first signed-in page, below a usable top bar.
2. **Given** the welcome has started, **When** the page reloads, the person signs out and in again, or signs in on another device, **Then** it does not play again.
3. **Given** the welcome is playing, **When** it ends or the person presses "Skip" or Escape, **Then** it closes and focus moves to the page's main heading.

### User Story 3 - Session complete (Priority: P2)

When a practice session ends, a short cut of the animation plays once above the "Session complete" heading.

**Acceptance Scenarios**:

1. **Given** the account's preference is on, **When** the summary first appears, **Then** the short cut plays once above its heading while the summary content is usable at once.
2. **Given** it played for this day and plan, **When** the person returns to the summary in the same browser session, **Then** it does not play again.
3. **Given** the person turned "Session-end animation" off in the account menu, **When** a session ends, **Then** nothing plays.

### Edge Cases

- Reduced motion: nothing moves. Landing: no intro (the top bar shows the still lockup). Welcome: the still final lockup with a "Continue" button. Session end: nothing extra.
- A hidden tab pauses the animation; it stops when finished.
- Saving the preference fails: the previous choice comes back and a status message says it was not saved.

## Requirements

- **FR-001**: One animation, with a `full` variant (about 7.5 s) and a `short` variant (from the `T_PLAY` mark: zoom, hold, settle; about 2.7 s), drawn from the geometry and timeline of `docs/system-design/brand/logo-animation.html`.
- **FR-002**: Colors and type come from the design tokens and the application's own fonts; no sound; no debug hook.
- **FR-003**: The moving drawing is hidden from assistive technology; the landing and welcome uses expose one text alternative, "Fretmonk".
- **FR-004**: The landing intro is remembered per browser; the welcome per account, on the server; the session-end mark per practice day and plan per browser session.
- **FR-005**: The account has a "Session-end animation" preference, on by default, set from the account menu.
- **FR-006**: The animation never delays first paint or interactivity, never blocks navigation, and is never used for loading states, page transitions or the top bar.
- **FR-007**: `05-brand.md` §3, `06-screens.md` §3 and `02-components.md` §6.3 describe the three uses.

## Success Criteria

- **SC-001**: Automated tests cover first versus return visit, first versus later sign-in, reduced motion, skip and the session-end preference.
- **SC-002**: No regression in layout shift or time to interactive on `/`.
