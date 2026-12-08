# Feature Specification: Exercise Library

**Feature Branch**: `feature/003-exercise-library`

**Created**: 2026-12-07

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/001-mvp/003-exercise-library.md (id 003, exercise-library)."

## Clarifications

### Session 2026-12-07 (clarify reviewer)

Each entry is marked **Derived** (settled by a cited source) or **Default** (no source settles it; conventional, constitution-consistent choice). Defaults are configuration values or local edge handling and can be changed without redesign.

- Q: Which fields does an exercise hold in this feature, given DM-2 also lists owner, origin, copied-from and tuning? → A: **Derived** (DM-2, breakdown scope boundary, FR-6.3/FR-6.4, 009 breakdown). In this feature an exercise holds: owner, name, category, default duration, default starting tempo, default target tempo, instructions, created at and updated at. Every exercise created here is the user's own. Origin, copied-from (templates in 009, gallery copies in wave 006) and tuning (chosen in the tablature/fretboard editors, wave 003) are not collected or shown here. Later features add them.
- Q: What does a "New exercise" editor start with, given that "an exercise with only a name and instructions is valid" (FR-3.6) while category, duration and tempos are required? → A: **Default.** Name and instructions start empty. The other fields are pre-filled so the user only has to type a name: category **Technique**, default duration **15 minutes**, starting tempo **60 bpm**, target tempo **120 bpm**. Exactly one category is always selected, and the user cannot clear the selection. Testable: open "New exercise", type only a name, save. The exercise is stored with Technique, 15 min, 60 → 120 bpm.
- Q: Which values are valid? → A: **Derived** (FR-3.1–FR-3.4, DM-2) **+ Default** (text limits, Q-4 still open). Name is required. It is trimmed of surrounding whitespace before validation and storage, so a whitespace-only name counts as missing. Maximum **100 characters** after trimming. Duration is an integer in {5, 10, …, 120}. Starting and target tempo are integers from 40 to 240 inclusive. Instructions are optional, are stored as typed (line breaks kept), and are limited to **10,000 characters**. Every invalid value is refused with a message next to its own field, and nothing is stored (SC-003). Examples: duration 0, 3, 7 or 125 is refused. Tempo 39, 241 or 60.5 is refused.
- Q: May the starting tempo be higher than the target tempo? → A: **Default** (DM-2 and FR-3.4 constrain only the range; the 005 plan blocks also adjust the two values independently). Yes. The two tempos are validated independently, and starting > target or starting = target is accepted.
- Q: How is a repeated name detected and shown? → A: **Derived** (FR-3.12, A-5) **+ Default** (comparison rule). Two names count as the same when they are equal after trimming, ignoring letter case and accents. The other exercise must belong to the same user. The check runs on save and never blocks the save. The exercise is stored, and the save confirmation includes a warning that another of the user's exercises has the same name. An exercise is never compared with itself.
- Q: Do "Changes … in the exercise editor appear on screen immediately; saving happens in the background" (NFR-1.3) replace the Save button? → A: **Derived** (FR-3.8, FR-3.10, breakdown prompt). No. The editor keeps an explicit "Save". NFR-1.3 applies as follows: typing and selections show up at once in the fields and in the side summary, with no server round trip needed for them to appear. Only "Save" stores the exercise.
- Q: What exactly does the side summary panel show? → A: **Derived** (FR-3.7) **+ Default** (placeholders). It shows how the exercise appears in the plan: category (color and name), name, duration in minutes, and starting → target tempo in bpm. It also has a material section. In this feature no material can be attached, so that section always reads "Instructions only". The panel updates as the user types. Until a name is typed, the panel shows a catalog placeholder ("Untitled exercise"), which is never stored. On narrow screens (320 points wide and up) the panel sits below the form instead of beside it.
- Q: What does the list's material summary show? → A: **Derived** (FR-2.2, breakdown scope boundary). The format is the count of videos and audio files plus tablature/fretboard presence. When there is none, it reads "Instructions only". No material exists in this feature, so every item reads "Instructions only". Features 004 and later fill in their counts.
- Q: How does search work? → A: **Derived** (FR-2.4, NFR-1.4) **+ Default** (matching rule). Search matches the name only, as a substring. Matching ignores case and accents, and surrounding whitespace in the query is ignored (e.g. "escala" finds "Escalas maiores" and "ESCALA"). Results update as the user types, with no confirm action, within 1 second for a library of 500 exercises (SC-002). An empty query matches everything.
- Q: How does the category filter work? → A: **Default.** It is a single choice among "All categories" (the initial value) and the six categories. Search and filter combine (both must match). The current query and category are kept in the list's address, so returning to the list with the browser's back button or the "Back to list" link restores them.
- Q: How is the count stated? → A: **Derived** (FR-2.4, NFR-6.4, skeleton FR-010) **+ Default** (always shown). Whenever the user has at least one exercise, the list shows "N of M exercises", where N is the number shown and M is the user's total. This includes the unfiltered case ("11 of 11 exercises"). The text comes from the pt-BR catalog, with correct plurals and interpolation.
- Q: In what order is the list shown, and is it paginated? → A: **Default.** Alphabetically by name, ignoring case and accents. Ties are ordered by creation time, oldest first. There is no pagination: all matching exercises are listed, and the screen stays usable within 2 seconds (NFR-1.1) with 500 exercises (NFR-2.2).
- Q: What does a user with no exercises see, and what does an empty search/filter result show? → A: **Derived** (EC-2.1, FR-2.4, breakdown scope boundary). With no exercises, the list shows an empty-library state that invites the user to create their first exercise, with a "New exercise" action. Templates and "Customize" arrive in 009. When the user has exercises but none match, the list shows "0 of M exercises" with a message and two actions: "Clear filters" (resets query and category) and "New exercise".
- Q: How are category colors presented? → A: **Derived** (FR-2.3, Principle V). Each of the six categories has a distinct color. The color always appears next to the category's name (a colored marker plus visible text), in the list, the filter, the editor and the summary. The color never stands alone. Category text meets 4.5:1 contrast. Category names come from the text catalog. The concrete colors are chosen at planning.
- Q: What happens after a successful save? → A: **Default** (FR-3.8). The user stays in the editor. A confirmation is announced to assistive technologies, plus the duplicate-name warning when it applies. A "Back to list" action is offered. A newly created exercise switches to editing that stored exercise, so its own address now opens it and saving again updates it instead of creating a second one. After a save, the editor counts as having no unsaved changes.
- Q: What counts as leaving the editor with unsaved changes, and how is it confirmed? → A: **Derived** (FR-3.10) **+ Default** (scope of "leaving"). "Unsaved changes" means the current values differ from the last stored values, or from the initial values for a new exercise. Ways of leaving inside the product (Back to list, menu navigation, any internal link) open a confirmation with "Stay" (keeps editing, values intact) and "Discard changes" (leaves). Closing or reloading the tab, or navigating away through the browser, triggers the browser's standard leave-page confirmation. With no unsaved changes, nothing is asked.
- Q: Where is "Delete" offered, and what happens after? → A: **Derived** (FR-2.8) **+ Default** (placement and aftermath). "Delete" is offered in the editor of a stored exercise. It is not offered for a new, unsaved exercise. Pressing it opens a confirmation naming the exercise, with "Delete" and "Cancel". Cancel removes nothing. Confirm removes the exercise from the user's library and returns to the list, which shows a notice and the updated count. A deleted exercise can no longer be listed, searched or opened, and there is no undo in this feature. The rule for exercises used in plan blocks (FR-2.9) and the retention of tempo history (FR-2.10) belong to 005 and 008. No plan blocks exist yet.
- Q: How are save failures reported? → A: **Derived** (EC-2.10, Principle I/IV, product principle 2). On any failure (connection lost, server unavailable, unexpected error), the editor keeps every value as typed. It shows a message saying the exercise was not saved and to try again, with no error codes. It offers "Save" again. If the connection drops, the typed values survive reconnection. A failed save stores nothing partial.
- Q: How is a save from another tab detected and resolved? → A: **Derived** (EC-2.9, FR-017) **+ Default** (mechanism). The check happens when the stale tab tries to save. It compares the exercise's stored version with the version this editor opened or last saved. If they differ, nothing is stored yet, and the user sees a warning that the exercise was changed elsewhere, with two choices. "Reload" discards this tab's changes and shows the latest stored values. "Overwrite" stores this tab's values as the new latest version (last save wins). Two tabs open with no changes are never warned.
- Q: What if the exercise was deleted in another tab? → A: **Default.** Saving an exercise that no longer exists stores nothing. The editor says the exercise was deleted elsewhere, keeps the typed values, and offers "Save as new exercise" (creates a new exercise from those values) or "Back to list". Confirming a deletion of an exercise that is already gone reports that it no longer exists and returns to the list. It is not treated as an error.
- Q: Ownership and not-found behavior? → A: **Derived** (Principle II, NFR-3.3, SC-004). Every list, open, save and delete checks that the exercise belongs to the signed-in user. Opening, saving or deleting an exercise that does not exist or belongs to someone else gives the same not-found outcome, so nobody can tell whether it exists. Signed-out visitors are sent to sign-in with the restricted-area notice and return to the screen they tried to open (002 behavior).
- Q: How is user text displayed and logged? → A: **Derived** (Principle IV, NFR-4.6, EC-9.1). Name and instructions are untrusted and always displayed as plain text, exactly as written (no markup or links rendered). Logs, operational events and usage measurement never contain exercise names or instructions.
- Q: Accessibility and language? → A: **Derived** (Principle V, skeleton FR-010). Every list, filter, editor, confirmation and summary control is keyboard-operable, with visible focus and an accessible name. Confirmations take focus and return it on close. Confirmation, warning and failure messages are announced. Field errors are tied to their fields. Touch targets are at least 44 points. Layouts work from 320 to 1920 points wide. Every string, including category names, counts, placeholders and messages, comes from the pt-BR catalog. No string is hard-coded.
- Q: Is there a per-user cap on exercises (Q-4)? → A: **Default.** No cap is enforced in this feature. The library must support at least 500 exercises per user (NFR-2.2). A cap, if decided under Q-4, is added later.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Create and save an exercise (Priority: P1)

