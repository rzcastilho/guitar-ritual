# Edge cases and error handling

Organized by area. Each item describes the situation and the expected behavior.

## Principles

1. **Practice never freezes.** A video, audio, microphone, or connection failure does not stop the timer and metronome from working.
2. **Messages say what happened and what to do.** No error codes, no blaming the user.
3. **Nothing is lost silently.** What the user has done that has not yet been saved stays visible as pending.

## 1. Access

| ID | Situation | Behavior |
|---|---|---|
| EC-1.1 | Provider window closed by the user. | "Sign-in canceled" notice; button to try again (FR-1.7). |
| EC-1.2 | Provider down or access refused. | Failure notice with guidance (FR-1.8). |
| EC-1.3 | The browser blocks the provider window. | The screen explains that the window was blocked and how to allow it. |
| EC-1.4 | The sign-in session expires during use. | The system goes to the sign-in screen with the restricted-area notice; after signing in, the user returns to the screen they were on. Pending changes on the device are sent after the new sign-in. |
| EC-1.5 | The sign-in session expires during a practice session. | Timer and metronome continue. The notice to sign in again appears without interrupting; entries stay pending until the new sign-in. |
| EC-1.6 | The user changes their name or photo at the provider. | The product updates them at the next sign-in (FR-1.5). Publications start showing the new name. |
| EC-1.7 | The user loses access to their account at the provider. | There is no other way to sign in. Recovery is through the provider. From wave 012, a user who connected a second sign-in method uses it. See Q-3. |

## 2. Exercises

| ID | Situation | Behavior |
|---|---|---|
| EC-2.1 | Library with no own exercises. | The list shows the templates and invites the user to create or customize. |
| EC-2.2 | Video link valid in format, but for a video that doesn't exist, is private, or has embedding blocked. | The clip is accepted; in the list and in practice, it appears as unavailable, with the option to open it on the platform and to remove it. |
| EC-2.3 | Clip end beyond the video's actual duration. | Playback ends at the end of the video; the clip is treated as finished. |
| EC-2.4 | Audio link that doesn't play inside the product. | Message "couldn't play here" and a button to open it in another tab (FR-5.6). |
| EC-2.5 | Audio link that stops existing. | Same behavior as EC-2.4. |
| EC-2.6 | Tablature with hundreds of measures. | The staff remains usable; there is a maximum number of measures per exercise (Q-4). |
| EC-2.7 | Fretboard with no notes (all strings off, fret range with no notes from the scale). | The editor shows the empty fretboard and the status line reads "no notes marked". In practice, FR-12.3 applies. |
| EC-2.8 | Changing the tuning with tablature and fretboard already filled in. | The tablature numbers don't change; the string names do. The automatic fretboard is recalculated. Manual fretboard marks stay on the same frets. The system warns that the resulting notes have changed. |
| EC-2.9 | Editing the same exercise in two tabs or two devices. | The last save wins; the outdated tab is warned when trying to save and can reload or overwrite. |
| EC-2.10 | Save failure. | The editor keeps everything that was typed, reports the failure, and allows retrying. |

## 3. Plan

| ID | Situation | Behavior |
|---|---|---|
| EC-3.1 | No plan. | Empty state with two paths (FR-8.2). |
| EC-3.2 | Plan with all days empty. | The week shows seven rest days; "Practice today" leads to the notice in FR-9.3. |
| EC-3.3 | Moving to the previous day from Monday, or to the next day from Sunday. | The action is unavailable in these cases. |
| EC-3.4 | Moving the first block up or the last block down. | The action is unavailable. |
| EC-3.5 | Day with a total above a high limit (for example, more than 4 hours). | The system doesn't prevent it, but highlights the day's total. |
| EC-3.6 | Deleting the active plan. | The user is left with no active plan; the system offers to choose another. |
| EC-3.7 | Deleting a published plan. | The confirmation states that the publication will also be withdrawn. |
| EC-3.8 | Failure to save a change. | The change stays on screen, marked as unsaved, and is resent. If the user tries to leave, they are warned. |

## 4. Practice session

| ID | Situation | Behavior |
|---|---|---|
| EC-4.1 | Rest day. | Notice and an offer to practice another day (FR-9.3). |
| EC-4.2 | All blocks already completed on opening. | The session opens on the summary; the user can restart blocks. |
| EC-4.3 | Block with no tools turned on. | The tools panel says so and shows where to turn them on. |
| EC-4.4 | Block with no material. | The material section doesn't appear (FR-9.10). |
| EC-4.5 | Video doesn't load. | The player area shows the failure and the option to open it on the platform. The rest of the screen works. |
| EC-4.6 | Metronome on and video playing. | Both sound, unless the user has chosen to mute the metronome during media (FR-9.17). |
| EC-4.7 | The user switches blocks with the metronome on. | The metronome keeps going and switches to the new block's tempo (FR-10.2). |
| EC-4.8 | Tab in the background or screen locked. | Timer and metronome keep the correct time (NFR-9.1, NFR-9.3). The time-up sound plays even with the tab in the background. |
| EC-4.9 | Day rolls over during the session. | The session in progress remains the one for the day it started and is saved on that day. |
| EC-4.10 | Session open in two tabs. | The most recent state wins on reopening. Tempo log entries are neither duplicated nor lost. |
| EC-4.11 | The browser blocks sound before a user action. | The first tap on start or turn on unlocks sound; if the time-up sound can't play, the visual message appears anyway. |
| EC-4.12 | The block's exercise was edited in another tab during the session. | The updated material appears when the block is reopened. |

