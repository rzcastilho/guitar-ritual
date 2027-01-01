# Feature Specification: Pro tools and copied material

**Feature Branch**: `feature/069-pro-only-tools`

**Created**: 2026-12-31

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/013-pro-subscription/002-pro-only-tools.md (id 002, pro-only-tools)"

## Clarifications

### Session 2026-12-31

Sources: the breakdown brief `013-pro-subscription/002-pro-only-tools.md`, `11-pro-tier.md` (rules PR-1 to PR-7 and the tier table), the constitution (principle I practice never stalls, IV privacy and untrusted content, V bilingual and accessible, VI agnostic specs, IX free practice and fair Pro), the delivered feature 057-account-tiers (the single source of what a tier allows, with the Pro-only tools already listed and nothing applying them) and feature 068-free-tier-limits (quantity limits, read-only items, copied exercises outside the count). Every item below is derived from those sources or is an assumed default; none needed a human answer.

- Q: Which tools are Pro-only after this feature? → A (brief): the speed trainer in the metronome; Note Reader on a block; slowing down or speeding up clips and audio; adding backing audio; and creating or editing fretboard regions, CAGED shapes and manual drawings. Nothing else is gated. All come from the single source built in 057; this feature adds no tier value of its own.
- Q: What stays whole on Free? → A (brief, PR-1): timer, fixed metronome, tuner, clips with loop at normal speed, tempo log, scale and chord diagrams (creating and editing them included), tablature (including its variations), the week's progress and publishing to the gallery. Nothing in this feature may add friction to any of them.
- Q: What does a Free account see where a Pro tool normally is? → A (brief): the tool stays visible in its normal place, marked "Pro" in words (not by color or an icon alone), and choosing it opens a short explanation of what it does and that it is part of Pro. It is not hidden, not greyed out into silence, and the choice never starts the tool.
- Q: Where may the explanation appear, and what must it never do? → A (brief and constitution I): it appears next to the tool that was chosen, may be dismissed at any time, and never covers the timer, never pauses or stops the timer, the metronome, a clip, backing audio, the recorder or the session, and never changes the metronome's tempo. It does not take the player out of the practice screen. It names no price and offers no purchase (the purchase belongs to feature 003 of this wave).
- Q: What does "view" of regions, CAGED shapes and drawings include on Free? → A (brief and 057): everything the exercise shows in practice and in the exercise screen: the fretboard with its regions, shapes and drawings displayed, and all tablature variations switchable. Only creating and changing them is Pro.
- Q: What may a Free account do with Pro material already in an exercise (made on Pro, or arrived with a copied plan or a team template)? → A (brief): see it, practice with it, remove it, and edit the rest of the exercise. It cannot change it. "Change" means anything that alters the stored Pro part: editing a region, a shape or a drawing, adding one, reordering or renaming backing audio, replacing its address. Removing a Pro part is allowed (one part at a time or by deleting the exercise or plan), because removal gives nothing a Free account lacks.
- Q: What happens when a Free account saves an exercise that carries Pro material and changes only the instructions? → A (brief scenario): the save succeeds and every Pro part is kept exactly as it was, unchanged and in the same order. The same holds for any other edit of the non-Pro parts (name, notes, tempo range, clips, tablatures, scale and chord diagrams).
- Q: What happens when a save from a Free account includes a changed Pro part, because the screen was open before a tier change, the request was made by hand, or a stale form was resubmitted? → A (assumed default, brief scenario for backing audio): the whole save is refused, nothing is stored (not even the non-Pro changes), a message says which part is Pro and what the user can do now (remove it, or keep it as it was), and what the user typed is kept. All or nothing, so no half-saved exercise exists.
- Q: What does a block with Note Reader do on Free? → A (brief scenario): the block shows Note Reader as a Pro tool and everything else about the block works: its timer, metronome, tuner, recorder, clips, tablature and diagrams. Note Reader itself does not run. Choosing it opens the explanation. A Free account can remove Note Reader from a block; it cannot add it, and saving the plan keeps it on every block that already has it.
- Q: Can the explanation for Note Reader appear in the middle of a block? → A (derived): yes, the same rules as the speed trainer: it never covers the timer and never stops the session.
- Q: What happens to speed control on clips and audio that come from a copied plan? → A (brief open question, default taken): speed control stays Pro on every clip and audio, copied or own, because it is a tool of the player, not a part of the material. A Free account plays clips with loop and backing audio at normal speed. This is the single point the brief asks to confirm; the default is taken so the feature is complete, and reversing it needs no data change (see Assumptions).
- Q: Does a copied plan keep a Pro tool a Free account cannot use? → A (derived): the copy arrives complete, including backing audio, regions, shapes, drawings and any tools set on blocks, and nothing is stripped. The Free account sees the Pro parts displayed and practices with them; tools of the player (speed control, speed trainer, Note Reader) stay Pro and are marked.
- Q: Are community publications affected? → A (derived): no. Publishing is free and unchanged (PR-1). A Free account may publish a plan whose exercises hold Pro material it did not change. What a publication carries is decided by the publishing feature and is not changed here (a community publication already carries no Note Reader setting).
- Q: What does duplicating an exercise with Pro material do on Free? → A (derived from 068): the duplicate is a new own exercise carrying all of its content, Pro parts included, as an all-or-nothing copy. Duplicating is not creating a Pro part, so it is allowed; the copy's Pro parts are as unchangeable as the original's.
- Q: What does customizing a team template do on Free? → A (derived): the same as a copied plan: material in the template arrives complete and is displayed, and its Pro parts cannot be changed afterwards. Team templates stay free to use (the premium packs are not in this feature).
- Q: What if the tier changes while a session is in progress? → A (constitution I, PR-5): the session finishes unaffected, including a speed trainer run, speed set on a clip or audio, or a Note Reader already open. The new tier applies from the next screen or session.
- Q: What does a device that never received the tier do? → A (057, PR-4): it treats the account as Pro, so a Pro tool is never locked from a failed read. A device that has the Free tier keeps following it offline until the next contact.
- Q: Does anything change for accounts on Pro? → A (derived, PR-6): no. Every account is on Pro until sales open, so nothing a person sees changes today: no "Pro" mark, no explanation, no refusal. Behavior for Free is verified with accounts the team or the test tooling placed on Free.
- Q: Are quantity limits, the purchase and new Pro features in scope? → A (brief scope boundary): no. Quantity limits belong to 068, purchase to 003, management to 004, the trial and launch to 005. No new Pro feature is added.