A signed-in guitarist opens Exercises, chooses "New exercise", fills in a name, category, default duration, starting and target tempo, and instructions, then saves. The exercise is stored in their personal library and they can return to the list.

**Why this priority**: Exercises are the unit of study that later feeds the plan. Without being able to create one, nothing else has value.

**Independent Test**: Sign in, create an exercise with only a name and instructions, save it, and confirm it appears in the list.

**Acceptance Scenarios**:

1. **Given** an empty editor, **When** the user enters a name and saves, **Then** the exercise is stored, a confirmation is shown, and a "Back to list" action is offered.
2. **Given** an empty editor, **When** the user saves without a name (or with only whitespace), **Then** saving is refused, nothing is stored, and a message appears next to the name field.
3. **Given** a new editor where the user types only a name and instructions, **When** saved, **Then** it is stored with category Technique, 15 minutes, 60 → 120 bpm, and the list shows "Instructions only" for it.
4. **Given** the editor, **When** the user picks a category, **Then** exactly one of Warm-up, Technique, Theory, Repertoire, Improvisation, Ear training is selected, and the selection cannot be cleared.
5. **Given** the editor, **When** the user saves a duration outside 5–120 or not a multiple of 5, or a tempo outside 40–240 or not a whole number, **Then** saving is refused with a message next to that field.
6. **Given** another of the user's exercises already has the same name (ignoring case, accents and surrounding whitespace), **When** the user saves, **Then** the save succeeds and the confirmation includes a duplicate-name warning.
7. **Given** the editor, **When** the user types or changes values, **Then** the side summary panel immediately shows category (color and name), name, duration, starting → target tempo, and "Instructions only".
8. **Given** a newly saved exercise, **When** the user changes a field and saves again, **Then** the same exercise is updated and no second exercise is created.

