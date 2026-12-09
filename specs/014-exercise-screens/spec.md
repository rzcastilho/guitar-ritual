# Feature Specification: Exercise List and Editor Screens

**Feature Branch**: `feature/014-exercise-screens`

**Created**: 2026-12-09

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/008-design-system/005-exercise-screens.md (id 005, exercise-screens)."

## Clarifications

### Session 2026-12-09

Sources: constitution v1.3.0; breakdown `008-design-system/005-exercise-screens.md`; design docs `docs/system-design/02-components.md` (§1 Button, §2 Selection, §3 Text field, §4 Stepper, §5 Card, §11 Small marks), `03-domain-components.md` (§14–16), `04-patterns.md` (§1–3, §5–6) and the catalogs `strings.pt-BR.json` / `strings.en-US.json`; earlier specs 003 (exercise library), 004 (video clips), 005 (weekly plan), 007 (clip player), 009 (template exercises), 012 (system states); and the existing code (exercise validation, list and editor screens).

**List rows and actions**

- Q: Does a team template row offer "Delete"? → A: **Derived** (009 FR-007 and US-3 scenario 3; the server already refuses template deletion). No. A template row offers only "Customize". An own-exercise row offers "Edit" and "Delete". No row ever shows an action that the server refuses. This narrows the breakdown's "and Delete" for templates.
- Q: What exactly does each row column show? → A: **Derived** (03 §16, 04 §5.3, catalog). (1) A 12-point category dot, the exercise name in the display face (17, weight 600), and below it "{category name} · {origin}". Origin is the catalog's "your exercise"/"seu exercício" or the new "template" key. (2) "{n} min · {start}→{target} bpm", for example "15 min · 96→120 bpm", with the caption "Default duration and tempo" below. A start tempo higher than the target is shown as stored, for example "120→96 bpm" (003 allows it). (3) The attached material in words, with the caption "Attached material" below. Only video clips are counted in this feature: "1 video" or "N videos" (catalog plural), and "Instructions only" (catalog `publication.exercises.instructionsOnly`) when there are no clips. Audio, tablature and fretboard words are not shown here (out of scope). (4) The actions.
- Q: How does the user open an exercise from its row? → A: **Default** (03 §16 names only the actions; 02 §1: navigation is a link). "Edit" and "Customize" are links styled as outline buttons. "Edit" opens `/exercises/:id`. "Customize" opens the new-exercise editor prefilled from the template (009 behavior). The exercise name is plain text and not a link. The template's read-only view keeps working at its own address (009). The links keep the current search and category so that "Back to exercises" returns to the same view (existing behavior).
- Q: Long names? → A: **Default** (04 §6.3: text can be up to 40% longer). Exercise and clip names wrap onto more lines and are never cut off with an ellipsis. Long unbroken strings break anywhere. No row or page scrolls sideways.

**Two-press delete**

- Q: How does the confirm state behave? → A: **Derived** (02 §1.4, catalog `common.delete` / `common.confirmDelete`) **+ Default** (revert rules). The first press turns the same button into "Confirm deletion" with the danger style. Its accessible name includes the exercise name: "Delete {name}" becomes "Confirm deletion of {name}". The change is announced politely and focus stays on the button. Nothing is deleted. The button returns to "Delete" without deleting when any of these happens: the user presses Escape, focus leaves the button, or the user presses any other control. At most one row is in the confirm state at a time. There is no timeout (a timer would penalize slow or assistive-technology users). Only a second press while the button is in the confirm state deletes.
- Q: What about exercises used in plan blocks? → A: **Derived** (005 FR-018, SC-007). The block count is computed on the first press. If N ≥ 1, the confirm state also shows "used in N blocks" (catalog plurals) next to the button, linked to the button as its accessible description. A second press deletes the exercise and every block that uses it at that moment, all or nothing (existing behavior). With N = 0, no block text is shown.
- Q: What happens after a delete, and when it fails? → A: **Default** (04 §3.1; 003 "already deleted" behavior). On success the row leaves the list, the "N of M" count updates, and "Exercise deleted." is announced politely. Focus moves to the next row's first action, or to the previous row's if there is no next row, or to the page heading if the list is now empty. If the exercise was already deleted elsewhere, the row is removed and nothing is treated as an error. If the delete fails (server error or no connection), the row stays and its button returns to "Delete". A message inside the row, announced immediately, says that the exercise wasn't deleted and to check the connection and try again. Deletes are never queued offline (they are not practice facts, Principle I).
- Q: Does the editor keep a Delete action, and does it use the same pattern? → A: **Default** (02 §1.4 is a rule for every destructive action; 003 FR-015 placement). Yes. The editor of a stored own exercise keeps "Delete" as an outline item action, and it uses the same two-press, same-button behavior with the same revert rules and block-impact text. This replaces 003's separate confirmation panel. Confirming returns to the list with the "Exercise deleted." notice (existing). "Delete" is not offered for a new, unsaved exercise or a template.

