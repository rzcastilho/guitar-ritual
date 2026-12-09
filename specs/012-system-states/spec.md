# Feature Specification: Loading, Saving and Offline States

**Feature Branch**: `feature/012-system-states`

**Created**: 2026-12-08

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/008-design-system/003-system-states.md (id 003, system-states)."

## Clarifications

### Session 2026-12-08

Sources: constitution (C), breakdown prompt (B), design system `docs/system-design/04-patterns.md` §3.1–3.2 (P), `02-components.md` §8 (N), existing product behavior (E). Items marked *default* were not settled by a source and take the conventional choice.

- Q: Which surfaces get the skeleton, and when does a load count as "loading"? → A: The skeleton applies wherever the screen is displayed before its content is available: the plan board and the practice session (both fetch their content after the screen appears) and the exercise list whenever its rows are fetched after the screen is shown (search or category change, reconnect). Content already present in the first paint has finished loading and shows no skeleton. *(B, E; default for the boundary)*
- Q: Exact skeleton shape? → A: List rows use the real row's padding, border and radius, containing a 12-point circle and two bars 14 and 10 high (extra-small radius) whose widths vary between rows; a card (practice session) uses an 18-high heading bar, one text bar and field-height blocks 44 high (medium radius). Shapes use the raised/selected surface tokens. No shimmer. *(P §3.1)*
- Q: Skeleton delay? → A: 300 ms, as a single named value that can be tuned later without behavior change. The breakdown flags it as an untested proposal; that is not a blocker. *(B, P)*
- Q: When is a load "failed"? → A: When the server replies with a failure, or when no reply arrives within 10 seconds. A failed exercise-list query shows the failure state in place of the list, not an error page. *(default — 10 s is a conventional upper bound; E for reply-based failure)*
- Q: Load-failure layout? → A: In place of the content: a short sentence in weight 600 naming what failed (e.g. "Couldn't load your exercises."), a sentence in secondary text saying what to do, and a secondary "Try again" button. Pressing it restarts the load (the skeleton rules apply again). *(P §3.1)*
- Q: Where exactly is the plan's save indicator? → A: One indicator for the plan, in a fixed place in the plan's header line (stable position, stable id). Which blocks are affected is shown on the blocks themselves through the pending form (dashed border + "not saved yet"). *(default — a single stable location avoids indicators jumping between blocks; the plan is "the saved thing")*
- Q: Where are the other indicators? → A: Exercise editor: next to its Save button (the editor saves on an explicit Save, not automatically — E). Tempo log: next to the tempo log control in the practice session. *(B, E)*
- Q: Indicator appearance? → A: One 14-point line. Saving: 14-point ring spinner + "Saving…" in secondary text. Saved: check icon + "Saved" in success text, removed after exactly 3 seconds. Not saved: warning icon + "Not saved. Your changes are still on screen." in danger text + outline danger "Try again" button; stays until a save succeeds. Saving/Saved are announced politely; Not saved is announced immediately. Under reduced motion the spinner does not rotate (static ring). *(P §3.1, 4.4; C-V)*
- Q: Does a lost connection show the "Not saved" indicator? → A: No. "Not saved" is for a save attempt that fails while the browser is online (server error, refusal, or no reply). While offline, changes that the product already queues (plan changes, practice facts) take the pending form and are counted in the banner; when the connection returns they are resent automatically and the indicator goes Saving… → Saved. The exercise editor, which does not queue offline (E), shows the Not saved state when Save is pressed offline, keeping every field as typed. *(P §3.2 "dashed means not on the server yet"; FR-015; default for the split)*
- Q: What does "Try again" do in the indicator? → A: Resends the unsaved content immediately (skipping any automatic back-off), using the latest content on screen, including text typed after the failure. *(default)*
- Q: When is the offline banner shown? → A: Using the existing offline detection unchanged (browser reports offline; or live connection lost while the browser reports offline). It appears and disappears within 1 second of that state changing; no debounce; no close button. Announced politely when it appears. *(E, FR-015, P §3.2)*
- Q: Banner text per screen? → A: "You're offline." in weight 600, followed by: in the practice session — "Timer and metronome keep working. Videos come back with the connection."; on the plan — "Your plan changes are kept on this screen and saved when the connection returns."; on every other screen — "What's on screen stays available. Saving and videos come back with the connection." Only tools that exist in the product are named (tablature, fretboard and audio from P §3.2 are not built yet and are not named). *(B for session; default for the others)*
- Q: Banner appearance? → A: Directly below the top bar, full container width, surface background, neutral-emphasis border, medium radius, padding 12 × 16, text 14, offline icon on the left; neutral, not error-colored. *(P §3.2)*
- Q: What does the waiting-to-sync tag count? → A: The number of items on this device not yet confirmed by the server: pending practice facts in the device queue (each block completed, tempo logged, session completed or day state counts as one) plus, on the plan screen, queued plan changes. Outline pill on the banner's right, "1 entry waiting to sync" / "N entries waiting to sync" with catalog plurals; hidden at zero. *(B, P §3.2, N "Tag"; default for what counts)*
- Q: Which items take the pending form? → A: Every on-screen item whose change is not on the server yet: tempo log tokens and plan blocks/days with queued changes (replacing the current plan "unsaved" marker's look). Pending form = normal shape + 2-point dashed neutral-emphasis border + "not saved yet" appended to its metadata line. Facts with no on-screen item of their own are only counted in the tag. Dashed borders are used for nothing else. *(P §3.2, 4.5)*
- Q: Pending entries after reloading while still offline? → A: Practice facts are stored on the device, so their items still show the pending form after reload (E). Plan changes queued in memory follow existing behavior, unchanged by this feature (FR-015). *(E)*
- Q: Video that cannot play — reasons? → A: Fixed set chosen from the failure: offline → "You're offline. It will play when the connection returns."; removed or private video → "The video was removed or made private."; embedding disabled by the owner → "The owner doesn't allow it to play on other sites."; any other load failure → "It didn't load." and the existing retry stays available. All show the 16:9 area on the media background, an icon, "This video can't be played here." in weight 600, the reason in secondary text, and an "Open on YouTube" link to the clip's address. *(P §3.2, E for the failure kinds; default for the wording)*
- Q: Audio that does not play (P §3.2)? → A: Out of scope: no audio rows exist in the product yet. *(E)*
- Q: Where does the "Saved" text in the editor's existing "Saved. View exercises" confirmation go? → A: The indicator replaces the saved/failed text feedback; the existing link to view exercises after a save stays as it is today. *(N, E; default)*

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Know whether my work is saved (Priority: P1)

A guitarist edits the weekly plan, an exercise or a tempo log entry. Next to the thing being saved, a one-line indicator tells them what is happening: "Saving…" with a small spinner, then "Saved" with a check for 3 seconds. If the save fails, the indicator reads "Not saved. Your changes are still on screen." with a "Try again" button, stays until a save succeeds and is announced to assistive technology immediately. Nothing typed is ever discarded on a failed save.

**Why this priority**: losing work silently is the worst failure for a guitarist; trust in the product depends on always knowing the work is safe.

**Independent Test**: edit a plan block while the save is made to fail; verify the block keeps the typed text, the indicator shows the not-saved message with "Try again", and pressing it after the failure clears re-saves and shows "Saved".

**Acceptance Scenarios**:

1. **Given** a plan block is edited while online, **When** the automatic save starts, **Then** "Saving…" with a spinner appears in the plan's save indicator (plan header line), and on success "Saved" with a check replaces it and disappears after exactly 3 seconds.
2. **Given** the plan's save fails while online (server error, refusal or no reply), **When** the indicator updates, **Then** the edited block stays exactly as typed and shows the pending form (dashed border, "not saved yet"), the indicator reads "Not saved. Your changes are still on screen." with a "Try again" button, and the message is announced immediately.
3. **Given** the indicator shows "Not saved", **When** the user presses "Try again" and the save succeeds, **Then** the indicator changes to "Saved" and then clears after 3 seconds.
4. **Given** the indicator shows "Not saved", **When** 3 seconds or more pass without a successful save, **Then** the indicator is still shown.
5. **Given** "Saving…" or "Saved" appears, **Then** it is announced politely, without interrupting the user.
6. **Given** the exercise editor is offline, **When** the user presses Save, **Then** every field stays as typed and the indicator next to Save shows "Not saved. Your changes are still on screen." with "Try again".
7. **Given** the user is offline, **When** a plan block is edited, **Then** the block takes the pending form and is counted in the banner tag, the indicator does not show "Not saved", and on reconnect the change is resent automatically, the indicator shows "Saving…" then "Saved".

---

### User Story 2 - Keep practicing when the connection drops (Priority: P1)

When the connection drops, a neutral banner appears right below the top bar: "You're offline." plus what keeps working (in the session: timer and metronome) and what comes back later (videos). A tag on the right counts entries waiting to sync and disappears at zero. The banner leaves on its own when the connection returns. Anything changed offline keeps its shape but with a dashed border and "not saved yet" in its metadata.

**Why this priority**: practice must never stall; the guitarist needs to know what still works and that their facts are safe on the device.

**Independent Test**: go offline during a session, log a clean tempo, and verify the banner, the waiting-entries tag and the pending token; reconnect and verify all three clear.

**Acceptance Scenarios**:

1. **Given** the user is online, **When** the connection drops, **Then** a neutral banner "You're offline." appears directly below the top bar naming what keeps working and what returns later.
2. **Given** the user is offline in a session, **When** a clean tempo is logged, **Then** its token shows a dashed border and "not saved yet", and the banner tag reads "1 entry waiting to sync".
3. **Given** entries are waiting, **When** the connection returns and they sync, **Then** the dashed border, "not saved yet" and the tag disappear, and the banner leaves without user action.
4. **Given** the waiting count is zero, **Then** the tag is not shown.
5. **Given** the user is offline, **When** the session screen is open, **Then** the banner names the timer and the metronome as still working and videos as returning later.
6. **Given** the user is offline on the plan, **Then** the banner says plan changes are kept and saved when the connection returns; on any other screen it says what's on screen stays available and saving and videos come back with the connection.
7. **Given** two practice facts are pending, **Then** the tag reads "2 entries waiting to sync".

---

### User Story 3 - See placeholders while content loads and clear errors when it fails (Priority: P2)

While a list or card loads (exercise list, plan, practice session), its place is held by a skeleton with the real content's outer shape: rows with the same padding, border and radius, a small circle and two bars. The skeleton appears only after 300 ms so fast loads do not flash, has no shimmer, is marked busy with a name such as "Loading exercises", and is hidden from assistive technology. When loading fails, the area shows a short sentence naming what failed, what to do, and a "Try again" button — never an empty area.

**Why this priority**: prevents blank screens and layout jumps, but the guitarist's data is not at risk.

**Independent Test**: delay the exercise list load beyond 300 ms and verify the skeleton, then make it fail and verify the error sentence and "Try again".

**Acceptance Scenarios**:

1. **Given** a list is loading, **When** 300 ms have not yet passed, **Then** no skeleton is shown; **When** loading exceeds 300 ms, **Then** the skeleton appears with the content's outer shape and no shimmer.
2. **Given** a skeleton is shown, **Then** its region is marked busy with an accessible name such as "Loading exercises" while the skeleton shapes themselves are hidden from assistive technology.
3. **Given** loading fails, **Then** the area shows a sentence naming what failed and what to do, plus a "Try again" button, and is never empty.
4. **Given** the user presses "Try again" and loading succeeds, **Then** the real content replaces the message.
5. **Given** a load gets no reply within 10 seconds, **Then** it is treated as failed and the failure state is shown.
6. **Given** a screen's content is already present in its first paint, **Then** no skeleton is shown.

---

### User Story 4 - Video that cannot play (Priority: P3)

A video that cannot play keeps its 16:9 area and shows "This video can't be played here.", the likely reason and an "Open on YouTube" action.

**Why this priority**: videos are peripheral to practice; the rest of the session keeps working.

**Independent Test**: open an exercise whose video cannot be played; verify the area keeps its size, the message, a reason and the link.

**Acceptance Scenarios**:

1. **Given** a video cannot play, **Then** its 16:9 area is kept and shows "This video can't be played here.", the likely reason and "Open on YouTube".
2. **Given** the user is offline, **Then** the likely reason names the lost connection.
3. **Given** the video was removed or made private, or its owner disabled playing on other sites, **Then** the reason names that cause; for any other load failure the reason is "It didn't load." and the existing retry remains available.
4. **Given** the "Open on YouTube" link is activated, **Then** it opens the clip's address on YouTube.

---

### Edge Cases

- A load finishes between 0 and 300 ms: no skeleton ever flashes.
- A save fails, then the user keeps typing: the new text is kept and saved on the next attempt.
- Several saves in flight: the indicator shows the state of the latest one; a failure is not hidden by a later "Saved" of an older save.
- The connection flaps rapidly: the banner and tag follow the real state without duplicating entries.
- Entries are queued offline then the page is reloaded still offline: pending entries keep their dashed form.
- Reduced-motion preference: the spinner and any transitions are static or minimal.
- Text length in Portuguese: banner and indicators remain legible from 320 to 1920 points wide.
- The "Saved" state is replaced by "Saving…" again before 3 seconds: the 3-second timer restarts afterwards.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Exercise list, plan and practice session MUST show a skeleton with the real content's outer shape while their content is fetched after the screen is shown (plan board, practice session, exercise-list refetches on search/category change or reconnect). List rows: the real row's padding, border and radius with a 12-point circle and two bars (14 and 10 high) of varying width; cards: an 18-high heading bar, a text bar and 44-high field blocks. Content present in the first paint shows no skeleton.
- **FR-002**: The skeleton MUST appear only after 300 ms of loading (one tunable value), MUST have no shimmer, MUST be marked busy with a descriptive name (e.g. "Loading exercises") and its shapes MUST be hidden from assistive technology.
- **FR-003**: A load fails when the server replies with a failure or no reply arrives within 10 seconds. The area MUST then show a weight-600 sentence naming what failed, a secondary sentence saying what to do, and a secondary "Try again" button that restarts the load; it MUST NOT be empty, and an exercise-list failure MUST show in place of the list, not as an error page.
- **FR-004**: The plan's automatic saving, the exercise editor and the tempo log MUST each show a one-line save indicator: for the plan, a single indicator in a fixed place in the plan header line; for the exercise editor, next to its Save button; for the tempo log, next to the tempo log control in the session.
- **FR-005**: The indicator MUST show "Saving…" with a 14-point ring spinner while saving, "Saved" with a check for exactly 3 seconds on success (the timer restarts if a new save starts), and "Not saved. Your changes are still on screen." with a warning icon and an outline "Try again" button when a save attempt fails while the browser is online, or when the exercise editor's Save is pressed offline. A connection loss alone MUST NOT show "Not saved" for changes that are queued (plan, practice facts); those take the pending form (FR-011) and are resent automatically on reconnect. "Try again" MUST resend immediately using the latest content on screen.
- **FR-006**: The not-saved state MUST persist until a save succeeds and MUST be announced immediately; "Saving…" and "Saved" MUST be announced politely.
- **FR-007**: A failed save MUST NOT discard or alter anything the user typed.
- **FR-008**: When the existing offline detection reports offline, a neutral banner (surface background, neutral-emphasis border, offline icon, no close button, announced politely) MUST appear directly below the top bar with "You're offline." in weight 600 followed by the screen's text: session — "Timer and metronome keep working. Videos come back with the connection."; plan — "Your plan changes are kept on this screen and saved when the connection returns."; other screens — "What's on screen stays available. Saving and videos come back with the connection."
- **FR-009**: The banner MUST show an outline-pill tag on the right counting items on this device not yet confirmed by the server — each pending practice fact (block completed, tempo logged, session completed, day state) counts as one, plus queued plan changes on the plan screen — using catalog plurals ("1 entry waiting to sync", "2 entries waiting to sync"), and MUST hide the tag at zero.
- **FR-010**: The banner MUST disappear on its own when the connection returns.
- **FR-011**: Every on-screen item whose change is not on the server yet (tempo log tokens; plan blocks and days with queued changes, replacing the current unsaved marker's look) MUST keep its normal shape with a 2-point dashed neutral-emphasis border and "not saved yet" appended to its metadata line until confirmed, then return to its normal form. Dashed borders MUST NOT be used for anything else. Practice-fact items keep the pending form after a reload while still offline.
- **FR-012**: A video that cannot play MUST keep its 16:9 area on the media background and show an icon, "This video can't be played here." in weight 600, one likely reason from a fixed set (offline; removed or private; embedding disabled by the owner; other load failure — "It didn't load.", with the existing retry kept) and an "Open on YouTube" link to the clip's address.
- **FR-013**: These states MUST apply consistently to every screen already built and use the existing design tokens, in both dark and light themes.
- **FR-014**: All texts MUST come from the text catalog in Portuguese and English with correct plurals; no information may depend on color alone; all controls MUST be keyboard-operable with visible focus, 44-point touch targets and 4.5:1 text contrast; motion MUST respect reduced-motion.
- **FR-015**: This feature MUST NOT change what works offline or how pending facts are queued and resent; it only replaces the visual form of the offline indicator and save feedback.
- **FR-016**: Error messages MUST describe what happened and what to do, without error codes.

### Key Entities

- **Save state**: per saved item, one of saving, saved (transient, 3 seconds), or not saved (persistent until success).
- **Connection state**: online or offline, with the count of entries waiting to sync.
- **Pending entry**: a fact recorded offline (e.g. a logged clean tempo) displayed as "not saved yet" until synced.
- **Load state**: loading (with delayed skeleton), loaded, or failed (with retry).

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: In 100% of simulated failed saves on the plan, exercise editor and tempo log, the typed content remains on screen and a "Try again" action is offered.
- **SC-002**: Loads completing in under 300 ms never display a skeleton; loads exceeding 300 ms display it by 300 ms plus one frame.
- **SC-003**: No tested loading failure on the exercise list, plan or session leaves an empty area; each shows a sentence and "Try again".
- **SC-004**: Within 1 second of the connection dropping or returning, the banner appears or disappears, without user action on return.
- **SC-005**: The waiting-entries tag and every pending-entry marker reach zero after reconnect and sync, with no duplicated entries.
- **SC-006**: All new states pass automated accessibility checks at WCAG AA in dark and light themes, and work from 320 to 1920 points wide in both languages.
- **SC-007**: A first-time user, shown a failed save, can state that their work is still on screen and how to retry, in under 10 seconds.

## Assumptions

- The 300 ms skeleton delay is a proposal and not a tested value; it may be adjusted without changing the behavior described.
- The "likely reason" for an unplayable video is chosen from the fixed set in FR-012.
- The "audio that does not play" state from the design system is out of scope: no audio rows exist yet.
- Tablature, fretboard and audio are not named in the offline banner because they are not built yet.
- The foundations and shell (design tokens, top bar, themes) from the preceding design-system wave are available and reused.
- What works offline and how facts are queued remains as decided in the MVP wave; this feature changes presentation only.
- "Saved" persists for exactly 3 seconds, then the indicator clears.