---

### User Story 2 - Browse, search and filter the library (Priority: P1)

The guitarist sees a list of their own exercises. Each item shows name, category (with its color and name), default duration, starting and target tempo, and a material summary or "Instructions only". They search by name as they type and filter by category; the list states how many are shown out of the total.

**Why this priority**: A library is only useful if exercises can be found quickly.

**Independent Test**: With several exercises across categories, type a search term and choose a category, and confirm results and the "N of M exercises" count update.

**Acceptance Scenarios**:

1. **Given** 11 exercises, **When** the user filters so 3 match, **Then** the list shows "3 of 11 exercises"; with no search or filter it shows "11 of 11 exercises".
2. **Given** the list, **When** the user types in the search box, **Then** results narrow as they type, with no confirm action, matching a substring of the name, ignoring case and accents.
3. **Given** a search or filter with no matches, **When** the list renders, **Then** it shows "0 of M exercises" and offers "Clear filters" and "New exercise".
4. **Given** any category label, **When** shown, **Then** it always appears with both its color and its name.
5. **Given** two users, **When** each views the library, **Then** each sees only their own exercises.
6. **Given** a user with no exercises, **When** they open Exercises, **Then** an empty-library state invites them to create their first exercise.
7. **Given** a search and category are applied, **When** the user opens an exercise and returns with "Back to list" or the browser's back button, **Then** the same search and category are still applied.
8. **Given** exercises "b", "A", "c", **When** the list renders, **Then** they appear in the order A, b, c.

---

### User Story 3 - Edit an exercise (Priority: P2)

The guitarist selects an existing exercise to open the editor with its data, changes fields, and saves. Leaving with unsaved changes asks for confirmation.