**Search, filter and empty states**

- Q: What does the filter look like and how does it select? → A: **Derived** (02 §2.1, existing single-category `category` address parameter) **+ Default.** Search is a labelled text field ("Search exercises") that matches the name, as it does today. The category filter is a row of toggle chips: "All" followed by each category with its color dot and name, at full chip size (minimum height 44; the 36-point size is reserved for the plan's side library). It is single-select. Pressing a category selects it and deselects the others. Pressing the selected category again, or "All", returns to all. Each chip reports its pressed state. Search and category stay in the address (existing).
- Q: What does a search with no result show? → A: **Derived** (catalog `exercises.empty`, 04 §5.2). The catalog sentence "No exercises match this filter. Clear the search or create a new exercise." (pt-BR: "Nenhum exercício com esse filtro. Limpe a busca ou crie um novo exercício."), followed by an outline "Clear" button (`common.clear`) that resets the search and category. The catalog text is used as written, even though it has two sentences, because the catalog wins over the prompt's wording. No other button appears there.
- Q: Primary buttons in empty states? → A: **Derived** (breakdown "only primary button", 04 §2). The header's "New exercise" is the only primary button in every state of the list page. The empty-library state (no own exercises and no visible templates), the invitation (templates but no own exercises) and the no-result state keep their text, but any "New exercise" link inside them uses the outline style. The empty-library state is distinct from the no-result sentence. Deleting the last own exercise while templates remain shows the invitation. The empty-library state appears only when the whole library (own exercises plus templates) is empty.

**Editor**

- Q: What are the stepper ranges and steps? → A: **Derived** (existing exercise validation; 02 §4). Duration: 5–120 min, step 5. Starting and target tempo: 40–240 bpm, step 1, independent of each other (003: start may exceed target). Each −/+ button is 44 points with an accessible label "Decrease {label}" / "Increase {label}" (catalog `common.decrease`/`common.increase`). At a limit the value stops and that button is disabled. The value is shown in the display face (26, weight 600) with the unit beside it.
- Q: Can stepper values be typed, given a 40→240 tempo range? → A: **Default** (ARIA spinbutton convention; Principle V keyboard operation). Yes. The value is a numeric field styled in the display face. It accepts typed digits and the Up/Down arrow keys (one step each). A typed value that is out of range or off-step gets the existing validation message right below the stepper when saved, and is not silently corrected.
- Q: What does the summary card list? → A: **Derived** (03 §11 inline definition list; 003 summary clarification) **+ Default.** The card keeps the existing "how it looks in the plan" preview (category dot and name, name or "Untitled exercise", duration, start→target tempo), which updates while typing. Below that, attached material is an inline definition list. In this feature the only possible row is "Video clips" → "{n} video(s)", with the count of clips in the current editor list, including clips added but not yet saved. Rows are shown only for material that exists. With no clips, the definition list is replaced by "Instructions only", never an empty block. Audio, tablature and fretboard rows arrive with wave 003.
- Q: How do category chips in the editor behave? → A: **Derived** (02 §2.1; existing required single category). They form a single-choice group (radio semantics) styled as toggle chips. Each chip has its color dot and name, and the selection is announced. A missing category shows the existing message below the group.
- Q: How long does "Saved. View exercises" stay? → A: **Default** (04 §3.1 save indicator; 003 behavior). After a successful save, "Saved." (`text.success`, check icon) and the link "View exercises" appear inline next to "Save exercise", announced politely. They stay until the next change to the form, not on a 3-second timer, because they contain a link. A failed save shows 012's "Not saved. Your changes are still on screen." with "Try again", announced immediately, and keeps everything typed.

**Clips and preview**

- Q: What does a clip row show exactly? → A: **Derived** (03 §15, 04 §5.3, catalog `editor.video.*`) **+ Default** (thumbnail source, link text). Each row has, in order: a 112 × 64 thumbnail, which is the video's standard YouTube thumbnail and decorative (empty alternative text, since the name sits beside it), with a neutral same-size placeholder when the image can't load or the device is offline; the clip name; the range "m:ss – m:ss" in tabular figures with "{length} long" beside it (for example "2:15 – 3:40 · 1:25 long"); the address as a link (13), showing the canonical `youtube.com/watch?v={id}` text and opening in a new tab with no referrer; the "Loop clip" toggle chip, which reports its pressed state and changes the clip's stored loop preference in the draft; and a 44-point circular outline remove button labelled "Remove clip {name}".
- Q: Add-clip form fields and validation? → A: **Derived** (02 §3 inline form, 004 validation, catalog). The fields are Video link (proportion 3), Start (1), End (1) and Clip name (2), each with a visible label, followed by the secondary "Add clip" button as the last item. Times use tabular figures with "0:00" as placeholder. The name is optional and defaults to "Clip {number}". Every error is shown in `text.danger` directly below its field, gives the catalog fix-it text (`editor.video.error.link`, `.time`, `.order`), marks the field invalid, and is announced immediately (assertive). Existing limits are kept: end must be after start, times up to 720:00, at most 20 clips, names up to 100 characters.
- Q: How does the preview relate to the clip rows (007 had a per-row "Preview" action)? → A: **Derived** (03 §14, 007 preview clarifications) **+ Default.** The per-row "Preview" action is replaced by the player's clip selector. The preview appears below the clip list when the list has at least one clip. The selector holds one button per clip, in list order, showing the name and range; selection follows the single rule and is announced. The first clip is selected by default. The embedded video loads only when the user first presses play or picks a clip, so opening the editor makes no extra request to the video platform. The preview uses the current draft clips, including unsaved ones. Removing the selected clip stops playback and selects the first remaining clip; removing the last clip removes the preview.
- Q: What does the position bar show? → A: **Derived** (03 §14, 007 US-1 scenario 6). It shows the time elapsed within the clip, a bar that spans only the clip, and the clip length (`text.tertiary`), in tabular figures. For example, at video position 2:27 of a 2:15–2:45 clip it shows "0:12" and "0:30". It updates at least once per second.
- Q: How do the player's controls relate to the draft? → A: **Derived** (007). "Back to clip start" (secondary) seeks to the clip start. The player's "Loop clip" chip starts from the clip's draft value but only affects playback. It never changes the draft or counts as an unsaved change; only the row's chip does. Speed is a pill segmented control (0.5×, 0.75×, 1×; pt-BR "0,5×", "0,75×") with each item reporting whether it is pressed, and it starts at 1×. "Open on YouTube" opens the video at the clip start in a new tab.
- Q: Video that cannot load in the preview? → A: **Derived** (04 §3.2 "Video unavailable", FR-018). The 16:9 area keeps its shape on `bg.media` with "This video can't be played here.", the likely reason, and an "Open on YouTube" link. The form, clip list and save stay usable.

**Copy, accessibility, widths**

- Q: Which strings are new? → A: **Derived** (Principle V, 04 §6.1, §6.3). Existing catalog keys are reused wherever they exist. Any string the screens need that is missing from the catalog (for example the "template" origin, "Confirm deletion of {name}", the delete-failed message, "Exercise deleted.") is added in pt-BR and en-US in the same change, with ICU plurals where counts appear. No string is concatenated from fragments.
- Q: Which widths must work? → A: **Derived** (Principle V, 04 §1.2/§1.4). Every width from 320 to 1920. The breakdown's 390 is the acceptance example. The list is one column. The editor's form (base 600, grows) and summary (base 300) stack, with the form first, when they no longer fit. At 320 the page side margin may drop to 16.
- Q: Accessibility minimums for these screens? → A: **Derived** (Principle V, 04 §3). Every control has a touch target of at least 44 points (chips, delete, stepper buttons, remove, selector, speed items). The speed items keep their designed 36-point pill look, but each one's hit area extends to 44, because the constitution overrides the design measurement. Every control also has an accessible name and a visible keyboard focus ring, announces its toggle state, and works in both themes with 4.5:1 text contrast. Transitions are disabled under reduced motion.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Browse and find exercises on a tidy shelf (Priority: P1)

A guitarist opens the exercise library and sees their exercises as a column of rows. Each row shows, in four columns: the exercise name with its category color dot and, below, the category name and origin ("your exercise" or "template"); the default duration and tempos (e.g. "15 min · 96→120 bpm"); the attached material in words ("1 video" or "Instructions only"); and the actions ("Edit" and "Delete" on their own exercises, only "Customize" on team templates). They narrow the list with a search field and single-select category filter chips, and start a new exercise with the single primary "New exercise" page action.

**Why this priority**: The library is the entry point to all exercise work; a scannable list delivers value on its own.

**Independent Test**: Load the library with a mix of own exercises, team templates, with and without clips; verify row content, search, category filtering and the empty-result message.

**Acceptance Scenarios**:

1. **Given** exercises of different origins and material, **When** the library opens, **Then** each row shows name, category (name beside its color dot), origin, duration and tempos, and material in words, and "New exercise" is the only primary button on the page.
2. **Given** the library, **When** the user types a search or toggles a category chip, **Then** the list narrows to matching exercises and the chips show their selected state.
3. **Given** a search or filter with no match, **When** the list is empty, **Then** the catalog sentence "No exercises match this filter. Clear the search or create a new exercise." appears with an outline "Clear" button that resets search and category.
4. **Given** a team template row, **When** the user views its actions, **Then** only "Customize" is offered (no "Delete"); on the user's own exercise the actions are "Edit" and "Delete".
5. **Given** a 390-pixel-wide window (and any width from 320 to 1920), **When** the library is shown, **Then** each row wraps its columns into a stack and the page has no sideways scroll.

---

### User Story 2 - Delete an exercise with a two-press confirmation (Priority: P1)

The user presses "Delete" on a row; the same button becomes "Confirm deletion" in the danger style. Only a second press on that same button removes the exercise.

**Why this priority**: Prevents accidental data loss in a screen where deletion is one tap away.

**Independent Test**: Press Delete once and verify nothing is removed; press again and verify removal.

**Acceptance Scenarios**:

1. **Given** an exercise row, **When** the user presses "Delete" once, **Then** the button reads "Confirm deletion" in the danger style, its accessible name includes the exercise name, the change is announced, and the exercise remains; if the exercise is used in N ≥ 1 plan blocks, "used in N blocks" appears beside the button.
2. **Given** the confirm state, **When** the user presses the button again, **Then** the exercise (and any plan blocks using it) is deleted, it disappears from the list, the count updates and "Exercise deleted." is announced.
3. **Given** the confirm state, **When** the user presses Escape, moves focus away, presses another control or leaves, **Then** the button returns to "Delete" and nothing is deleted.
4. **Given** the confirm state, **When** the second press fails (server error or offline), **Then** the row stays, the button returns to "Delete" and a message in the row, announced immediately, says it wasn't deleted and to try again.

---

### User Story 3 - Create and edit an exercise (Priority: P1)

The user opens the editor in two columns that stack on narrow windows. The form has the name as the prominent field, category chips (each with its color dot and name), instructions, and default duration and tempos as steppers with −/+ buttons and display-face values. Beside it, a summary card lists attached material as a definition list. "Save exercise" is the primary button; success shows "Saved. View exercises" inline.

**Why this priority**: Creating and changing exercises is the core purpose of the library.

**Independent Test**: Create an exercise, change its values with steppers, save, and verify the inline success message and that the list reflects it.

**Acceptance Scenarios**:

1. **Given** the editor, **When** the user fills the name, picks a category chip and adjusts duration and tempos with −/+, **Then** values update in the display face by the step (duration 5 min within 5–120; tempos 1 bpm within 40–240), the button at a limit is disabled, and the values can be saved.
2. **Given** a valid form, **When** the user presses "Save exercise", **Then** the exercise is stored and "Saved. View exercises" appears inline (announced politely) with a link to the list, staying until the next change.
3. **Given** invalid fields (e.g. empty name), **When** saving, **Then** a message right below the field says how to fix it.
4. **Given** a team template, **When** the user chooses "Customize", **Then** the new-exercise editor opens prefilled from the template, and saving creates a copy owned by the user (009 behavior).
6. **Given** a stored own exercise in the editor, **When** the user presses "Delete", **Then** the same two-press behavior as the list applies and confirming returns to the list with "Exercise deleted.".
5. **Given** a 390-pixel-wide window, **When** the editor is shown, **Then** the two columns stack with no sideways scroll.

---

### User Story 4 - Manage video clips and preview them (Priority: P2)

In the editor, attached video clips appear as list rows with thumbnail, name, range in "2:15 – 3:40" format with its duration, the address as a link, a "Loop clip" chip and a remove button. An inline add-clip form with visible labels and tabular-figure time fields lets the user attach a new clip. A clip preview offers a clip selector, a 16:9 video area, a position bar representing only the clip, "Back to clip start", "Loop clip", speeds 0.5×/0.75×/1×, and "Open on YouTube".

**Why this priority**: Clips are the main material today, but the exercise itself is usable without them.

**Independent Test**: Add a clip with valid and invalid addresses, remove it, and exercise every preview control.

**Acceptance Scenarios**:

1. **Given** an exercise with clips, **When** the editor opens, **Then** each clip row shows a 112 × 64 thumbnail (placeholder if it can't load), name, range "m:ss – m:ss" with "{length} long", the address as a link opening in a new tab, a "Loop clip" chip reporting its pressed state, and a remove button labelled with the clip name.
2. **Given** the add-clip form, **When** the user enters an invalid address, **Then** the message appears right below the field, says how to fix it and is announced immediately to assistive technology.
3. **Given** a valid clip, **When** added, **Then** it appears in the list, in the preview's clip selector, and in the summary card's "Video clips" count.
4. **Given** the preview, **When** the user selects a clip, **Then** the position bar spans only that clip's range and shows elapsed time within the clip and the clip length; "Back to clip start" returns to its start; the player's "Loop clip" repeats it without changing the draft; speed buttons set 0.5×, 0.75× or 1×; "Open on YouTube" opens the source.
5. **Given** the video cannot load, **When** the preview is shown, **Then** the 16:9 area keeps its shape with "This video can't be played here.", the likely reason and an "Open on YouTube" link, and the rest of the screen stays usable.
6. **Given** the editor opens with clips, **When** the user has not pressed play or picked a clip, **Then** no video is loaded from the platform; removing the selected clip selects the first remaining clip, and removing the last clip removes the preview.

---

### Edge Cases

- Very long exercise or clip names wrap (never truncated); unbroken strings break anywhere; no row or page scrolls sideways.
- Steppers stop at the minimum and maximum allowed values (duration 5–120, tempos 40–240) and the button at the limit is disabled; a typed out-of-range or off-step value gets the existing message below the stepper on save.
- An exercise with no clips shows "Instructions only" in its row, and the summary card shows "Instructions only" in place of the definition list, never an empty block.
- Clip end earlier than or equal to start, or times beyond sensible values, are rejected with a fix-it message under the field.
- Deleting the last own exercise while templates remain shows the invitation; when the whole library (own plus templates) is empty, the empty-library state shows, distinct from the no-result sentence. Neither adds a second primary button.
- Deleting an exercise already deleted elsewhere removes its row without an error.
- A template row never shows "Delete"; a hand-built delete of a template is refused by the server (009).
- Offline or failed save/delete shows a message saying what happened and what to do, using the existing system states; deletes are not queued offline, and nothing typed is discarded on a failed save.
- Light and dark themes both keep category name next to its color (color is never the only cue).

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The exercise list MUST render one row per exercise with four wrapping columns: name (display face) with 12-point category dot plus "{category} · {origin}"; "{n} min · {start}→{target} bpm" with caption "Default duration and tempo"; video count in words ("1 video"/"N videos") or "Instructions only" with caption "Attached material"; actions.
- **FR-002**: Origin MUST read "your exercise" or "template" (Portuguese catalog equivalents, English kept in step).
- **FR-003**: Own-exercise rows MUST offer "Edit" (link to the editor) and "Delete"; team-template rows MUST offer only "Customize" (link to the prefilled new-exercise editor) and MUST NOT offer "Delete". Edit/Customize links MUST keep the current search and category.
- **FR-004**: "Delete" (in the list and in the editor of a stored own exercise) MUST require two presses on the same button; the first turns it into "Confirm deletion" in the danger style, announces it, shows "used in N blocks" when N ≥ 1, and deletes nothing. Escape, focus leaving the button, or pressing another control MUST revert it to "Delete"; at most one row is in the confirm state; there is no timeout. A confirmed delete removes the exercise and its blocks all-or-nothing, announces "Exercise deleted.", updates the count and moves focus to the next row (else previous row, else the heading).
- **FR-005**: Search MUST be a labelled text field matching the name; the category filter MUST be single-select toggle chips ("All" plus each category with dot and name, minimum height 44, pressed state announced, pressing the selected chip returns to all), with both kept in the address. When nothing matches, the catalog `exercises.empty` sentence MUST appear with an outline "Clear" button.
- **FR-006**: The header's "New exercise" MUST be the only primary button on the list page in every state (rows, invitation, empty library, no result).
- **FR-007**: At every width from 320 to 1920 (390 as the acceptance example), rows MUST stack when they no longer fit and the page MUST NOT scroll sideways.
- **FR-008**: The editor MUST use two columns (form base 600 and growing; summary base 300) that stack, form first, when they no longer fit. The summary card MUST keep the plan preview (category, name, duration, tempos, updated while typing) and list attached material as an inline definition list ("Video clips" → count of current draft clips), replaced by "Instructions only" when there are no clips.
- **FR-009**: The form MUST have the name as the prominent field, single-choice category chips each showing color dot and name, an instructions field, and duration (5–120, step 5) and start/target tempos (40–240, step 1) as steppers with labelled 44-point −/+ buttons that disable at limits and display-face values that also accept typing and arrow keys.
- **FR-010**: "Save exercise" MUST be the primary action; on success the editor MUST show "Saved. View exercises" inline linking to the list, announced politely, until the next form change; a failed save MUST show the system state "Not saved. Your changes are still on screen." with "Try again" and keep all input.
- **FR-011**: Video clips MUST appear as list rows with a 112 × 64 decorative YouTube thumbnail (same-size placeholder on failure), name, range in "m:ss – m:ss" format with "{length} long", the canonical address as a link opening in a new tab without referrer, a "Loop clip" chip that toggles the draft loop preference and reports its state, and a remove button labelled with the clip name.
- **FR-012**: The add-clip form MUST be inline (Video link, Start, End, Clip name, then secondary "Add clip") with visible labels and time fields in tabular figures with "0:00" placeholder; existing clip limits are kept.
- **FR-013**: An invalid clip address, time or order MUST show the catalog fix-it message directly below the offending field, mark it invalid, and be announced immediately to assistive technology.
- **FR-014**: When at least one clip exists, the clip preview MUST provide a clip selector (replacing per-row "Preview", first clip selected), a 16:9 video area that loads the platform player only after the first play or selection, a position bar representing only the clip (elapsed within clip and clip length), "Back to clip start", a playback-only "Loop clip" chip that never changes the draft, speeds 0.5×/0.75×/1× (starting at 1×), and "Open on YouTube" at the clip start. Removing the selected clip selects the first remaining one; removing the last removes the preview.
- **FR-015**: Every category MUST be shown with its name beside its color wherever it appears.
- **FR-016**: All screen copy MUST follow the design catalog in Portuguese with English kept in step; missing strings (e.g. "template" origin, "Confirm deletion of {name}", delete-failed message, "Exercise deleted.") MUST be added to both languages in the same change, with plurals and no concatenation.
- **FR-020**: Every control MUST have a touch target of at least 44 points, an accessible name, a visible keyboard focus ring and announced toggle state, in both themes, with transitions disabled under reduced motion.
- **FR-017**: A user MUST only see and change their own exercises and clips, as already enforced by the existing library.
- **FR-018**: Failures (save, delete, video load) MUST state what happened and what to do, without error codes, and MUST NOT block the rest of the screen.
- **FR-019**: This feature MUST NOT add audio, tablature or fretboard editor sections.

### Key Entities

- **Exercise**: A named practice item with category, instructions, default duration, tempo range, origin (own or team template) and attached material.
- **Category**: A named group with an associated color, shown as dot plus name.
- **Video clip**: A segment of an online video attached to an exercise, with name, address, start, end and optional loop preference.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user can find a specific exercise in a library of 50 using search or filter in under 10 seconds.
- **SC-002**: 100% of exercise deletions (list and editor) require a second press on the same button; no single press removes an exercise, and no template row offers Delete.
- **SC-003**: A user can create an exercise with name, category, duration and tempos in under 2 minutes without help.
- **SC-004**: At 320 and 390 px width, 100% of list and editor views have no sideways scroll.
- **SC-005**: 100% of invalid-address and invalid-field messages appear directly beneath the offending field and are announced immediately.
- **SC-006**: Every category occurrence in the screens shows its name alongside its color, in both themes.
- **SC-007**: Every visible string exists in both Portuguese and English.

## Assumptions

- Exercise library, video clip, and team template behavior (features 003, 004, 009) already exist; this feature only reworks their screens to the design system.
- The design foundations, shell, themes and system states (010–012) are available and reused.
- Existing validation rules for exercises and clips are kept; only their presentation changes.
- Default clip-player behavior from the existing clip player feature (007) is reused for the preview, with the per-row "Preview" action replaced by the clip selector.
- Audio, tablature and fretboard sections arrive in a later wave and are out of scope.