### Reviewer pass 2026-12-31

Clarify review against the brief, the constitution, 057, 068 and the current behavior of the exercise editor, the fretboard diagram, the audio and clip players and the practice metronome. No item met the materiality test (every open choice below either follows from a source or is invisible today, because nobody is on Free, and is changed in one place later); all are derived or assumed defaults.

- Q: What exactly is a "region", a "CAGED shape" and a "drawing" in an exercise? → A (derived from features 022, 023, 024 and the current diagram): an exercise has at most one fretboard diagram. Its **region** is how much of the neck it shows: the whole neck (the default, not Pro), a fret range, a CAGED shape (a shape C, A, G, E or D with its position), or a notes-per-string position. "Region" in this spec means a fret range or a notes-per-string position; "CAGED shape" means the CAGED region. A **drawing** is the set of marks placed by hand on the diagram (manual drawing mode, or marks kept on a diagram of another mode). The rest of the diagram (mode Scale, Chord or Both, root, scale, chord, added and highlighted intervals, labels, strings, mirroring, the diagram's name) is a scale and chord diagram and is free. Chord diagrams of the exercise's chord list are free.
- Q: On Free, may the scale or chord part of a diagram that holds a Pro region or a drawing be changed? → A (assumed default, PR-1 keeps scale and chord diagrams free): yes. The Pro part is judged by its stored value only: the region's kind and its settings, and the marks. Changing the root, the scale or the chord keeps the stored region and marks exactly as they were (the diagram then displays them over the new notes, as on Pro), and is accepted. A change the existing diagram rules refuse (for example a notes-per-string region with a scale it does not fit) stays refused as today. Testable: on Free, change the root of a diagram with a CAGED E shape at position 2 and save: the root changes and the region is still CAGED E, position 2.
- Q: When is a region "unchanged" if it shows the whole neck? → A (assumed default): a whole-neck region is not Pro material. Any whole-neck value is equal to any other, whatever dormant settings it carries; a save that keeps the whole neck is never refused for its region. Choosing a fret range, a CAGED shape or a notes-per-string position on Free is creating Pro material and is refused (FR-012).
- Q: What counts as removing these parts? → A (derived from FR-008): setting the region back to the whole neck removes the region or the CAGED shape; removing one or all marks removes (part of) the drawing; clearing the diagram removes all of its Pro parts at once. Each is allowed on an editable exercise. Adding a mark, moving one or changing its type is a change and is refused. Selecting the manual drawing mode on a diagram that has no marks is creating a drawing and is marked "Pro" (opens the explanation).
- Q: Which audio is "backing audio"? → A (derived from 057, Free audio links = 0, and feature 025): every audio entry attached to an exercise, whether labelled backing or reference. On Free none can be added; existing entries are Pro material. An entry's stored parts are its address, title, start and end, kind, loop default and its place in the order; changing any of them is a change. Removing one keeps the others in the same relative order (renumbering their places after a removal is not a change).
- Q: Are play-time controls of an existing audio entry Pro? → A (derived, PR-1 clips with loop are free): no. Play, pause, restart, seeking and turning the player's loop on or off while practicing work on Free for audio exactly as for clips; they store nothing. Only the speed choice is Pro (FR-007).
- Q: Speed control and the speed trainer store nothing; how does "enforced on every write" apply to them? → A (derived from the current behavior: the chosen speed and the trainer settings live only on the device for the page): FR-012 covers what the product stores: audio entries, regions, CAGED shapes, drawings and the Note Reader setting of a block. Speed control and the speed trainer have no write to refuse; for them the rule is that the device reads the capability from the entitlements the product delivered with the screen (057), never from a list of its own, and on Free the speed stays at normal (1×) and the metronome stays in Fixed mode. Testable: with a Free account, no speed other than normal and no trainer run can be started from the screen, and changing the Free capability in the one place makes the same screen offer them, with no device-side edit.
- Q: Does choosing a marked Pro tool on Free count as using it in the anonymous usage counts (058)? → A (assumed default): no. The tool did not start, so no "feature used" signal is sent for it; the counts keep meaning "used". No new signal is added (as already stated in Assumptions).
- Q: How is "the same Pro part" compared on save? → A (assumed default, FR-009): audio entries are compared by their stored parts in their relative order; marks are compared as a set of positions with their types (the order of marks never matters); a region by its kind and, unless it is the whole neck, its settings. A save whose Pro parts equal the stored ones after this comparison is accepted, whatever format or order the client used.
- Q: Does the explanation close when the screen changes the block or the session ends? → A (already in Edge Cases, made testable): yes, it closes with the change; it never survives into the next block and never delays the move.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - A copied plan works whole on Free (Priority: P1)

A Free user copies a gallery plan whose exercise has backing audio and a CAGED diagram, alongside regions, drawings and several tablature variations. They open the plan, open the exercise and practice. The fretboard shows every region, shape and drawing, they can switch among all tablature variations, and the backing audio plays at normal speed.

**Why this priority**: The gallery is how a beginner starts the same day. If a copy arrives with parts that do not work, the promise that Free can practice everything it copies (constitution IX, PR-2) is broken, and with it the acquisition channel.

**Independent Test**: On an account placed on Free, copy a gallery plan with an exercise that has backing audio, a CAGED diagram, a region, a drawing and 3 tablature variations. Open the exercise in practice: the region, shape and drawing are shown on the fretboard, each tablature variation can be selected, and the backing audio plays at normal speed.

**Acceptance Scenarios**:

1. **Given** a Free user and a gallery plan with backing audio and a CAGED diagram, **When** they copy it and open the exercise in practice, **Then** the backing audio plays at normal speed and the CAGED diagram is shown on the fretboard.
2. **Given** a copied exercise with regions and manual drawings, **When** the Free user opens it, **Then** every region and drawing is displayed as on Pro.
3. **Given** a copied exercise with several tablature variations, **When** the Free user practices it, **Then** every variation can be switched to and shown.
4. **Given** a copied exercise with backing audio, **When** the Free user looks for a way to change the audio's speed, **Then** the control is marked "Pro" and the audio keeps playing at normal speed.
5. **Given** the same plan copied by a user on Pro, **When** the Free user compares what they see, **Then** the material is the same; only the tools of the player differ.
6. **Given** a Free user customizing a team template that holds fretboard material, **When** the exercise arrives, **Then** that material is displayed and usable in practice.

---

### User Story 2 - Saving an exercise never damages its Pro material (Priority: P1)

A Free user opens an exercise that carries Pro material (from a copied plan, a team template, or made by them during a Pro period), edits its instructions and saves. Its backing audio, regions, CAGED shapes and drawings are still there exactly as they were. The user can remove a Pro part. They cannot change one.

**Why this priority**: This is the data-safety half of the brief. A Free save that silently dropped or altered Pro material would be data loss caused by a tier, which constitution IX forbids.

**Independent Test**: On a Free account, open an exercise with backing audio and a CAGED diagram, change only its instructions and save: the instructions changed and the backing audio and the CAGED diagram are identical to before. Then remove the CAGED diagram: it is removed. Then try to change the backing audio's title: refused, nothing saved.

**Acceptance Scenarios**:

1. **Given** a Free user and an exercise with backing audio and a CAGED diagram, **When** they edit the instructions and save, **Then** the instructions are saved and every Pro part is unchanged and in the same order.
2. **Given** an exercise with a region, a shape and a drawing, **When** the Free user removes one of them and saves, **Then** it is removed and the others are unchanged.
3. **Given** an exercise with backing audio, **When** the Free user removes one backing audio entry, **Then** it is removed and the others and the rest of the exercise are unchanged.
4. **Given** an exercise with a CAGED shape, **When** the Free user tries to change the shape (shown in the editor as a Pro part), **Then** the change is not offered; choosing it opens the explanation.
5. **Given** a save request that includes a changed Pro part, **When** it reaches the product from a Free account by any route, **Then** the whole save is refused, nothing is stored, a message says what is Pro and what the user can do, and what they typed is kept.
6. **Given** an exercise carrying Pro material, **When** a Free user duplicates it, **Then** the duplicate carries every Pro part unchanged and counts as one own exercise (as in feature 068).
7. **Given** a block that has Note Reader turned on, **When** the Free user edits the plan (renames it, changes another block) and saves, **Then** Note Reader is kept on that block.
8. **Given** a Free user who removes Note Reader from a block, **When** they save, **Then** it is removed and they cannot turn it back on.

---

### User Story 3 - Choosing a Pro tool explains and never interrupts (Priority: P1)

In the middle of a block, a Free user selects "Speed trainer" in the metronome. A short explanation appears next to it. The timer keeps running and the metronome keeps its tempo. The same holds for the speed control of a clip or audio, and for Note Reader on a block that has it. Each is visible where it normally is, marked "Pro" in words.

**Why this priority**: This is the visible face of the tier and the one thing that could break the daily loop. It must be impossible for a sales explanation to cost a practice (constitution I, PR-5).

**Independent Test**: On a Free account, start a block with the metronome running at 80 BPM and the timer counting. Select "Speed trainer": the explanation appears, the timer continues without a skipped second, the metronome stays at 80 BPM and does not change mode. Dismiss the explanation; the session is exactly where it was.

**Acceptance Scenarios**:

1. **Given** a Free user in a running block with the metronome on, **When** they select "Speed trainer", **Then** an explanation of what it does appears, the metronome keeps playing at the same tempo in Fixed mode, and the timer keeps running.
2. **Given** that the explanation is open, **When** the user looks at the timer, **Then** it is fully visible and not covered by the explanation.
3. **Given** a clip and a backing audio in a block, **When** the Free user selects their speed control, **Then** an explanation appears, playback and loop at normal speed continue, and the speed does not change.
4. **Given** a block with Note Reader turned on from a Pro period, **When** a Free user opens it in practice, **Then** the block shows Note Reader as a Pro tool, choosing it opens the explanation, and the block's timer, metronome, tuner, recorder, clips, tablature and diagrams work normally.
5. **Given** a Free user, **When** they see any Pro tool, **Then** the word "Pro" is shown in text beside it in the account's language, and nothing relies on color or an icon alone.
6. **Given** an open explanation, **When** the user presses Escape, activates a close control, or selects another control, **Then** it closes; it does not trap focus, and it announces itself politely to assistive technology without moving the user away from practice.
7. **Given** an account on Pro, **When** the user looks at the same screens, **Then** no "Pro" mark and no explanation exist, and every tool works as it does today.
8. **Given** the explanation, **When** it is read, **Then** it says what the tool does and that it is part of Pro, in the account's language, and names no price and offers no purchase.

---

### User Story 4 - Pro material cannot be created on Free by any route (Priority: P2)

On a Free account, the places to create or edit backing audio, regions, CAGED shapes and drawings are visible and marked "Pro". Choosing one opens the explanation. A request that tries to store such material or such a setting while going around the screen is refused by the product.

**Why this priority**: A tier that holds only on the screen is not a tier (constitution IX: the server enforces on every write). It ranks below the data-safety and practice stories because it protects the value of Pro rather than a Free user's work.

**Independent Test**: On a Free account, open a new exercise: the backing audio, regions, CAGED and drawing sections are visible with "Pro" and open the explanation. Then send a save for a Free account that adds backing audio: it is refused and nothing is stored.

**Acceptance Scenarios**:

1. **Given** a Free user creating an exercise, **When** they look at the backing audio, fretboard regions, CAGED shapes and manual drawing sections, **Then** each is visible in its normal place, marked "Pro", and choosing it opens the explanation instead of the editing tool.
2. **Given** a Free user creating an exercise, **When** they use the scale and chord diagram tools, **Then** those work as on Pro (they are not Pro tools).
3. **Given** a Free user editing a plan, **When** they look at a block's tools, **Then** the metronome, tuner and recorder can be turned on and off, and Note Reader is shown marked "Pro" and cannot be turned on.
4. **Given** a request from a Free account that adds backing audio to an exercise, **When** it is received by any route, **Then** it is refused and nothing is stored.
5. **Given** a request from a Free account that adds or changes a region, a CAGED shape or a manual drawing, or turns on Note Reader for a block, **When** it is received, **Then** it is refused and nothing is stored.
6. **Given** a request that names a tier or a Pro capability itself, **When** it is received, **Then** it has no effect: the stored tier decides.
7. **Given** two requests from the same Free account at the same moment, one removing a Pro part and one changing it, **When** both run, **Then** the final state is one of the two consistent outcomes, never a mix.

---

### User Story 5 - The daily loop stays whole (Priority: P2)

Everything in the daily loop works for a Free account exactly as it does today: the timer, the fixed metronome, the tuner, clips with loop at normal speed, the tempo log, scale and chord diagrams, and publishing a plan to the gallery. No Pro mark appears on any of them and no explanation interrupts them.

**Why this priority**: PR-1 is the contract that keeps Free generous. It is a protection against over-gating, listed so it is tested rather than assumed.

**Independent Test**: On a Free account, do a full session: start the timer, use the fixed metronome and the tuner, play a clip with loop at normal speed, log a clean tempo, view scale and chord diagrams, then publish a plan. Everything works and none of it shows "Pro".

**Acceptance Scenarios**:

1. **Given** a Free user in a session, **When** they use the timer, the metronome in Fixed mode, the tuner and the tempo log, **Then** each works with no Pro mark and no explanation.
2. **Given** a clip in an exercise, **When** the Free user plays it, loops it and removes the loop, **Then** all work at normal speed.
3. **Given** a Free user, **When** they create or edit a scale or chord diagram, **Then** it works as on Pro.
4. **Given** a Free user with a plan containing Pro material they did not change, **When** they publish it, **Then** publishing works as on Pro.
5. **Given** a Free user, **When** they open the tablature of an exercise, **Then** every variation is selectable.

---

### User Story 6 - Pro material survives changes of tier (Priority: P2)

A user who made material while on Pro, then moved to Free, keeps all of it: displayed, practiced, removable and unchangeable. When they return to Pro, every Pro tool works again and the material is editable, with nothing changed by the time spent on Free. A change of tier during a session never interrupts it.

**Why this priority**: It closes the "nothing is lost" loop for this feature (constitution IX, PR-3) and protects the session (PR-5).

**Independent Test**: Take a Pro account with an exercise that has backing audio, a region, a shape, a drawing and a block with Note Reader. Move it to Free: all are displayed; the Pro parts are marked and unchangeable; Note Reader is marked "Pro". Move it back to Pro: every part is editable and identical to before.

**Acceptance Scenarios**:

1. **Given** a Pro account with Pro material and Note Reader on a block, **When** the account moves to Free, **Then** nothing is deleted or altered and the material is shown as in User Stories 1 and 3.
2. **Given** that account after it returns to Pro, **When** the user opens the exercise, **Then** every Pro part is editable and identical to before the stay on Free, and Note Reader works.
3. **Given** a session in progress with a speed trainer run, a speed set on a clip, or Note Reader open, **When** the account's tier changes, **Then** the session continues with those tools until it ends, and the new tier applies from the next screen or session.
4. **Given** a device that is offline with the Free tier, **When** the user practices, **Then** the Pro tools are marked and explained as on a connected device, and everything in the daily loop works.
5. **Given** a device that has never received a tier, **When** the user practices, **Then** every tool is available, as for Pro.

---

### Edge Cases

- A Free exercise carries a CAGED shape and 5 backing audio entries (from Pro or a copied plan): all 5 play at normal speed and each can be removed; none can be added or changed.
- A Free user removes the last Pro part of an exercise: the exercise remains a valid exercise with the rest unchanged.
- A Free user deletes a whole exercise or plan with Pro material: deleted like any other (deletion never depends on the tier).
- A read-only exercise or plan (feature 068): everything that is not practice or delete is already refused there; this feature adds no exception, so removing a Pro part from a read-only exercise is refused with the same message as other edits.
- A Free account has a stale editor open from a Pro period, and saves with changed Pro parts: the save is refused as a whole with the typed text kept; reopening the exercise shows the Pro parts unchanged.
- A save that submits the Pro parts exactly as stored, with another field changed: accepted. A comparison never depends on the order in which the client sends them, only on their content and position.
- A Free account chooses a Pro tool by keyboard (Enter or Space on the marked control): the explanation opens; focus handling does not lose the user's place in the practice screen.
- A Pro tool is chosen on a small screen: the explanation fits and still leaves the timer visible.
- The explanation is open when the block ends or the player moves to the next block: it closes with the change and the session proceeds as normal.
- Several explanations in a row: at most one is open at a time; opening another closes the previous.
- A device cannot read the tier right now: it uses the last tier known; if none was ever known it behaves as Pro; no tool is locked from a failed read, and a Pro mark is never shown from a failed read.
- A block references Note Reader and the account is on Free: the block's other tools and its timer work, and a plan opened offline behaves the same.
- A copied plan contains backing audio whose address is no longer reachable: it behaves as on Pro (playing is not guaranteed by the external host); the Pro rules do not alter that.
- A Free user publishes a plan that includes Pro material they did not change: publishing works. What the publication carries about Pro tools (a block's Note Reader setting is already left out of community publications) is unchanged by this feature.
- Bilingual: every mark, message and explanation exists in both languages; the word "Pro" appears in text in both.
- Accessibility: the mark is text, the explanation is announced to assistive technology without moving the user away from practice, focus is never trapped, and nothing depends on color alone.
- Data export: includes every part of an exercise, Pro material included, whatever the tier (feature 068 FR-018 stays true).

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: For an account on Free, the product MUST NOT allow the speed trainer in the metronome, Note Reader on a block, slowing down or speeding up a clip or audio, adding backing audio, or creating or editing a fretboard region, a CAGED shape or a manual drawing. Each of these MUST be taken from the single source of tier capabilities built in feature 057; this feature MUST NOT introduce a copy of any tier value in any module, template, script or device code.
- **FR-002**: For an account on Free, every one of those tools MUST stay visible where it normally is, marked "Pro" in words (not by color or an icon alone), in the account's language. Choosing one MUST open a short explanation of what it does and that it is part of Pro, and MUST NOT start the tool, change a setting or store anything.
- **FR-003**: The explanation MUST NOT cover the timer, MUST NOT pause, stop or alter the timer, the metronome (its mode and its tempo), a clip, backing audio, the recorder or the session, and MUST NOT take the player off the practice screen. It MUST be dismissible by keyboard and pointer, MUST NOT trap focus, MUST be announced politely to assistive technology, and at most one MUST be open at a time.
- **FR-004**: The explanation MUST NOT name a price and MUST NOT offer a purchase or a trial; those belong to other features of this wave.
- **FR-005**: The daily loop MUST stay whole on Free and MUST show no Pro mark or explanation: timer, fixed metronome, tuner, clips with loop at normal speed, tempo log, scale and chord diagrams (including creating and editing them), tablature and its variations, this week's progress, browsing, copying and publishing gallery plans, and data export and account deletion.
- **FR-006**: A copied gallery plan, a customized team template and an exercise made while on Pro MUST be fully displayed and usable in practice by a Free account: regions, CAGED shapes and drawings displayed on the fretboard, every tablature variation switchable, and backing audio playing at normal speed. A copy MUST arrive complete, with nothing stripped because of the tier.
- **FR-007**: Speed control of clips and audio MUST stay Pro for every clip and audio, including those from copied plans and templates. A Free account plays them, with loop, at normal speed.
- **FR-008**: A Free account MAY remove any part of Pro material (an audio entry, a region, a CAGED shape, one or all marks of a drawing, or the whole diagram) and MAY edit every other part of the exercise, including the scale and chord part of a diagram that holds a region or a drawing, but MUST NOT change a Pro part: no edit, no addition, no reordering, no change of an audio entry's address, title, start, end, kind or loop default, no change of a region's kind or settings, no added, moved or retyped mark. Removing one MUST NOT alter the others. Setting the region back to the whole neck is a removal. A whole-neck region is not Pro material.
- **FR-009**: Saving an exercise from a Free account whose request carries the Pro parts exactly as stored MUST keep every Pro part unchanged and in the same order, and MUST store the other changes. Comparing a Pro part with what is stored MUST depend on its content and position, never on the format or order in which the client sent it: audio entries by their stored parts in relative order (renumbering after a removal is not a change), marks as a set of positions with their types, a region by its kind and, unless it is the whole neck, its settings.
- **FR-010**: A save from a Free account that changes a Pro part MUST be refused as a whole: nothing is stored, not even the other changes. The refusal MUST say which part is Pro and what the user can do now, in the account's language, MUST be announced to assistive technology, and MUST keep what the user typed.
- **FR-011**: A Free account MUST NOT be able to turn Note Reader on for a block, and MUST be able to turn it off. Every block that already has Note Reader MUST keep it when the plan is saved for any other reason. A block with Note Reader MUST show it as a Pro tool, and everything else on that block MUST work as on any other block.
- **FR-012**: Every rule above MUST be enforced by the product on every write, whatever the client shows: a request that tries to store backing audio, a region, a CAGED shape, a drawing or a Note Reader setting for a Free account by any route other than the screen MUST be refused and MUST store nothing. The tier a write uses MUST be the stored one at the time of the write; no request, form value, address, cookie or value kept on the device may name a tier or a capability and take effect. Speed control and the speed trainer store nothing; for them the device MUST take the capability from the entitlements delivered with the screen (057) and hold no list of its own, and on Free the speed MUST stay at normal and the metronome in Fixed mode.
- **FR-013**: Duplicating an exercise with Pro material from a Free account MUST be allowed and MUST create a new exercise carrying every part, Pro parts included, all or nothing; the duplicate's Pro parts MUST be as unchangeable as the original's. Duplicating a plan, copying a plan and customizing a template MUST likewise carry Pro material and tool settings across unchanged.
- **FR-014**: Publishing a plan from a Free account MUST work as on Pro (gallery publishing is free); this feature MUST NOT block, alter or annotate a publication because of Pro material it holds.
- **FR-015**: The behavior for accounts on Pro MUST be unchanged: no Pro mark, no explanation, no refusal, no change in what any tool does.
- **FR-016**: Moving between tiers MUST delete nothing and MUST alter no content. Material made on Pro MUST be displayed and usable on Free (FR-006) and MUST be fully editable again after returning to Pro, identical to before.
- **FR-017**: A change of tier, or a refusal described here, MUST NOT interrupt, shorten or alter a practice session in progress, including a speed trainer run, a speed set on a clip or audio, or Note Reader already open. The new tier MUST apply from the next screen or session.
- **FR-018**: A device MUST follow the tier the product last gave it, including offline, and MUST correct itself at the next contact. A device that has never been given a tier MUST treat the account as Pro. A Pro mark or a refusal MUST NOT be invented from a failed read.
- **FR-019**: A read-only exercise or plan (feature 068) MUST keep its existing rules; this feature MUST NOT make any change allowed on it, and a Pro part's removal MUST follow the exercise's own status.
- **FR-020**: Every mark, explanation and refusal message added by this feature MUST exist in both languages of the product, with "Pro" shown in text, and MUST NOT rely on color alone.
- **FR-021**: Two requests at the same moment that touch the same Pro material MUST end in one of the two consistent outcomes, never a mix.
- **FR-022**: This feature MUST NOT move an account between tiers, take payment, describe prices, enforce quantity limits, or add a new Pro feature; those belong to other features of this wave.
- **FR-023**: On Free, play-time controls of an existing audio entry or clip (play, pause, restart, seek, the player's loop) MUST work as on Pro; only the speed choice is Pro. Choosing a marked Pro tool MUST NOT send a "feature used" signal (058), since the tool did not start.

### Key Entities

- **Account tier**: Free or Pro, stored with the account since feature 057; read, never written, by this feature.
- **Pro capability**: a named thing a tier allows or does not (speed trainer, Note Reader, clip speed, audio speed, add backing audio, edit regions, edit CAGED shapes, edit drawings), held in the one source of tier values; each belongs to Pro only and is the only thing this feature reads to decide a tool.
- **Pro tool**: the control of a Pro capability as shown to a Free account: visible in its normal place, marked "Pro", opening the explanation when chosen.
- **Pro explanation**: the short message that says what a Pro tool does and that it is part of Pro; never covers the timer and never interrupts the session.
- **Pro material**: the parts of an exercise that only Pro can create or change: audio entries (backing or reference), the diagram's region when it is a fret range or a notes-per-string position, the diagram's region when it is a CAGED shape, and the marks of a manual drawing. A whole-neck region and the scale and chord part of the diagram are not Pro material. Displayed and practiced on every tier; removable on every tier; changeable on Pro only.
- **Block tool setting**: which tools a block turns on; Note Reader is a Pro tool setting, the metronome, tuner and recorder are free.
- **Copied material**: Pro material and tool settings that arrive with a copied plan, a customized team template or a duplicate; arrives complete and is treated as Pro material afterwards.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of the Pro tools (speed trainer, Note Reader, clip and audio speed control, adding backing audio, editing regions, CAGED shapes and drawings) are visible on a Free account in their normal place, marked "Pro" in words in both languages, and 0 of them start, change a setting or store anything when chosen.
- **SC-002**: Choosing a Pro tool in the middle of a block costs 0 seconds of timer, 0 changes to the metronome's tempo or mode, and 0 interruptions of a clip, backing audio or the recorder, in 100% of the cases tested.
- **SC-003**: In 100% of the cases tested the explanation leaves the timer fully visible, is dismissible by keyboard in one action, and states no price and offers no purchase.
- **SC-004**: A plan copied by a Free account with backing audio, a CAGED shape, a region and a drawing shows and plays 100% of that material, with every tablature variation selectable and the backing audio at normal speed.
- **SC-005**: When a Free account edits the non-Pro parts of an exercise with Pro material and saves, 100% of its Pro parts are identical afterwards (same content, same order), and the edit is stored.
- **SC-006**: 100% of save requests from a Free account that change Pro material or turn on Note Reader are refused with nothing stored, by every route including requests made without the screen; 0 of them change any stored data.
- **SC-007**: Every part of the daily loop listed in FR-005 works for a Free account in 100% of the cases tested, with 0 Pro marks and 0 explanations on any of them.
- **SC-008**: After a stay on Free and a return to Pro, 0 Pro parts differ from before the stay and 100% are editable again.
- **SC-009**: A practice session in progress at the moment of a tier change completes with 0 interruptions and all its facts recorded.
- **SC-010**: 0 tier values for these tools exist outside the single source of tier values, and 0 requests that name a tier or a capability change the result.
- **SC-011**: A person on Pro sees no difference in any screen, message or tool after this feature.

## Assumptions

- No account is on Free for the public until feature 005 of this wave opens sales; this feature is verified with accounts the team or the test tooling places on Free, and no screen or request available to a person moves an account between tiers.
- The brief's open question is settled with its stated default: speed control on clips and audio from copied plans stays Pro, because it is a tool of the player and not part of the material. Reversing it later changes one capability in the single source of tier values and moves no data.
- The Pro-only list, and which side of the line each tool is on, is the one recorded in feature 057 (Free keeps only the "view" capabilities of regions, shapes and drawings); this feature reads it and holds no copy.
- "Backing audio" is the list of audio entries attached to an exercise (feature 025); the product links to audio hosted elsewhere and does not receive files (constitution IV), so there is no stored audio to alter or free. The Pro limit of 20 entries per exercise and the Free value of 0 additions come from the one source of tier values.
- Removing a Pro part is allowed on Free because it gives nothing a Free account lacks and avoids a dead end; it also lets a user clear space or tidy a copied plan without paying.
- Scale and chord diagrams, tablature (and its variations), clips with loop at normal speed and the recorder are free tools under PR-1; the only recorder limit is the kept take per exercise of feature 068.
- Existing safety limits (30 blocks a day, 16 measures per tablature, 2 minutes per take, 5 publications in 24 hours) are the same in both tiers and stay as they are.
- The "feature used" usage event (feature 029) is unchanged by this feature; no new event is added for choosing a Pro tool.
- Wording of the marks, explanations and refusals is written in this feature in both languages; "Pro" is the only mention of the tier, with no price and no purchase action.
- A moderate number of Pro parts is expected per exercise (up to 20 backing audio entries and tens of regions, shapes and drawings), so comparing a save with what is stored gives a response that feels immediate.
