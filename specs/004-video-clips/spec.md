# Feature Specification: Video Clips in the Exercise

**Feature Branch**: `feature/004-video-clips`

**Created**: 2026-12-07

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/001-mvp/004-video-clips.md (id 004, video-clips)."

## Clarifications

### Session 2026-12-07 (clarify reviewer)

Each entry is marked **Derived** (settled by a cited source) or **Default** (no source settles it; conventional, constitution-consistent choice). Defaults are configuration values or local edge handling and can be changed without redesign.

- Q: Which links are recognized as a YouTube video? → A: **Derived** (breakdown prompt, FR-4.3, INT-2) **+ Default** (exact forms). After trimming surrounding whitespace, a link is recognized when its host is `youtube.com`, `www.youtube.com`, `m.youtube.com`, `music.youtube.com`, `youtube-nocookie.com`, `www.youtube-nocookie.com` or `youtu.be` (host compared case-insensitively), with scheme `https://`, `http://` or no scheme, and it has one of these shapes: `/watch?v=ID` (the `v` parameter may appear anywhere among other parameters), `youtu.be/ID`, `/embed/ID`, `/shorts/ID`, `/live/ID`. `ID` must be exactly 11 characters from letters, digits, `-` and `_`. Extra parameters and fragments (`&t=90`, `?si=…`, `&list=…`, `#t=…`) are ignored. Everything else is "link not recognized": other hosts (including look-alikes such as `youtube.com.evil.example`), channel, playlist, search or home pages, a `watch` link without a valid `v`, and a bare 11-character identifier without a link. Testable: each listed form with the same `ID` resolves to that `ID`; each listed counter-example shows "link not recognized".
- Q: What exactly is a valid time? → A: **Derived** (FR-4.2, breakdown "2:7x" scenario) **+ Default** (grammar). After trimming, a time is one or more digits for minutes, a colon, and exactly two digits for seconds, with seconds 00–59 (`0:05`, `2:15`, `02:15`, `75:00`). Anything else shows the "expected format is minutes:seconds" message: `2:7x`, `2:5` (one-digit seconds), `2:60`, `:30`, `90` (bare number), `1:02:03` (hours), `1:30.5`, `-1:00`. An empty start means 0:00. An empty end shows "end is required". A valid time above 720:00 (12 hours) shows a specific "time cannot exceed 720:00" message; 720:00 itself is accepted. Testable per example.
- Q: What does an empty or wrong link field show, and in what order are messages checked? → A: **Default.** An empty link shows "link is required"; a non-empty unrecognized link shows "link not recognized". Each field is validated independently and every failing field shows its own message at once (Story 2, scenario 7). The end-after-start rule is checked only when both times are individually valid, and its message is shown next to the end field.
- Q: How are default names numbered, given only the name is stored (FR-011)? → A: **Derived** (breakdown prompt "Clip 1", "Clip 2", FR-4.8) **+ Default** (rule). The default name is written into the clip's stored name when the clip is added, in the interface language active at that moment ("Clip N" in English; the Portuguese catalog form in Portuguese). N is the smallest positive whole number such that no clip currently in the exercise's list has exactly that default name in the active language. Any clip with that exact name counts as occupying the number, whether it was typed or generated, so two clips never show the same default name. After a reload, stored names are just names. Testable: list ["Clip 1", "Clip 2"], remove "Clip 1", add unnamed → "Clip 1"; list with a typed "Clip 1", add unnamed → "Clip 2"; list ["Riff", "Clip 1"], add unnamed → "Clip 2".
- Q: Can a clip be edited or reordered after it is added? → A: **Derived** (breakdown prompt lists add, toggle loop and remove only; FR-4) **+ Default.** No. In this feature a clip's link, times and name cannot be changed in place and clips cannot be reordered. To change a clip, the user removes it and adds a new one. The list order is the order added; new clips go to the end. Removing a clip needs no confirmation, because nothing is stored until Save and leaving discards it (FR-010).
- Q: How do clip changes interact with Save, unsaved-changes and the other-tab check of the 003 editor? → A: **Derived** (003 clarifications on save, unsaved changes and the other-tab check; EC-2.9, EC-2.10). Adding, removing or toggling "Loop clip" counts as an unsaved change and triggers the existing leave confirmation. Save stores all exercise fields and the full clip list together, all or nothing. The clip list is part of the exercise's stored version: a save from another tab that changed only clips makes this tab stale, and "Overwrite" replaces the stored clip list with this tab's list. A clip can be added to a new, never-saved exercise; its clips are stored with the first Save. Text typed in the clip form but not added with "Add clip" is not part of the exercise: Save ignores it, it does not count as an unsaved change, and it is never stored.
- Q: When and how is availability decided, and is it stored? → A: **Derived** (EC-2.2, INT-2, FR-011) **+ Default** (timing and states). Availability is not stored. It is looked up from the platform when a clip is added and again for every clip each time the exercise editor is opened. Each clip is in one of three display states: **available** (thumbnail and title shown), **unavailable** (the platform reports the video as removed, nonexistent, private, or with embedding blocked: text mark "unavailable", placeholder image, "Open on YouTube" and "Remove" actions), or **unknown** (no answer within 3 seconds, connection or platform failure: placeholder image, no unavailable mark, no title, clip otherwise normal). The clip is added to the list at once in the unknown state and updates when the answer arrives; the lookup never delays adding or saving. Region restriction depends on the viewer's location and is not detected here; it is handled by the player (007). A clip is never removed automatically. The library list does not look up availability and shows only the count.
- Q: Is the video title shown? → A: **Derived** (INT-2 "thumbnail and title, for the clip list"). Yes. When available, the platform title is shown as secondary plain text under the clip name; it never replaces the clip name or the default name. The thumbnail is decorative (the name, title, interval and duration carry the information as text), so it has no announced text of its own.
- Q: How are interval and duration displayed? → A: **Default** (same notation as input). Start, end and duration are shown as minutes:two-digit seconds with unbounded minutes, for example `2:15–3:00`, `0:45`, `75:00`. The same format is used in both languages.
- Q: Is "Open on YouTube" offered for available clips too? → A: **Default.** No. It is offered only on unavailable clips (EC-2.2); opening video at the clip start is the player's job (FR-9.15, feature 007). It opens `https://www.youtube.com/watch?v=ID` in a new tab, built only from the stored identifier.
- Q: What happens to focus and announcements on add and remove? → A: **Derived** (Principle V) **+ Default.** After a successful add, the form is cleared, "clip added" is announced, and focus returns to the link field. After a remove, "clip removed" (naming the clip) is announced and focus moves to the next clip's remove action, or to the previous one when the last was removed, or to the link field when the list becomes empty. On a refused add, focus moves to the first field with a message.
- Q: How does the 20-clip limit behave? → A: **Default** (Q-4 open in the product specification). With 20 clips in the list, "Add clip" is disabled and a visible message says the limit of 20 clips is reached and a clip must be removed first. Removing a clip re-enables it. The server also refuses to save more than 20 clips.
- Q: What does the material summary show? → A: **Derived** (FR-2.2, FR-3.7, 003 clarifications). The count of clips, pluralized from the catalog ("1 video", "3 videos"), replaces "Instructions only" when at least one clip exists; unavailable and unknown clips count too. Audio, tablature and fretboard parts are added by later features.
- Q: How are clip names handled? → A: **Default.** Names are trimmed before storage. A name of 1–100 characters after trimming is stored as typed; whitespace-only counts as no name; more than 100 characters shows "name cannot exceed 100 characters". Two clips may share a name.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Add a clip to an exercise (Priority: P1)