## 5. Connection

| ID | Situation | Behavior |
|---|---|---|
| EC-5.1 | Connection drops during the practice session. | Timer, metronome, tuner, recorder, tablature, and fretboard continue. External video and audio stop. Block completions and tempo log entries are queued on the device, marked as pending, and sent when the connection returns. |
| EC-5.2 | Connection drops outside the session. | The screen shows that it is offline; what is already loaded remains readable; changes stay pending. |
| EC-5.3 | The user closes the browser with pending items. | The system warns before closing. Pending items stored on the device are sent the next time it opens. |
| EC-5.4 | Opening the product without a connection. | The product doesn't open and explains why. From wave 011, today's practice opens on a device that has opened the product before; the other screens explain that they need a connection. |

## 6. Microphone, tuner, and recorder

| ID | Situation | Behavior |
|---|---|---|
| EC-6.1 | Permission denied. | Explanation and instructions on how to allow it (FR-11.6, FR-13.7). |
| EC-6.2 | No microphone. | Specific message; the tools become unavailable. |
| EC-6.3 | Microphone disconnected during use. | The tuner returns to the waiting state. A recording in progress is stopped and what was recorded up to that point is offered to the user. |
| EC-6.4 | Noise or sound with no defined pitch. | The tuner shows no note and suggests playing one string at a time. |
| EC-6.5 | Metronome or video sounding during tuning. | The tuner warns that ambient sound may interfere. |
| EC-6.6 | Device storage full. | The recorder reports it and asks the user to delete recordings. |
| EC-6.7 | Recording reaches the maximum duration. | The recording is stopped with a notice and is available to play back (FR-13.6). |
| EC-6.8 | User opens the product on another device. | The recordings don't appear; the screen explains why (FR-13.8). |

## 7. Progress

| ID | Situation | Behavior |
|---|---|---|
| EC-7.1 | No data. | Explanation and a path to practice (FR-14.9). |
| EC-7.2 | Logged tempo above the target. | Full bar and the text "target reached". |
| EC-7.3 | Target lower than or equal to the first entry. | The bar shows full if the latest entry reaches the target, empty otherwise. |
| EC-7.4 | Latest entry lower than the first. | The bar stays empty; the numbers show the drop without judgment. |
| EC-7.5 | A single entry. | The row shows the value, the target, and "1 entry". |
| EC-7.6 | Deleted exercise with history. | Appears with the name it had, marked as deleted (FR-2.10). |
| EC-7.7 | Two sessions on the same day (current day and another day practiced via FR-9.3). | The minutes add up on the day they were practiced. See Q-17. |

## 8. Gallery

| ID | Situation | Behavior |
|---|---|---|
| EC-8.1 | Gallery with no user publications. | Shows the Team's plans and invites the user to publish. |
| EC-8.2 | Search with no results. | Message suggesting clearing filters. |
| EC-8.3 | Publication withdrawn while another user is viewing it. | On trying to copy, the system reports that the plan is no longer available. |
| EC-8.4 | Copy fails midway. | Nothing is created in the account (all-or-nothing operation); the user can try again. |
| EC-8.5 | Copying the same plan twice. | The system warns that a copy already exists and asks whether the user wants another. |
| EC-8.6 | Publication with broken video or audio links. | Whoever copies sees the same unavailable indicators (EC-2.2, EC-2.4). They can report it for a broken link. |
| EC-8.7 | Author deletes their account. | Their publications leave the gallery; copies remain with the author's name at the time of copying. |
| EC-8.8 | The author edits the plan after publishing. | The gallery shows the published snapshot; the plan indicates there are unpublished changes (FR-15.12). |
| EC-8.9 | User tries to report their own plan. | The action is not offered. |
| EC-8.10 | Report fails to be forwarded. | The reporter receives the confirmation; resending is automatic (NFR-2.5). |
| EC-8.11 | Malicious text or address in a publication. | Displayed as plain text; addresses without a secure protocol are not accepted (NFR-3.5). |

## 9. Language

| ID | Situation | Behavior |
|---|---|---|
| EC-9.1 | User text in a language different from the interface's. | Displayed as written (FR-18.4). |
| EC-9.2 | Team content not yet translated into a language. | Displayed in the available language, without leaving the screen empty. |
| EC-9.3 | Changing language with a form being edited. | What was typed is preserved. |