**Why this priority**: Exercises evolve as the guitarist practices.

**Independent Test**: Open an exercise, change the tempo, save, reopen and confirm the change persisted.

**Acceptance Scenarios**:

1. **Given** an existing exercise, **When** selected, **Then** the editor opens populated with its data.
2. **Given** unsaved changes, **When** the user tries to leave the editor through the product (Back to list, menu, links), **Then** they are asked to confirm and may "Stay" (values intact) or "Discard changes"; closing or reloading the tab triggers the browser's leave-page confirmation.
3. **Given** no changes, or changes that were just saved, **When** the user leaves, **Then** no confirmation is requested.
4. **Given** an exercise id that does not exist or belongs to another user, **When** opened, **Then** the same not-found outcome is shown.

---

### User Story 4 - Delete an exercise (Priority: P2)

Deleting takes two steps: "Delete", then explicit confirmation.

**Why this priority**: Users must be able to prune the library, but safely.

**Independent Test**: Delete an exercise, cancel at confirmation (still present), repeat and confirm (gone).

**Acceptance Scenarios**:

1. **Given** the editor of a stored exercise, **When** the user chooses "Delete", **Then** a confirmation naming the exercise is requested and nothing is removed yet.
2. **Given** the confirmation, **When** confirmed, **Then** the exercise is removed, the user returns to the list with a notice, and the total count drops by one.
3. **Given** the confirmation, **When** cancelled, **Then** the exercise remains.
4. **Given** the editor of a new, never-saved exercise, **When** viewed, **Then** "Delete" is not offered.

---

### User Story 5 - Resilient saving (Priority: P3)

If saving fails, everything typed is retained and the user can retry. If the same exercise was saved from another tab, the stale tab is warned and the user chooses to reload or overwrite.

**Why this priority**: Protects user work in failure cases.

**Independent Test**: Simulate a failed save and confirm inputs remain and retry works; edit the same exercise in two tabs and save in both.

**Acceptance Scenarios**:

1. **Given** a failed save, **When** the error is shown, **Then** all entered values remain, the message says the exercise was not saved and to try again (no error codes), and "Save" can be retried.
2. **Given** the exercise was saved in another tab since this tab opened or last saved it, **When** the stale tab saves, **Then** nothing is stored and a warning appears offering "Reload" or "Overwrite".
3. **Given** the user chooses "Reload", **Then** the editor shows the latest stored data; **given** "Overwrite", **Then** the stale tab's values are stored.
4. **Given** the exercise was deleted in another tab, **When** this tab saves, **Then** nothing is stored, typed values remain, and the user may "Save as new exercise" or go back to the list.

---

### Edge Cases