A guitarist who studies from video lessons opens an exercise in the editor and stores the exact interval of a YouTube video that matters for that exercise. They paste the video link, type a start and an end as minutes and seconds (for example 2:15), optionally type a name, and add the clip. An empty start means zero. A clip without a name gets a numbered default name ("Clip 1", "Clip 2", ...). The clip appears in the exercise's clip list.

**Why this priority**: This is the whole value of the feature: no more hunting for the right point in a video. Without adding clips nothing else exists.

**Independent Test**: Open an exercise, paste a valid YouTube link, enter start 2:15 and end 3:00, add. The list shows one clip with the video thumbnail, the default name "Clip 1", the interval 2:15–3:00 and the duration 0:45. Reopen the exercise after saving: the clip is still there.

**Acceptance Scenarios**:

1. **Given** an exercise in the editor with no clips, **When** the user enters a valid YouTube link, start 2:15, end 3:00 and no name, **Then** a clip named "Clip 1" appears in the list with thumbnail, interval 2:15–3:00 and duration 0:45.
2. **Given** a valid link and an empty start, **When** the user enters end 1:00 and adds, **Then** the clip starts at 0:00 and its duration is 1:00.
3. **Given** an exercise that already has "Clip 1", **When** the user adds another clip without a name, **Then** the new clip is named "Clip 2".
4. **Given** a name typed by the user, **When** the clip is added, **Then** the list shows that name and no number is consumed from the default sequence.
5. **Given** an exercise with a clip from video A, **When** the user adds another clip from video A and one from video B, **Then** all three clips are listed, in the order added.
6. **Given** links in the usual YouTube forms (watch, short `youtu.be`, embed, shorts and live links; with `https`, `http` or no scheme; with or without "www", the mobile or music host, or the no-cookie embed host; with or without extra parameters), **When** the user adds each, **Then** every one is recognized and resolves to the same video identifier.
7. **Given** a clip was added, **When** the user adds a new clip, **Then** the form is cleared and ready for the next one.

