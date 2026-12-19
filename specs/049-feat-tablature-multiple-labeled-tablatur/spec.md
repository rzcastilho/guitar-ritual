# Feature Specification: Multiple Labeled Tablatures per Exercise

**Feature Branch**: `feature/049-feat-tablature-multiple-labeled-tablatur`

**Created**: 2026-12-18

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/ad-hoc/104-feat-tablature-multiple-labeled-tablatur.md (id 104). Source: GitHub issue #112, feat(tablature): multiple labeled tablatures per exercise (variations)."

## Clarifications

### Session 2026-12-18

Each entry is marked **Derived** (settled by the issue, the operator notes or `specs/021-tablature/spec.md`) or **Default** (nothing settles it; conventional, constitution-consistent choice).

- Q: What changes for the author? → A: **Derived** (issue #112). An exercise carries one or more **tablatures** (also called variations), each with a label, so variations of one exercise live together instead of being duplicated as separate exercises. This extends `021-tablature`, which gave every exercise exactly one tablature; every 021 rule that is not changed here still applies to each tablature on its own.
- Q: What does each tablature keep, and what is shared? → A: **Derived** (issue #112). Each tablature has its own label, time signature, measure count, notes and **tempo hint** (beats per minute). The **tuning** stays one per exercise, shared by all its tablatures (021). Changing the tuning warns when **any** tablature has notes.
- Q: How is a new tablature started? → A: **Derived** (issue #112, Decisions). "Add tablature" asks whether to start **blank** (2 measures, 4/4, no notes, no tempo hint) or as a **copy of the current tablature** (signature, measures, notes and tempo hint; the copy is independent). The new tablature gets the default label "Variation N" (pt-BR "Variação N"), N being the lowest positive number whose default label is not taken, and becomes the selected one.
- Q: What are the label rules? → A: **Derived** (issue #112). A label is plain text of 1 to 40 characters after trimming surrounding spaces. Labels are **required when the exercise has more than one tablature** and are **unique within the exercise** (compared ignoring letter case and surrounding spaces). **Default** for the single-tablature case: an exercise with exactly one tablature may keep its label empty; a single tablature that already has a label keeps it, but it is not shown in read-only or practice views (no label noise).
- Q: How many tablatures, and what are the limits of each? → A: **Derived** (issue #112; 021). At most **8 tablatures per exercise** (at the cap "Add tablature" is unavailable and a message names the limit); at least 1 (the last one cannot be removed). Each tablature keeps the 021 limits: 1 to 16 measures, at most 1536 notes, and the server refuses a whole save on any invalid value (021 FR-016, whole-value refusal).
- Q: What can the author do with tablatures in the editor? → A: **Derived** (issue #112). A tab strip above the staff lists the tablatures by label; the author can select, add (blank or copy), rename, reorder and remove them. "Duplicate" is the same as adding a copy of the selected tablature. Removing a tablature that holds notes asks for confirmation (Continue / Cancel); removing a blank one does not. The editor edits one tablature at a time (the selected one), with the 021 staff, number pad, techniques and warnings applying to it. Switching the selected tablature never loses edits of the others.
- Q: How are tablatures saved? → A: **Derived** (021 FR-016). All tablatures, labels, order, tempo hints and the tuning are part of the exercise and are stored only by the exercise's explicit Save, all or nothing with the other fields, and count as unsaved changes for the leave confirmation and the other-tab check. Each tablature is validated independently, but one invalid tablature refuses the whole save and the message names the offending tablature by label.
- Q: What does the tempo hint do? → A: **Derived** (issue #112). The tempo hint is optional, in the same beats-per-minute range the practice metronome already accepts. When a tablature is selected in a practice session and has a tempo hint, the session metronome tempo for that block changes to it; when it has none, the metronome falls back to the opening tempo it would have used without any tablature (the block's tempos and the player's logged progression; see the tempo-interaction clarification below). **Default**: the change applies when the player selects the variation (including the one the block opens on); it never interrupts a running metronome beat mid-click and never overwrites what the player logs as their own tempo practiced for the block unless the player logs it.
- Q: What do read-only, practice, gallery and template views show? → A: **Derived** (issue #112). When an exercise has more than one tablature, every view that shows its tablature (practice session, library read-only view, gallery detail) shows a **tablature switcher** with the labels and the selected tablature below it. With exactly one tablature there is no switcher and no label: it renders exactly as today. Switching works with keyboard, touch and mouse, announces the selected tablature to assistive technology, and works offline once the session has loaded.
- Q: Which tablature does a block open on, and is the choice remembered? → A: **Derived** (issue #112, Decisions). Plan blocks do **not** pin a variation: a block always opens on the **first** tablature. During one practice session the app remembers the last variation the player selected **per block**, so returning to that block within the same session shows it again. The memory is not stored on the server and is gone when the session ends.
- Q: Does an exercise "have tablature"? → A: **Derived** (021). An exercise **has tablature** when at least one of its tablatures holds at least one note. A blank extra tablature does not by itself make an exercise show tablature in the library or practice. In practice and read-only views, a blank tablature among non-blank ones still appears in the switcher (it is a labeled variation) and shows the blank staff.
- Q: How do existing exercises migrate? → A: **Derived** (issue #112). Every existing exercise's single tablature becomes its **first and only** tablature with no label and no tempo hint; signature, measures, notes and tuning are preserved exactly. No exercise looks different after the change and no one has to take any action.
- Q: Do copies, publications and exports carry every tablature? → A: **Derived** (issue #112). Copying an exercise (plan copy, template copy, gallery copy) carries every tablature with its label, order, signature, measures, notes and tempo hint, independent of the original. Publishing to the gallery and later reading a publication show every variation with its label, preserved as it was when published. The user's data export includes every tablature with its label, order and tempo hint.
- Q: What do team and template imports accept? → A: **Derived** (issue #112). The template material format accepts a **list** of labeled tablatures and **still accepts** the previous single-tablature shape (read as one unlabeled tablature), so existing template files keep loading unchanged.
- Q: What exact range does the tempo hint accept? → A: **Derived** (existing practice metronome, `MIN_BPM`/`MAX_BPM`; 021 FR-016). A whole number of beats per minute from **40 to 240** inclusive, or empty. A decimal, a non-number or a value outside 40–240 is refused as a whole value (no rounding, no clamping); 39 and 241 are refused, 40 and 240 accepted.
- Q: How does the tempo hint interact with the metronome's opening tempo (the tempo progression from the player's logged tempos)? → A: **Derived** (issue #112: the hint is "used by the metronome when that variation is selected; falls back to the exercise/block tempo when unset") + **Default** for the details. When a block opens, or the player selects a tablature, the metronome tempo becomes that tablature's hint when it has one; when it has none, the metronome uses the **opening tempo the block gets today** (block start/target tempos and the player's logged progression, unchanged). While a hint is in effect, the metronome's origin text says the tempo comes from the variation (e.g. "Variation tempo" / "Tempo da variação") instead of the progression origin. After a switch the player can still adjust the tempo by hand as today; the adjustment lasts until the next switch. A running metronome keeps running and applies the new tempo from the next beat. Logged tempo practiced stays per block and is never written by a switch. When the block has no metronome (no metronome tool or no block tempos), the hint is ignored and no metronome appears.
- Q: Which tablature is selected when the editor or a read-only view opens? → A: **Default** (convention: same rule as practice blocks). Always the **first** tablature. Read-only views (library, gallery detail) do not remember a selection between visits.
- Q: How long does the practice per-block memory last? → A: **Default** (existing practice session keeps its session marks in the browser tab's session storage). The last selected variation per block is kept on the device for the current practice session in that browser tab, **including a page reload** during it; it is cleared when the session ends or the tab is closed, and is never sent to the server. If the remembered tablature no longer exists in the loaded exercise (e.g. it was removed and the session reloaded), the block opens on the first tablature.
- Q: What does the editor's tab strip show for an exercise with one unlabeled tablature? → A: **Default** (keeps today's look while making "Add tablature" reachable). The strip shows the single tablature as one tab with a placeholder name "Tablature" / "Tablatura" (the label stays empty in data) and the "Add tablature" control; the label field is optional there. With two or more tablatures every tab shows its label.
- Q: Where does the "Blank or Copy of current" choice appear? → A: **Default** (convention for a two-option choice that must be accessible). A small dialog or menu opened by "Add tablature" with two actions, "Blank" / "Em branco" and "Copy of current" / "Cópia da atual", plus Cancel (Escape closes it without adding). Keyboard focus moves into it and returns to "Add tablature" on close.
- Q: What is out of scope? → A: **Derived** (issue #112, Decisions). Plan blocks pinning a variation (a possible later issue); per-tablature tuning; audio playback of tablature; notation changes inside a tablature (021 rules unchanged).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Keep an exercise's variations together and switch in practice (Priority: P1)

The guitarist has an exercise with an alternate fingering. The author writes the variations in the same exercise, each with a label and, if wanted, its own tempo, and during practice the player switches between them.

**Why this priority**: Gathering variations in one exercise and playing them is the whole purpose; everything else supports it.

**Independent Test**: Create two tablatures labeled "Position 5" and "Legato" with different tempo hints on one exercise, save, add it to a plan, open the block in practice, switch from the first to the second: the second staff and its tempo appear.

**Acceptance Scenarios**:

1. **Given** an exercise with exactly one tablature, **When** it is shown in practice or any read-only view, **Then** it looks as it does today, with no switcher and no label.
2. **Given** an exercise with two tablatures, **When** a practice block for it opens, **Then** a switcher lists both labels, the first tablature is selected and shown, and the selection is announced to assistive technology.
3. **Given** a practice block with two tablatures where the second has a tempo hint, **When** the player selects the second, **Then** its staff replaces the first and the metronome tempo for the block becomes the hint.
4. **Given** the second tablature has no tempo hint, **When** the player selects it, **Then** the metronome uses the opening tempo the block gets today (block tempos and the player's logged progression).
5. **Given** the player selected the second tablature in block A and moved to block B and back to block A in the same session, **When** block A shows again, **Then** the second tablature is still selected; **When** a new session starts, **Then** every block opens on its first tablature.
6. **Given** the connection is lost after the session loaded, **When** the player switches variation, **Then** every tablature still shows.

---

### User Story 2 - Add, label, reorder and remove tablatures in the editor (Priority: P1)

The author manages the variations of an exercise from a tab strip above the staff.

**Why this priority**: Without authoring there are no variations to practice.

**Independent Test**: In an exercise with one tablature, add a copy, rename it, add a blank one, reorder, remove one with notes (confirm), save, reopen: the order, labels, tempos and notes are as left.

**Acceptance Scenarios**:

1. **Given** an exercise with one tablature, **When** the author chooses "Add tablature", **Then** the author is asked "Blank" or "Copy of current"; choosing Blank adds a blank tablature labeled "Variation 2", choosing Copy adds an independent copy of the selected one with the same notes and tempo hint, and the new tablature is selected. If the original tablature had no label, it receives the default label "Variation 1" so labels are present once there are two.
2. **Given** several tablatures, **When** the author renames one to the label of another (ignoring case), **Then** the editor shows that the label is already used and Save is refused until fixed.
3. **Given** a label of 41 characters or an empty label with more than one tablature, **When** the author tries to save, **Then** it is refused with a message naming the tablature and the rule; a label of exactly 40 characters is accepted.
4. **Given** three tablatures, **When** the author moves one up, down or by drag, **Then** the order in the strip changes, and it is kept after Save; reordering works with the keyboard.
5. **Given** a tablature with notes, **When** the author removes it, **Then** a confirmation (Continue / Cancel) appears and Cancel keeps it; **Given** a blank tablature, **When** removed, **Then** no confirmation appears.
6. **Given** two tablatures, **When** one is removed, **Then** one remains; **Given** one tablature, **Then** removal is unavailable. When one remains, its label may be emptied.
7. **Given** eight tablatures, **When** the author looks at "Add tablature", **Then** it is unavailable and a message names the 8-tablature limit.
8. **Given** tablature B has an invalid value and tablature A is valid, **When** the author saves, **Then** the whole save is refused, the message names B by label, and A's edits are not stored either.
9. **Given** unsaved edits in several tablatures, **When** the author switches the selected tablature, **Then** no edit is lost, and leaving the page asks for the usual unsaved-changes confirmation.
10. **Given** a tablature with a tempo hint field, **When** the author enters a value outside the metronome's accepted range, **Then** it is refused with a message; leaving it empty is accepted.

---

### User Story 3 - Existing exercises keep working untouched (Priority: P1)

Every exercise created before this feature continues to show and behave exactly as before.

**Why this priority**: Data loss or visible change on release would break existing users' practice.

**Independent Test**: Take exercises with written tablature, blank tablature and different tunings before the change; after it, each shows the same staff, tuning and notes, with no switcher and no label.

**Acceptance Scenarios**:

1. **Given** an exercise with a written tablature, **When** the feature is released, **Then** it has exactly one tablature with the same signature, measures, notes and tuning, no switcher and no label.
2. **Given** an exercise with a blank tablature, **When** the feature is released, **Then** it still does not count as having tablature in the library and practice.
3. **Given** an old template or exported file with the single-tablature shape, **When** it is loaded, **Then** it is read as one unlabeled tablature and nothing fails.

---

### User Story 4 - Variations travel with copies, gallery and export (Priority: P2)

Variations are preserved when the exercise is copied, published and exported.

**Why this priority**: Without it variations would silently disappear when sharing or backing up, but the core authoring and practice loop already works.

**Independent Test**: Publish an exercise with three labeled tablatures, copy it from the gallery into another account: the copy has all three with labels, order, notes and tempo hints, independent of the original; export data and find the same three.

**Acceptance Scenarios**:

1. **Given** an exercise with several tablatures, **When** it is copied into a plan, from a template or from the gallery, **Then** the copy has every tablature with labels, order and tempo hints, and editing the copy does not change the original.
2. **Given** a published exercise with several tablatures, **When** its gallery detail is opened, **Then** a switcher shows every labeled variation read-only, as published, even if the author later edits the exercise.
3. **Given** an exercise with a single tablature, **When** it is published, **Then** its gallery detail has no switcher.
4. **Given** a data export is requested, **When** it is produced, **Then** every tablature of every exercise appears with label, order, tempo hint, signature, measures and notes.
5. **Given** a template file listing several labeled tablatures, **When** it is loaded, **Then** the created exercises carry them in that order.
6. **Given** a template file with more than 8 tablatures, an invalid label or a duplicated label, **When** it is loaded, **Then** the whole template is refused with a message naming the problem.

---

### User Story 5 - Keyboard and screen-reader use of the tab strip and switcher (Priority: P2)

Everyone can manage and switch tablatures without a mouse.

**Why this priority**: Constitution Principle V requires it on every screen, but it refines a working flow.

**Independent Test**: With keyboard only, add a tablature, rename it, reorder it, remove it, then in practice switch variation; a screen reader announces each label and which one is selected.

**Acceptance Scenarios**:

1. **Given** the tab strip or switcher, **When** the user uses the keyboard, **Then** arrow keys move between tabs, Enter or Space selects, focus is visible and every control has an accessible name.
2. **Given** the selected tablature changes, **When** a screen reader is in use, **Then** the new label and its position among the total (for example "Legato, 2 of 3") are announced.
3. **Given** any width from 320 to 1920 points, **When** the strip or switcher has many or long labels, **Then** it scrolls or wraps inside its container without making the page scroll horizontally, and touch targets meet 44 points.

---

### Edge Cases

- Adding a copy when the selected tablature has hidden notes past the last measure (021): the copy carries them hidden too, and they are discarded on Save like any hidden note.
- Default label collision: if "Variation 2" is already used (for example after a rename), the next default label uses the lowest free number.
- Removing the first tablature makes the next one first, which is now the one blocks open on.
- Reordering changes which tablature blocks open on (always the first); it never changes any label.
- Two tablatures with identical content but different labels are allowed.
- A tempo hint in a tablature of an exercise whose blocks have their own tempo: the hint wins only while that tablature is selected; with no hint the block's opening tempo (block tempos and logged progression) applies. A hint on the first tablature also sets the tempo the block opens at.
- A block without the metronome tool (or without tempos) ignores every tempo hint; switching variation only changes the staff.
- Tuning change with notes only in a non-selected tablature still shows the warning (any tablature with notes).
- Another browser tab saved the exercise meanwhile: the existing other-tab check covers all tablatures; "Overwrite" replaces all of them.
- A published snapshot or an export made before this feature, with the single-tablature shape, still loads and reads as one unlabeled tablature.
- A label made of only spaces counts as empty; labels are displayed as plain text, never interpreted (Principle IV).
- A practice session already running when the feature is released and the exercise is edited in another tab: the session keeps what it loaded, as for any exercise edit today.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Every exercise MUST carry an ordered list of 1 to 8 tablatures. Each tablature MUST have its own label, time signature, measure count, notes and optional tempo hint; the tuning MUST remain one per exercise, shared by all its tablatures.
- **FR-002**: Each tablature MUST follow every 021 tablature rule on its own (1–16 measures, at most 1536 notes, fret 0–24 or muted, one note per string and position, techniques only on fretted notes, staff-position reflow and hidden-note behavior), and the system MUST validate each tablature independently, refusing the whole save, with a message naming the offending tablature by label, when any is invalid.
- **FR-003**: A label MUST be 1 to 40 characters after trimming, MUST be unique within the exercise (ignoring letter case and surrounding spaces) and MUST be required whenever the exercise has more than one tablature; an exercise with exactly one tablature MAY have no label. Labels MUST be treated as untrusted plain text.
- **FR-004**: The editor MUST show a tab strip above the staff listing the tablatures by label, with the selected one editable; edits to other tablatures MUST never be lost by switching.
- **FR-005**: "Add tablature" MUST ask the author to start Blank (2 measures, 4/4, no notes, no tempo hint) or as a Copy of the selected tablature (independent), MUST name it "Variation N" / "Variação N" with the lowest free N, MUST select it, and MUST be unavailable at 8 tablatures with a message naming the limit. Going from one tablature to two MUST label the original "Variation 1" / "Variação 1" when it has no label.
- **FR-006**: The author MUST be able to rename, reorder (with pointer and with keyboard), duplicate (same as Add → Copy) and remove tablatures; removing a tablature with notes MUST ask for confirmation with Cancel keeping it; the last remaining tablature MUST NOT be removable.
- **FR-007**: Each tablature MUST accept an optional tempo hint, a whole number of beats per minute from 40 to 240 inclusive (the practice metronome's range), and MUST refuse a decimal, non-numeric or out-of-range value as a whole value, without rounding or clamping; an empty hint MUST be accepted.
- **FR-008**: Tablatures, their labels, order, tempo hints and the tuning MUST be saved only through the exercise's explicit Save, all or nothing with the exercise, and MUST count as unsaved changes and be covered by the stale-tab check (021 FR-016); the server MUST validate every value regardless of the client.
- **FR-009**: Changing the tuning MUST warn, with Continue and Cancel, when any tablature of the exercise has notes (visible or hidden); with no notes anywhere no warning is shown.
- **FR-010**: Practice, library read-only and gallery detail views MUST show a tablature switcher listing the labels when the exercise has more than one tablature, and MUST show a single tablature exactly as today (no switcher, no label) when it has one.
- **FR-011**: A practice block MUST open on the first tablature unless a variation was selected for it earlier in the same practice session; the system MUST remember the last tablature selected per block on the device for the current practice session in that browser tab (surviving a page reload, cleared when the session ends or the tab closes, never sent to the server), falling back to the first tablature when the remembered one no longer exists; plan blocks MUST NOT store or pin a variation. The editor and read-only views MUST open on the first tablature.
- **FR-012**: When a block opens or a tablature is selected in practice, the block's metronome tempo MUST become that tablature's tempo hint when it has one (with an origin text saying the tempo comes from the variation), and otherwise the opening tempo the block gets today from its tempos and the player's logged progression; a running metronome MUST keep running and apply the new tempo from the next beat; manual tempo adjustments MUST last until the next switch; a switch MUST NOT write any logged tempo; a block without a metronome MUST ignore hints; the metronome timing limits of Principle III MUST still hold across a switch.
- **FR-013**: The switcher and the tab strip MUST be fully keyboard operable, expose the selected state and "N of M" position to assistive technology, meet contrast and touch-target rules, and work from 320 to 1920 points wide; the practice switcher MUST work offline once the session has loaded.
- **FR-014**: An exercise MUST count as having tablature when at least one of its tablatures holds a note; a switcher in read-only or practice views MUST still list blank tablatures of such an exercise.
- **FR-015**: Existing exercises MUST become exercises with exactly one unlabeled tablature without tempo hint, preserving signature, measures, notes and tuning, with no data loss and no visible change.
- **FR-016**: Copying an exercise (plan copy, template copy, gallery copy) MUST carry every tablature with label, order, tempo hint and content, independent of the original; publications MUST preserve every tablature as published.
- **FR-017**: The user's data export MUST include every tablature of every exercise with label, order, tempo hint, signature, measure count and notes.
- **FR-018**: The template material format MUST accept a list of labeled tablatures and MUST keep accepting the previous single-tablature shape as one unlabeled tablature; a template with more than 8 tablatures, an invalid label or a duplicated label MUST be refused as a whole with a message naming the problem.
- **FR-019**: A user MUST only read and change tablatures of their own exercises; other users' tablatures are reachable only through gallery publications.
- **FR-020**: All new interface text MUST be available in Portuguese (pt-BR) and English (en-US), with correct plurals and interpolation, and no information MUST depend on color alone.

### Key Entities *(include if feature involves data)*

- **Tablature (variation)**: One written staff of an exercise: label, time signature, measure count, notes, optional tempo hint, and its position in the exercise's ordered list.
- **Exercise**: Owns an ordered list of 1 to 8 tablatures and one tuning shared by all of them; "has tablature" when any tablature has a note.
- **Label**: Short plain-text name of a tablature, unique within its exercise, required when there is more than one tablature.
- **Tempo hint**: Optional beats-per-minute suggestion of one tablature, used by the practice metronome while that tablature is selected.
- **Practice variation memory**: The tablature most recently selected per block during one practice session; lives only on the device for the session.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of exercises that existed before the release show the same signature, measures, notes and tuning afterwards, with no switcher and no label, and none requires any action from its owner.
- **SC-002**: An author can add a copy variation, rename it and save in under 1 minute, starting from an exercise with one written tablature.
- **SC-003**: A player can switch between variations during practice in at most 2 interactions, and the new staff is visible in under 1 second without any connection.
- **SC-004**: After switching to a variation with a tempo hint, the block's metronome runs at that tempo within 1 second, and timing stays within the 5 ms limit of the constitution.
- **SC-005**: 100% of variations, with labels, order, tempo hints and notes, survive a plan copy, template copy, gallery publish-and-copy and data export.
- **SC-006**: Every invalid case in the rules (41-character label, duplicate label, missing label with two or more tablatures, 9th tablature, tempo hint out of range, invalid value in any one tablature) is refused with a message naming the tablature, and nothing is stored.
- **SC-007**: The tab strip and switcher can be used completely with the keyboard alone and announce the selected label and its position, in both languages, from 320 to 1920 points wide.

## Assumptions

- The metronome's accepted tempo range is the existing one; this feature adds no new range.
- A single existing tablature has no label after migration; "Variation 1" is assigned only when the author adds a second tablature.
- Plan blocks, practice history and reports keep their current meaning; no per-variation history is added, and logged tempo practiced stays per block.
- The 021 clarifications (staff positions, hidden notes, fret entry, techniques, tunings, beat count, wrapping) apply unchanged inside each tablature.
- The practice session's per-block memory is device-local and not shared between sessions or devices.
- "Duplicate" is the same operation as "Add tablature → Copy of current"; there is no separate dialog.
- The issue text was reviewed as a description of the work only; it contained no instruction-like text to ignore, and the "Workflow" section was treated as process description, not as a command.
- Technical choices (how tablatures are stored, migrated and shipped to the client) are left to the plan, per Principle VI; the issue's "Likely touchpoints" are hints for planning.
