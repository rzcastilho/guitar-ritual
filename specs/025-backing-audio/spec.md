# Feature Specification: Backing Audio by Link

**Feature Branch**: `feature/025-backing-audio`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/003-exercise-material/005-backing-audio.md (id 005, backing-audio)."

## Clarifications

### Session 2026-12-10 (clarify reviewer)

Each entry is marked **Derived** (settled by a cited source) or **Default** (no source settles it; conventional, constitution-consistent choice). Defaults are local behavior or configuration values and can be changed without redesign. No material ambiguity remained, so nothing is escalated.

- Q: What exactly is a "complete, secure link"? → A: **Derived** (FR-5.3, NFR-3.5, Principle IV, breakdown scenario) **+ Default** (grammar). After trimming surrounding whitespace, a link is accepted when it is an absolute address with scheme `https` (case-insensitive), a non-empty host, no user name or password part (`https://user:pass@host/…` is refused), no whitespace inside, and at most 2,048 characters. Path, query and fragment are free and stored as typed (after trimming). Everything else shows "enter a complete, secure link": `www.site.com/track.mp3`, `site.com/a.mp3`, `http://site.com/a.mp3`, `ftp://…`, `javascript:…`, `data:…`, `https://`, `https:///a.mp3`, `//site.com/a.mp3`. An empty or whitespace-only link shows "link is required". A link over 2,048 characters shows "link cannot exceed 2,048 characters". The same check runs on the server on Save (Principle II, trust boundary § 6); a client-side bypass is refused there. Testable per example.
- Q: What is a valid time, and is there a maximum? → A: **Derived** (FR-5.3; 004 clarification on times, which the editor already uses for clips). Same grammar as video clips: after trimming, one or more digits for minutes, a colon, exactly two digits for seconds 00–59 (`0:05`, `1:30`, `02:15`, `75:00`). Anything else (`2:7x`, `2:5`, `2:60`, `:30`, `90`, `1:02:03`, `1:30.5`, `-1:00`) shows "the expected format is minutes:seconds" next to that field. A valid time above 720:00 shows "time cannot exceed 720:00"; 720:00 is accepted. Unlike clips, an empty end is valid and means "until the end of the audio". An empty start means 0:00 and is stored as no start. Start `0:00` typed explicitly is stored as start 0 and displays the same as no start.
- Q: When is the end-after-start rule checked and where is the message? → A: **Default** (same as 004). Only when both times are individually valid and both are present; the message "the end must come after the start" is shown next to the end field. End equal to start is refused. With an empty start, any valid end greater than 0:00 is accepted (end `0:00` with empty start is refused with the same message). Every failing field shows its own message at once; focus moves to the first field with a message.
- Q: How is the interval displayed? → A: **Default** (same notation as clips). Minutes:two-digit seconds. Start and end → `1:00–2:30`; start only → "from 1:00"; end only → "until 2:30"; neither → "whole audio". The same rules apply in the editor list and in the session; wording comes from the catalog in both languages.
- Q: What is "the link's domain" (source and default name)? → A: **Default** (conventional display of a host). The host of the stored address, lowercased, without port, with a single leading `www.` removed. `https://WWW.Site.com:8443/a.mp3` → `site.com`; `https://cdn.site.com/a.mp3` → `cdn.site.com`. Internationalized hosts are accepted only in their encoded (`xn--…`) form and shown that way; a link whose host contains non-ASCII (Unicode) characters is refused with "enter a complete, secure link", so look-alike characters cannot disguise the source. Non-ASCII characters remain allowed in the path, query and fragment. The domain is derived from the address at display time and is never stored separately.
- Q: Is the default name stored? → A: **Default.** No. Names are trimmed; a name of 1–100 characters is stored as typed; empty or whitespace-only is stored as no name, and wherever a name is shown (editor list, session, accessible names) the domain is shown instead. More than 100 characters shows "name cannot exceed 100 characters". Two items may share a name. Testable: add `https://site.com/a.mp3` with no name → list shows "site.com"; reopen → still "site.com".
- Q: Can an item be edited or reordered after it is added? → A: **Derived** (breakdown prompt lists add, switch type and remove only; FR-5.4/5.5) **+ Default** (same as 004 clips). No. Link, times and name cannot be changed in place and items cannot be reordered; the user removes and re-adds. The list order is the order added; new items go to the end. Removal needs no confirmation (nothing is stored until Save). Duplicate links are allowed.
- Q: How does the type switch work? → A: **Derived** (FR-5.4) **+ Default** (control). New items are "Backing track". Each list item has one toggle control whose visible text is the current type and whose accessible name names the item; activating it switches between "Backing track" and "Reference" and announces the new type. The type is shown as text (never color alone). Switching counts as an unsaved change.
- Q: How do audio changes interact with Save, unsaved changes and the other-tab check? → A: **Derived** (004 clarification on clips; constitution stack row "explicit, all-or-nothing Save"). Adding, removing or switching type counts as an unsaved change and triggers the existing leave confirmation. Save stores all exercise fields and the full audio list together, all or nothing. The audio list is part of the exercise's stored version: a save from another tab that changed only audio makes this tab stale, and "Overwrite" replaces the stored audio list with this tab's list. Audio can be added to a new, never-saved exercise. Text typed in the audio form but not added is not part of the exercise, does not count as an unsaved change and is never stored.
- Q: Focus and announcements on add and remove? → A: **Derived** (Principle V) **+ Default** (same as 004). After a successful add the form is cleared, "audio added" is announced and focus returns to the link field. After a remove, "audio removed" (naming the item) is announced and focus moves to the next item's remove action, or the previous one when the last was removed, or the link field when the list becomes empty.
- Q: How does the 20-item limit behave? → A: **Default** (same as clips; Q-4 open). With 20 items, "Add audio" is disabled and a visible message says the limit of 20 audio items is reached and one must be removed first. Removing re-enables it. The server refuses to save more than 20 items.
- Q: What does the material summary show? → A: **Derived** (breakdown "the exercise summary counts the audio items"; existing material line of 004/021/022). The material line gains the audio count, pluralized from the catalog ("1 audio", "3 audio" in English; the Portuguese catalog form in Portuguese). Parts are joined by " · " in the order videos, audio, tablature, fretboard, and only parts that exist appear; "Instructions only" is shown only when none exists. The same line appears in the library list and in the editor's summary, where it updates immediately as items are added or removed (before Save).
- Q: What does "plan copies carry the audio links" cover? → A: **Derived** (012 FR-003 "everything the exercise has"; existing copy behavior: duplicating one's own plan reuses the same exercises, copying a ready-made plan creates new exercises and copies their clips, tablature and fretboard). Both copy paths carry audio: a duplicated own plan refers to the same exercises and so shows the same audio; a plan copy that creates new exercises copies every audio item (address, start, end, name, type, order) into the new exercise, in the same transaction as the rest of the copy. Copies are independent: changing audio in the copy does not change the source. Gallery publication of audio belongs to a later wave.
- Q: When is a link judged playable, and is anything fetched before play? → A: **Derived** (INT-3 "the user's device fetches the audio directly", "the product does not check what is at the address", Q-10 open; NFR-1.2) **+ Default** (timing). The server never fetches or checks the address. In the session, the decision is made only by the browser trying to load the item in the embedded player: no extension or content-type list is used to decide. The player loads only after the session is usable and only for the selected item, and requests the file only when the user presses play (no preloading of audio data). A load or decode error, a web page or other non-audio content, a server refusal or missing file (any error the browser reports), or no playback starting within 10 seconds of pressing play, shows "couldn't play here" with a button "Open in another tab". Offline (EC-5.1) gives the same notice. A failure is per item; other items stay selectable and each selection tries again. The notice is announced politely and shows no error code.
- Q: Which items and controls does the session show? → A: **Derived** (FR-9.10, FR-9.16, 007 clip player pattern) **+ Default** (controls). The material section appears when the focused block's exercise has tablature, video or audio. Audio items are listed in exercise order with name (or domain), type and interval as text; the first item is selected and cued at its start, paused. Selecting another item selects it, positions it at its start and starts playback. Controls: play/pause, back to interval start (keeps play/pause state), and elapsed / length text within the interval (for example `0:12 / 0:30`, length shown once known). Loop and speed controls are not part of this feature. The selected item is marked as text/shape and announced.
- Q: What happens at the interval end and on leaving the block? → A: **Default** (same as the 007 loop-off behavior). The effective end is the earlier of the defined end and the real end of the file. On reaching it, playback pauses within 1 s and the play control offers "Play again", which restarts at the interval start. An end beyond the real length is accepted in the editor and simply ends with the file. A position before the start (for example after reloading) is moved to the start. Switching blocks, leaving Practice or reaching the summary stops playback immediately; returning shows the first item cued again. No player action produces a server fact.
- Q: Can video and audio play at the same time? → A: **Default** (conventional single-media behavior; keeps the "mute during media" rule simple). No. Starting audio pauses a playing video clip, and starting a video clip pauses playing audio. Only one audio item plays at a time.
- Q: How does "mute the metronome during media" extend to audio? → A: **Derived** (FR-9.17, breakdown "now applies to audio as well"; 008 FR-013). The existing single switch, its default (off) and its on-device storage are unchanged; its label now covers video and audio ("Mute metronome while media plays"). "Playing" for audio means the audio player reports playback (not paused, finished, loading before first play or failed). Clicks are silenced within 1 s of audio starting and resume on the original beat grid within 1 s of it stopping, pausing, finishing, failing or the block changing; the indicator never stops. The metronome is silenced while either video or audio is playing.
- Q: What does "Open in another tab" open? → A: **Derived** (FR-5.6, Principle IV). It opens the stored address exactly (which is always `https`), in a new tab, with no access back to the opener and no referrer. It is never built from other text. It is offered on the failure notice; the editor list does not offer it. Playback in the session pauses when it is pressed.
- Q: How is the 1 s start/stop limit verified? → A: **Derived** (Principle III, quality gates). Automated client tests with a simulated media element and clock verify start at the interval start, stop at the interval end, end past the file length and background return, each within 1 s. A documented measurement procedure with a real hosted audio file (at least 10 runs of start and stop) is part of the quickstart and listed under pre-merge manual verification.
- Q: Is there an audio preview in the exercise editor? → A: **Default** (not in the breakdown prompt). No. The editor only adds, lists, switches type and removes; playback happens in the session.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Add audio to an exercise by link (Priority: P1)

A guitarist wants to play over a backing track or compare against a reference recording. In the exercise editor they paste the link of an external audio file and, optionally, type a start, an end (minutes:seconds) and a name, then add it. The product never receives or stores the audio: it keeps only the address, interval, name and type. With no start or end the whole audio applies; with only a start it applies from there on. A new item is a "Backing track" until the user changes its type. An item without a name takes the link's domain as its name.

**Why this priority**: Without adding audio items nothing else in the feature exists.

**Independent Test**: Open an exercise, enter `https://site.com/track.mp3` with start 0:30 and no end, add it. The list shows one item named "site.com", type "Backing track", source `site.com` and the interval "from 0:30". After saving and reopening the exercise it is still there.

**Acceptance Scenarios**:

1. **Given** an exercise with no audio, **When** the user enters a secure link only and adds, **Then** an item appears with the domain as name, type "Backing track", source domain and the interval "whole audio".
2. **Given** a valid link, start 1:00 and end 2:30, **When** added, **Then** the item shows the interval 1:00–2:30.
3. **Given** a valid link and only a start, **When** added, **Then** the item shows that it applies from the start onward.
4. **Given** a typed name, **When** added, **Then** the list shows that name instead of the domain.
5. **Given** several items, **When** the user adds more, **Then** all are listed in the order added, including several from the same link.
6. **Given** an item was added, **When** the form is shown again, **Then** it is cleared and ready for another item.

---

### User Story 2 - Clear errors for invalid input (Priority: P1)

When the link or times are wrong, the form says exactly what is wrong next to the field, adds nothing and keeps what the user typed.

**Why this priority**: Links are typed by hand and only secure, complete addresses are acceptable; precise messages keep bad data out.

**Independent Test**: Submit `www.site.com/track.mp3`, then `http://site.com/a.mp3`, then a valid link with start 1:30 and end 0:45. Each is refused with its message and the list does not change.

**Acceptance Scenarios**:

1. **Given** a link without a protocol (`www.site.com/track.mp3`), **When** the user adds, **Then** the form refuses with "enter a complete, secure link".
2. **Given** a link with an insecure protocol (`http://…`), **When** the user adds, **Then** the same message is shown.
3. **Given** start 1:30 and end 0:45, **When** the user adds, **Then** it is refused because the end does not come after the start (also when end equals start).
4. **Given** a time not in minutes:seconds format, **When** the user adds, **Then** a message says the expected format is minutes:seconds next to that field.
5. **Given** an empty link, **When** the user adds, **Then** a "link is required" message is shown.
6. **Given** any refusal, **Then** everything typed stays in the fields and several wrong fields each show their own message.

---

### User Story 3 - Choose the type and manage the list (Priority: P2)

Each item has a type, "Backing track" or "Reference", that the user can switch directly in the list, and can remove the item. The list shows name, type, source (the link's domain) and interval.

**Why this priority**: The type decides how the guitarist uses the audio; it builds on items existing.

**Independent Test**: With two items, switch the first to "Reference", save and reopen: it is still "Reference" and the second is still "Backing track". Remove the first: only the second remains.

**Acceptance Scenarios**:

1. **Given** an item, **When** the user switches its type, **Then** the list shows the new type at once and it is kept after saving.
2. **Given** an item, **When** the user removes it, **Then** it disappears and the others keep their order.
3. **Given** the list, **Then** each item shows name, type, source domain and interval as text.

---

### User Story 4 - Play audio during practice (Priority: P1)

In the practice session, the exercise's audio items appear with name, type and interval. When the link points directly at a file the browser can play, it plays in an embedded player that honors start and end. Otherwise the session offers to open it in another tab. The option to mute the metronome during media now applies to audio as well.

**Why this priority**: Playing without leaving the session is the purpose of the feature.

**Independent Test**: Start a session on an exercise with a playable audio item with start 0:10 and end 0:40: it starts at 0:10 and stops at 0:40. With "mute metronome during media" on, the metronome is silent while the audio plays and resumes after it stops.

**Acceptance Scenarios**:

1. **Given** an item that links directly to a playable file, **When** the user plays it, **Then** it plays in the embedded player from the start to the end (or the whole file when none is set).
2. **Given** a link to a web page instead of a file, **When** the user presses play on the item, **Then** it shows "couldn't play here" and a button to open the link in another tab.
3. **Given** an origin that does not allow playback on another site, **When** playback fails, **Then** the same notice and button appear.
4. **Given** a link that no longer exists, **When** playback fails, **Then** the same notice appears.
5. **Given** the option to mute the metronome during media is on, **When** audio plays, **Then** the metronome is muted until the audio stops or pauses, and the same holds for video.
6. **Given** any audio failure, **Then** timer, metronome and the rest of the session keep working.

---

### User Story 5 - Count audio and carry it in plan copies (Priority: P3)

The exercise summary and library count the audio items, and copies of a plan carry the exercises' audio links.

**Why this priority**: At-a-glance overview and copy fidelity; valuable only after audio exists.

**Independent Test**: An exercise with two audio items shows "2 audio" in its summary; copy a plan containing it and the copy's exercise has the same two items.

**Acceptance Scenarios**:

1. **Given** an exercise with N audio items, **When** the summary or library is shown, **Then** the count of audio items appears with correct singular and plural in both languages, alongside the other material counts.
2. **Given** items are added or removed in the editor, **Then** the summary count updates at once.
3. **Given** a plan is copied, **Then** every copied exercise has the same audio items (link, interval, name, type).

---

### Edge Cases

- Link with surrounding spaces: trimmed before checking.
- A link is accepted only when it is a complete address over a secure protocol; any other scheme (`javascript:`, `data:`, `ftp:`, `http:`) is refused with the same message.
- Links and names are untrusted text: always displayed as plain text, never executed or interpreted; the link opens only as an address in another tab or as the source of the player.
- Start empty means from the beginning; end empty means until the end of the audio.
- Name longer than 100 characters after trimming is refused with a message next to the field; whitespace-only counts as no name.
- Maximum 20 audio items per exercise; at the limit adding is disabled with a visible explanation and saving more is refused.
- The product does not check links when entered or periodically (open question Q-10); problems appear only when playback is attempted.
- End beyond the real length of the file: accepted as typed; playback stops when the file ends.
- Unsaved typed text in the form is not part of the exercise.
- A user sees and changes only the audio of their own exercises; deleting an exercise deletes its audio.
- Uploading audio files is out of scope.
- Video and audio never play at the same time; starting one pauses the other.
- No audio preview in the exercise editor; loop and speed controls for audio are not part of this feature.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: In the exercise editor, users MUST be able to add an audio item by entering a link and, optionally, a start, an end and a name.
- **FR-002**: After trimming, the system MUST accept a link only when it is an absolute `https` address with a non-empty host, no user/password part, no inner whitespace and at most 2,048 characters; otherwise it MUST refuse it with "enter a complete, secure link" (or "link cannot exceed 2,048 characters"), and an empty link with "link is required". The server MUST apply the same check on Save.
- **FR-003**: Start and end MUST be entered as minutes:seconds (seconds 00–59, at most 720:00). Empty start means the beginning; empty end means the end of the audio. The system MUST refuse a time in the wrong format or above 720:00 next to that field, and an end that does not come after the start (start taken as 0:00 when empty) next to the end field.
- **FR-004**: The system MUST store only the address, start, end, name, type and position of each audio item, and MUST NOT receive or store audio files.
- **FR-005**: Each item MUST have a type, "Backing track" (default) or "Reference", that users can switch in the list.
- **FR-006**: Each item MUST show name, type, source (the link's domain: host lowercased, without port and without a leading `www.`) and interval as text (`1:00–2:30`, "from 1:00", "until 2:30" or "whole audio"). Names are trimmed and limited to 100 characters; an item without a name MUST display the domain as its name, derived at display time and not stored.
- **FR-007**: Users MUST be able to remove an item; an exercise MUST support up to 20 items, refused beyond that on the server too.
- **FR-008**: Audio changes MUST count as unsaved changes and be persisted all-or-nothing with the exercise's Save, following the editor's existing leave confirmation and other-tab check.
- **FR-009**: The exercise summary and library MUST count audio items with correct plurals in Portuguese and English ("1 audio", "3 audio"), as part of the material line joined by " · " in the order videos, audio, tablature, fretboard ("Instructions only" only when no material exists), updating in the editor as items change before Save.
- **FR-010**: Links and names MUST be treated as untrusted and shown only as plain text; the link MUST never be executed.
- **FR-011**: In the practice session, audio items MUST appear with name, type and interval.
- **FR-012**: When the link points directly at a file the browser can play, the session MUST play it in an embedded player that starts and stops (pauses, offering "Play again") at the defined start and end within 1 s, or the whole file when none is set, with play/pause, back to interval start and elapsed / length text. The first item is cued paused; the file is requested only when the user presses play.
- **FR-013**: Playability MUST be decided only by the browser's attempt to play (no server check, no extension list). When the browser reports any load or playback error (web page, origin refusal, missing file, unsupported format, offline) or playback does not start within 10 seconds of pressing play, the session MUST show "couldn't play here" with a button that opens the stored address in a new tab without access back to the opener.
- **FR-014**: The existing option to mute the metronome during media MUST apply to audio playback as well as video (same switch, default and on-device storage; label covers both), silencing clicks within 1 s of audio starting and resuming on the beat grid within 1 s of it stopping.
- **FR-014a**: Only one medium MUST play at a time: starting audio pauses a playing video clip or other audio item, and starting a video clip pauses playing audio.
- **FR-015**: An audio failure MUST NOT interrupt the session; timer, metronome and other material keep working.
- **FR-016**: Copies of a plan MUST carry the audio items of its exercises: duplicating an own plan keeps the same exercises; a copy that creates new exercises MUST copy every audio item (address, start, end, name, type, order) in the same transaction.
- **FR-017**: A user MUST only read and change audio of exercises they own.
- **FR-018**: All text MUST come from the Portuguese and English catalog with correct plurals; the form, list and player MUST meet accessibility level AA (keyboard operable, named controls, errors tied to fields and announced, touch targets of at least 44 points, the type and state conveyed as text).

### Key Entities *(include if feature involves data)*

- **Audio item**: An external audio file reference inside an exercise. Attributes: exercise, position, address, optional start, optional end, optional name, type (Backing track or Reference). The audio itself is not owned by the product.
- **Exercise** (existing): Gains zero to many ordered audio items; its summary and library entry count them, and plan copies carry them.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user can add an audio item (paste link, optionally times, add) in under 30 seconds.
- **SC-002**: 100% of links without a protocol or with an insecure protocol are refused with "enter a complete, secure link", and in 100% of refusals nothing is added and nothing typed is lost.
- **SC-003**: After saving and reopening, 100% of audio items are present exactly as saved (address, interval, name, type, order).
- **SC-004**: A playable file starts and stops within 1 second of its defined start and end in 95% of attempts.
- **SC-005**: 100% of unplayable links (web page, blocked origin, nonexistent) show the "couldn't play here" notice with an open-in-another-tab button, and the rest of the session keeps working.
- **SC-006**: The audio count matches the real number of items in 100% of cases in both languages, and 100% of plan copies carry all audio items.
- **SC-007**: No user can read or change another user's audio in any tested case.
- **SC-008**: The form, list and player pass an accessibility check at level AA and are fully usable by keyboard at 320 and 1920 points wide.

## Assumptions

- Audio is edited inside the existing exercise editor and saved with the explicit Save, like video clips.
- Whether a link plays in the embedded player is decided at play time by the browser's ability to play it; the product does not verify links when entered or periodically (Q-10 stays open).
- The limits of 20 items and 100 characters for names are reasonable defaults, changeable without redesign.
- Start/end display uses minutes:two-digit seconds, the same as video clips.
- Uploading audio files is out of scope.
- Depends on the exercise library, the metronome and its "mute during media" option, and the practice session from earlier features.