---

### User Story 2 - Clear, specific errors for invalid input (Priority: P1)

When the link or the times are wrong, the form says exactly what is wrong next to the field and adds nothing, so the user fixes it and continues without losing what they typed.

**Why this priority**: Clips are typed by hand; without precise messages, bad input silently produces broken clips. It is required for the feature to be trustworthy.

**Independent Test**: Submit the form with (a) a non-YouTube link, (b) start "2:7x", (c) start 1:30 and end 1:00. Each shows its own message next to the right field and the list does not change.

**Acceptance Scenarios**:

1. **Given** a link that is not a YouTube video (another site, plain text, a YouTube channel or playlist page without a video), **When** the user adds, **Then** the form shows "link not recognized" next to the link field and no clip is added.
2. **Given** start "2:7x", **When** the user adds, **Then** the form shows that the expected format is minutes:seconds, next to the start field, and no clip is added. The same applies to the end field.
3. **Given** start 1:30 and end 1:00, **When** the user adds, **Then** the form refuses with a message that the end must come after the start, and no clip is added.
4. **Given** start equal to end, **When** the user adds, **Then** it is refused with the same end-after-start message.
5. **Given** the end is empty, **When** the user adds, **Then** the form shows a message that the end is required and no clip is added.
6. **Given** any refusal, **When** the form shows the message, **Then** everything the user typed is kept in the fields.
7. **Given** several fields are wrong at once, **When** the user adds, **Then** each wrong field shows its own message.

---

### User Story 3 - Control looping and remove clips (Priority: P2)

Each clip has a "Loop clip" option that decides whether playback jumps back to the start on reaching the end. The user can turn it on or off per clip, and can remove any clip from the list.

**Why this priority**: Looping is the main way a guitarist drills a passage, and removal keeps the list tidy. Both build on clips existing (Story 1).

**Independent Test**: With two clips in an exercise, turn "Loop clip" on for the first, save and reopen: it is still on and the second is still off. Remove the first: only the second remains.

**Acceptance Scenarios**:

1. **Given** a clip in the list, **When** the user toggles "Loop clip", **Then** the control shows its new state (on or off) and the state is kept after saving the exercise.
2. **Given** a newly added clip, **When** it appears in the list, **Then** "Loop clip" is off.
3. **Given** a list with several clips, **When** the user removes one, **Then** it disappears from the list and the remaining clips keep their relative order.
4. **Given** a removed clip, **When** the user adds a new clip without a name, **Then** the default name does not reuse a number already shown on another clip in the list.
5. **Given** the user removes a clip, **When** the exercise is saved, **Then** the clip is gone after reopening the exercise.

---

### User Story 4 - Unavailable videos stay in the list (Priority: P2)

When the link is valid but the video is private, removed or has embedding blocked, the clip is still accepted and marked as unavailable, with options to open the video on YouTube and to remove the clip. The user never loses the clip they typed because of a problem on the platform's side.

**Why this priority**: The product cannot know in advance whether a video can be embedded, and videos change over time. Accepting and marking is the specified behavior, but the core flow works without it.

**Independent Test**: Add a clip whose video is private or removed. The clip is added; its row shows an "unavailable" mark in text, a "Open on YouTube" action and a "Remove" action.

**Acceptance Scenarios**:

1. **Given** a valid link to a video that is private, removed, or has embedding blocked, **When** the user adds the clip, **Then** the clip is accepted and added to the list.
2. **Given** such a clip, **When** it appears in the list, **Then** it carries a text mark "unavailable" (not conveyed by color alone), an action that opens the video on YouTube in a new tab, and a remove action.
3. **Given** an unavailable clip, **When** the user opens it on YouTube, **Then** the exercise editor stays as it was, with nothing lost.
4. **Given** the platform's information cannot be obtained at all (no connection to the platform, platform slow or down), **When** the user adds a clip, **Then** the clip is still added, shown without a thumbnail but with a neutral placeholder image, and its interval and duration are shown from the typed times.

---

### User Story 5 - Videos are counted in the exercise summary and the library (Priority: P3)

The exercise's side summary and the library list now count how many videos (clips) the exercise has, in place of the "Instructions only" placeholder when clips exist.

**Why this priority**: It gives the guitarist an at-a-glance view of which exercises have video support. Valuable, but only after clips exist.

**Independent Test**: Give one exercise two clips and another none. The library shows "2 videos" (correctly pluralized) on the first and "Instructions only" on the second. The editor's side summary shows the same count while editing.

**Acceptance Scenarios**:

1. **Given** an exercise with no clips, **When** the library list and the summary are shown, **Then** they read "Instructions only".
2. **Given** an exercise with one clip, **When** shown, **Then** the material summary reads "1 video".
3. **Given** an exercise with three clips, **When** shown, **Then** it reads "3 videos".
4. **Given** the user adds or removes a clip in the editor, **When** the list changes, **Then** the side summary count updates at once, without waiting for save.
5. **Given** two clips from the same video, **When** counted, **Then** each clip counts as one (the count is of clips, not of distinct videos).
6. **Given** a language switch between Portuguese and English, **When** the count is shown, **Then** the text and plural are correct in both.

---

### Edge Cases