- A name that is only whitespace is treated as missing. Surrounding whitespace is trimmed before storage. Names over 100 characters and instructions over 10,000 characters are refused with a message by the field.
- Duration or tempo outside the allowed range, or not on a 5-minute step, or tempo not a whole number, is refused with a message by the field.
- A starting tempo higher than or equal to the target tempo is accepted.
- A library with 500 exercises stays usable for listing, searching and filtering (screen usable within 2 s, search update within 1 s).
- Search ignores case and accents. An empty search shows all.
- Opening, saving or deleting an exercise that no longer exists or belongs to another user shows a not-found outcome without revealing whether it exists.
- Confirming deletion of an exercise already deleted in another tab reports that it no longer exists and returns to the list. Saving it offers "Save as new exercise".
- A user with no exercises sees an empty-library state inviting them to create one.
- Signed-out visitors cannot access the library. They are sent to sign-in and returned afterwards.
- Name and instructions containing markup or links are displayed literally as plain text.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: System MUST show each signed-in user only their own exercises under Exercises, ordered alphabetically by name (ignoring case and accents, ties by creation time), without pagination.
- **FR-002**: Each list item MUST show name, category (color and name), default duration, starting tempo, target tempo, and a material summary. With no material, which is always the case in this feature, the summary reads "Instructions only".
- **FR-003**: Categories MUST be fixed to Warm-up, Technique, Theory, Repertoire, Improvisation, Ear training, each with a distinct color always displayed together with its name. Color MUST never be the only indicator.
- **FR-004**: Users MUST be able to search by name (substring, ignoring case and accents) with results updating as they type, and filter by a single category or "All categories". Search and filter combine with AND, and both are kept in the list's address.
- **FR-005**: Whenever the user has at least one exercise, the list MUST display "N of M exercises" (shown versus total), with correct plurals from the text catalog.
- **FR-006**: When search/filter yields nothing, the list MUST show "0 of M exercises" and offer "Clear filters" and "New exercise". A user with no exercises MUST see an empty-library state inviting them to create one.
- **FR-007**: "New exercise" MUST open an editor with empty name and instructions and the defaults Technique, 15 minutes, 60 bpm starting, 120 bpm target. Selecting an exercise MUST open it with its stored data.
- **FR-008**: An exercise MUST have a required name (trimmed, 1–100 characters), exactly one category, a default duration in {5, 10, …, 120} minutes, starting and target tempos as whole numbers from 40 to 240 bpm (independent of each other), and optional free-text instructions and points of attention (up to 10,000 characters).
- **FR-009**: All material (video, audio, tablature, fretboard) MUST be optional. An exercise with only a name and instructions MUST be valid. Attaching material, tuning, origin and template behavior are out of scope here.
- **FR-010**: Saving with a missing or invalid value MUST be refused with a message next to the offending field, storing nothing.
- **FR-011**: The editor MUST include a summary panel, beside the form on wide screens and below it on narrow ones. It shows category (color and name), name (or the "Untitled exercise" placeholder), duration, and starting → target tempo, plus a material section reading "Instructions only". It updates immediately as the user types.
- **FR-012**: Save MUST store the exercise, announce a confirmation, and offer "Back to list". After the first save, the editor edits the stored exercise, so later saves update it.
- **FR-013**: Repeated names (equal ignoring case, accents and surrounding whitespace, among the same user's other exercises) MUST be allowed, with a warning shown alongside the save confirmation.
- **FR-014**: Leaving the editor with unsaved changes MUST ask for confirmation ("Stay" / "Discard changes") for in-product navigation. Tab close, reload and browser navigation MUST use the browser's leave-page confirmation. No confirmation when there are no unsaved changes.
- **FR-015**: Deleting MUST require two steps in the editor of a stored exercise: "Delete", then a confirmation naming the exercise. Confirming removes it and returns to the list with a notice. Cancelling removes nothing.
- **FR-016**: On save failure, the editor MUST keep all entered data, show a message without error codes saying it was not saved, and allow retry. A failed save MUST store nothing partial.
- **FR-017**: If the exercise was saved elsewhere since this editor opened or last saved it, saving MUST store nothing and warn, letting the user "Reload" (show the latest stored values) or "Overwrite" (store this editor's values). If it was deleted elsewhere, the editor MUST keep the typed values and offer "Save as new exercise".
- **FR-018**: The library MUST support at least 500 exercises per user, with the list usable within 2 seconds and search results updating within 1 second. No per-user cap is enforced.
- **FR-019**: Access to the library MUST require authentication. Every list, open, save and delete MUST verify ownership, and other users' or missing exercises MUST yield the same not-found outcome.
- **FR-020**: Name and instructions MUST be displayed as plain text and MUST NOT appear in logs, operational events or usage measurement.
- **FR-021**: All screens of this feature MUST meet Principle V: keyboard operation with visible focus, accessible names, announced confirmations, warnings and errors, field errors tied to their fields, 44-point targets, 320–1920 point widths, and every string from the pt-BR catalog.

### Key Entities

- **Exercise**: Owned by one user. Attributes: name, category, default duration, default starting tempo, default target tempo, instructions, created/updated times, and a version used to detect saves made elsewhere. Material, tuning and origin are added by later features.
- **Category**: Fixed set of six, each with a catalog name and a distinct color.
- **User**: Owner of a personal exercise library (from sign-in).

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user can create and save a minimal exercise (name and instructions) in under 1 minute.
- **SC-002**: Search results update within 1 second of typing in a library of 500 exercises.
- **SC-003**: 100% of invalid saves (missing name, out-of-range or off-step values, over-length text) are refused with a message next to the offending field and no data stored.
- **SC-004**: No user can see, open, edit or delete another user's exercises.
- **SC-005**: No data entered is lost on a failed save, and no accidental deletion occurs without two explicit steps.
- **SC-006**: Every category appears with both color and name in 100% of places it is displayed.

## Assumptions

- Sign-in (002-google-sign-in) is complete; users are identified and authenticated.
- Template exercises and "Customize" (009), the rule for deleting exercises used in a plan (005), tempo-history retention for deleted exercises (008), tuning and material other than video clips (004 and wave 003) are out of scope. The material summary shows "Instructions only" until material exists.
- New-exercise defaults are Technique, 15 minutes, 60 → 120 bpm (see Clarifications).
- Search matches on name only, as a substring, ignoring case and accents.
- Starting tempo is not required to be lower than the target tempo.
- Concurrent-edit detection applies per exercise, at save time.
- Only Brazilian Portuguese texts ship in this wave (skeleton FR-010).