- Link with surrounding spaces: trimmed before recognition.
- Link to a YouTube playlist or channel, or a "watch" link without a video identifier: "link not recognized".
- A link that carries its own start-time parameter (for example `?t=90`): the clip uses the start typed in the form; the link's parameter is ignored.
- Times accepted: one or more minute digits, a colon and exactly two second digits (`0:05`, `2:15`, `02:15`, `75:00`); seconds must be 00–59. One-digit seconds (`2:5`), `2:60`, `:30`, hours notation (`1:02:03`), decimals, negative numbers and a bare number such as `90` are "expected format is minutes:seconds".
- Start empty is zero; end empty is a required-field error.
- Maximum time: a clip's start and end cannot exceed 12 hours (720:00, accepted); beyond that the time is refused with a specific "time cannot exceed 720:00" message.
- End beyond the video's real length: the clip is accepted as typed (the platform's real length may be unknown at add time); playback behavior at the video's end belongs to the player feature.
- Same video, same interval added twice: both are kept (the user may want two named variants).
- Maximum clips per exercise: 20. At the limit "Add clip" is disabled and a visible message says the limit is reached and a clip must be removed first; the server also refuses to save more than 20.
- Empty link: "link is required" (distinct from "link not recognized").
- Region-restricted videos are not detected in the editor; the player (007) handles them.
- Text typed in the clip form but not added is not part of the exercise: Save ignores it and it does not count as an unsaved change.
- Clip name longer than 100 characters after trimming: refused with a message next to the name. A whitespace-only name counts as no name.
- Clip names and links are untrusted text and are always displayed as plain text.
- Editing the same exercise in two tabs: the existing last-save-wins behavior of the editor applies to clips too.
- Save failure: the typed clip form and the clip list are kept and the user may retry (as for the rest of the editor).
- A user can only see and change clips of their own exercises.
- Deleting an exercise deletes its clips.
- Platform information (title, thumbnail, availability) unavailable: see Story 4, scenario 4; never blocks adding.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: In the exercise editor, users MUST be able to add a clip by entering a YouTube video link, a start, an end and, optionally, a name.
- **FR-002**: The system MUST recognize a YouTube video link, after trimming, when its host is `youtube.com`, `www.youtube.com`, `m.youtube.com`, `music.youtube.com`, `youtube-nocookie.com`, `www.youtube-nocookie.com` or `youtu.be` (scheme `https`, `http` or none) and its shape is `/watch?v=ID` (with any other parameters), `youtu.be/ID`, `/embed/ID`, `/shorts/ID` or `/live/ID`, where `ID` is exactly 11 characters from letters, digits, `-` and `_`; it MUST reduce the link to that identifier. Every other input, including a bare identifier, other or look-alike hosts, channel, playlist and search pages, MUST be "link not recognized".
- **FR-003**: Start and end MUST be entered as minutes, a colon and exactly two seconds digits 00–59 (for example 2:15, 75:00), after trimming. An empty start MUST count as zero. An empty end MUST be refused as required. A time above 720:00 MUST be refused with a specific message.
- **FR-004**: The system MUST refuse a clip, with a message specific to the cause and shown next to the offending field, when the link is empty ("link is required") or not recognized as a YouTube video ("link not recognized"), when a time is not in minutes:seconds format, when the end is empty, when a time exceeds 720:00, when the name exceeds 100 characters, or when the end does not come after the start (checked only when both times are valid; shown next to the end field). Every failing field MUST show its own message at once. Nothing MUST be added on refusal, the typed values MUST be kept, and focus MUST move to the first field with a message.
- **FR-005**: A clip without a name (empty or whitespace only) MUST receive a numbered default name ("Clip N" in English, the catalog form in Portuguese), stored as the clip's name at add time, where N is the smallest positive number such that no clip currently in the exercise's list has exactly that name in the active language (typed or generated).
- **FR-006**: An exercise MUST be able to have several clips, from the same video or from different videos, up to 20.
- **FR-007**: Each clip in the list MUST show the video thumbnail (decorative; a neutral placeholder when unavailable or unknown), the name, the video title as secondary text when the platform provides it, the interval (start–end) and the duration (end minus start), all as text readable without relying on the image. Times MUST be shown as minutes:two-digit seconds with unbounded minutes (`2:15–3:00`, `0:45`, `75:00`). Clips MUST be listed in the order added; this feature MUST NOT offer editing a clip in place or reordering clips.
- **FR-008**: Each clip MUST have a "Loop clip" option, off by default, that users can toggle; it defines whether playback returns to the start on reaching the end. This feature stores and shows the option; acting on it during playback belongs to the player feature.
- **FR-009**: Users MUST be able to remove a clip from the list.
- **FR-010**: Clips MUST be stored with their exercise and be part of the exercise's save: adding, removing and toggling count as unsaved changes (triggering the editor's leave confirmation), are persisted all-or-nothing with the other fields when the exercise is saved, and are lost if the user leaves without saving. The clip list MUST be part of the exercise's stored version for the other-tab check; "Overwrite" replaces the stored clip list. Clip-form text not yet added MUST be ignored by Save and MUST NOT count as an unsaved change.
- **FR-011**: The system MUST store only the video identifier, start, end, name, the loop option and the clip's position in the list. It MUST NOT store or redistribute the video, and MUST NOT store the full link as typed.
- **FR-012**: When the link is valid but the platform reports the video as private, removed, nonexistent or with embedding blocked, the clip MUST be accepted and marked unavailable with a visible text mark, with the options to open the video on YouTube (`https://www.youtube.com/watch?v=ID`, in a new tab) and to remove the clip. Availability MUST be looked up when a clip is added and for every clip each time the exercise editor opens; it MUST NOT be stored, and a clip MUST never be removed automatically. "Open on YouTube" is offered only on unavailable clips.
- **FR-013**: Obtaining supplementary data (thumbnail, title, availability) MUST never block adding a clip or saving the exercise. The clip MUST appear in the list immediately and update when the answer arrives. When no answer arrives within 3 seconds or the platform cannot be reached, the clip MUST be shown in an "unknown" state: neutral placeholder image, no title, no unavailable mark.
- **FR-014**: The exercise side summary and the library list MUST count the exercise's videos (clips), replacing "Instructions only" when at least one clip exists, with correct singular and plural in Portuguese and English. The side summary MUST update as clips are added or removed in the editor.
- **FR-015**: Users MUST only be able to read and change clips of exercises they own; other users' clips MUST be unreachable.
- **FR-016**: Clip form, list, messages, state marks and the count MUST come from the text catalog in Portuguese and English with correct plurals and interpolation.
- **FR-017**: The clip form and list MUST meet accessibility level AA: fully operable by keyboard with visible focus; every control with an accessible name (including the "Loop clip" toggle announcing its on/off state, and remove actions naming the clip they remove); error messages tied to their fields and announced; touch targets of at least 44 points; the "unavailable" state shown as text, not by color alone; usable from 320 to 1920 points wide.
- **FR-018**: Clip names and links MUST be treated as untrusted and displayed as plain text. The open-on-YouTube action MUST only ever point to the YouTube address built from the stored video identifier.
- **FR-019**: Clips MUST NOT be part of any usage measurement content, and the video itself MUST be used only in the platform's embedded player under the platform's terms (see Assumptions: playing is outside this feature).
- **FR-020**: With 20 clips in the list, "Add clip" MUST be disabled with a visible explanation; the server MUST refuse to store more than 20 clips per exercise.
- **FR-021**: After a successful add the form MUST be cleared, "clip added" announced and focus returned to the link field. After a remove, the removal (naming the clip) MUST be announced and focus moved to the next clip's remove action, else the previous one, else the link field. Removing MUST NOT ask for confirmation.

### Key Entities *(include if feature involves data)*

- **Video clip**: An interval of a YouTube video saved inside an exercise. Attributes: the exercise it belongs to, position in the list, video identifier, start (seconds), end (seconds, greater than start), name (typed or default), loop option (yes or no). Supplementary data shown in the list (thumbnail, title, availability) comes from the platform and is not part of what the product owns.
- **Exercise** (existing): Gains zero to many ordered video clips. Its summary and library entry count them.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user can add a clip to an exercise (paste link, type times, add) in under 30 seconds.
- **SC-002**: 100% of the usual YouTube link forms listed in FR-002 are recognized, and 100% of non-YouTube links are refused with "link not recognized".
- **SC-003**: Every invalid input case (unrecognized link, bad time format, end not after start, missing end, over-long name) is refused with a message next to the offending field, and in 100% of refusals nothing is added and nothing typed is lost.
- **SC-004**: Adding a clip and seeing it in the list takes under 1 second in normal conditions, and is never delayed beyond 3 seconds by the platform's supplementary data being slow or missing.
- **SC-005**: 100% of clips whose video is private, removed or embedding-blocked are accepted and show the unavailable mark with both the open and remove actions.
- **SC-006**: After saving and reopening an exercise, 100% of its clips (video, start, end, name, loop option, order) are present exactly as saved.
- **SC-007**: The video count in the library and in the side summary matches the real number of clips in 100% of cases, including after add and remove, in both languages.
- **SC-008**: The clip form and list pass an accessibility check at level AA and are fully usable by keyboard alone at 320 and 1920 points wide.
- **SC-009**: No user can read or change another user's clips in any tested case.

## Assumptions

- **Scope boundary**: Playing the clip (preview in the editor and playback in the session) belongs to feature 007 (clip player). This feature does not play video, does not act on "Loop clip", and does not measure start/stop accuracy; it only stores and presents clip data. The playback timing limit of the constitution (within 1 s of the defined limits) is therefore verified in 007.
- Clips are edited inside the existing exercise editor from feature 003 and persist with the exercise's Save, consistent with that editor's explicit-save behavior.
- Default name numbering: "Clip N" uses the smallest number whose exact default name is not used by any clip currently in the list, so removing "Clip 1" lets the next unnamed clip take "Clip 1" again. Because only the name is stored, a typed name equal to "Clip 3" occupies number 3 like a generated one (see Clarifications).
- The seconds field accepts 00–59; the minutes field is unbounded up to the 12-hour cap. These and the 20-clips and 100-character-name limits are reasonable defaults, chosen because the product specification leaves the numbers open; they can be changed without redesign.
- Video title and thumbnail are fetched from the platform for display only; the title is secondary text and never replaces the clip name. When they cannot be fetched, the list shows a neutral placeholder. Availability is looked up when the clip is added and each time the exercise editor opens, is not stored, and never removes a clip automatically. The product specification's G-12 (design shows a placeholder instead of a thumbnail) is superseded by FR-4.4 and the breakdown prompt, which require the thumbnail.
- A link's own time parameter is ignored; the typed start and end are the single source of the interval.
- Videos are always from YouTube (fixed platform constraint); other video platforms are out of scope.
- Gallery publication and copying of exercises with clips are handled by later features; clips carry only identifier, interval, name and loop option, so they are safe to share later.
- Existing authentication and ownership rules from earlier features apply unchanged.
