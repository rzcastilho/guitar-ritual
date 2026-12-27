# Functional requirements

Requirements are grouped by area. Each one describes an observable behavior. Where the text records a decision that came from neither the design nor the interview, it carries an *[Assumption: A-n]* marker pointing to `09-assumptions-and-open-questions.md`.

Origin: **D** comes from the design, **E** comes from the interview, **P** is an assumption of this spec.

## FR-1. Access and account

| ID | Requirement | Origin |
|---|---|---|
| FR-1.1 | The sign-in screen introduces the product in a few lines and offers a single way in: "Sign in with Google". From wave 012 it also offers a one-time link by email. | D |
| FR-1.2 | The sign-in screen states that access uses a social account and that, for now, only Google is accepted (until wave 012 adds email). It also states which account data is used (name, email, photo) and links to the terms of use and the privacy policy. | D |
| FR-1.3 | When a signed-out visitor tries to open any internal screen, the system takes them to the sign-in screen and shows the restricted-area notice. | D |
| FR-1.4 | No internal screen, user data, or gallery content is visible to anyone who is not signed in. From wave 010, team plans and the community plans whose authors made them public are readable by visitors. *[Assumptions: A-1, A-26]* | P |
| FR-1.5 | On the first sign-in confirmed by the provider, the system creates the account with the name, email, and photo received. On later sign-ins, it recognizes the existing account and updates the name and photo. | E |
| FR-1.6 | After signing in, the user lands on the screen they tried to open; if there was no destination, they land on the Plan. | P |
| FR-1.7 | If the user closes the provider window before finishing, the sign-in screen shows "Sign-in canceled", states that nothing was changed, and changes the button to "Try again with Google". | D |
| FR-1.8 | If the provider does not confirm the sign-in, the sign-in screen shows "Couldn't sign in", advises checking the connection and trying again, and changes the button to "Try again with Google". | D |
| FR-1.9 | Every internal screen shows, at the top, the account menu with the user's photo and name. When open, the menu shows photo, name, email, the provider used, and the actions "Sign out" and "Delete account". | D, P |
| FR-1.10 | "Sign out" ends the sign-in session on this device and goes to the sign-in screen. | D |
| FR-1.11 | "Delete account" explains what will be erased (exercises, plans, history, gallery publications), asks for explicit confirmation and, once confirmed, erases the data and ends the session. Copies that other users made of published plans are not affected. *[Assumption: A-2]* | P |
| FR-1.12 | The account menu closes when the button is pressed again, on a click outside it, and with the Esc key. | P |
| FR-1.14 | Through the account menu, the user gets a copy of their own data: exercises, plans, tempo log entries, and completed sessions. *[Assumption: A-22]* | P |
| FR-1.13 | The main menu of internal screens has five destinations: Plan, Practice, Exercises, Gallery, and Progress. The current destination is highlighted. | D, E |

## FR-2. Exercise library

| ID | Requirement | Origin |
|---|---|---|
| FR-2.1 | The exercise list shows the user's exercises and the team's template exercises, each labeled "your exercise" or "template". | D |
| FR-2.2 | Each item shows name, category, default duration, starting and target tempo, and a summary of the attached material (number of videos, number of audio files, tablature, fretboard) or "Instructions only". | D |
| FR-2.3 | Categories are fixed: Warm-up, Technique, Theory, Repertoire, Improvisation, Ear training. Each category has a color and is always shown with its name. | D |
| FR-2.4 | The user searches by name and filters by category. The list states how many exercises it is showing out of the total. With no results, it shows a message suggesting clearing the filter or creating an exercise. | D |
| FR-2.5 | The user edits one of their exercises from the list; the editor opens with the exercise's data. | D |
| FR-2.6 | "New exercise" opens an empty editor. | D |
| FR-2.7 | "Customize" on a template exercise opens the editor with the template's data; on save, the system creates a user exercise and the template stays unchanged. | D |
| FR-2.8 | The user deletes one of their exercises in two steps: press "Delete" and confirm. Template exercises cannot be deleted. | D |
| FR-2.9 | Deleting an exercise used in blocks of any plan requires a confirmation stating how many blocks it appears in. Once the deletion is confirmed, those blocks are removed from the plans. *[Assumption: A-3]* | P |
| FR-2.10 | The tempo history of a deleted exercise is kept on the Progress screen, identified by the name the exercise had. *[Assumption: A-4]* | P |

## FR-3. Exercise editor: general information

| ID | Requirement | Origin |
|---|---|---|
| FR-3.1 | The exercise has a required name. | D |
| FR-3.2 | The exercise belongs to exactly one category. | D |
| FR-3.3 | The exercise has a default duration in minutes, adjustable in steps of 5, from 5 to 120. | D |
| FR-3.4 | The exercise has a starting tempo and a target tempo in beats per minute, from 40 to 240. | D |
| FR-3.5 | The exercise has a free-text field for instructions and points of attention. | D |
| FR-3.6 | Videos, audio, tablature, and fretboard are optional and independent of one another. | D |
| FR-3.7 | A summary panel shows how the exercise appears in the plan (category, name, duration, tempos) and the attached material (number of video clips, number of audio files, tablature status, fretboard description). | D |
| FR-3.8 | "Save" stores the exercise in the library and confirms on screen, with a way back to the list. | D |
| FR-3.9 | Saving without a name is rejected with a message next to the field. | D |
| FR-3.10 | When trying to leave the editor with unsaved changes, the system asks for confirmation. | P |
| FR-3.11 | Saving an edit to an exercise updates the material shown in every block that uses it. Each block's duration, tempos, tools, and notes do not change. | P |
| FR-3.12 | Two exercises of the same user may have the same name; the system warns about the duplicate on save without blocking it. *[Assumption: A-5]* | P |

## FR-4. Exercise editor: video clips

| ID | Requirement | Origin |
|---|---|---|
| FR-4.1 | The user adds a clip by entering a YouTube video link, the start, the end and, optionally, a name for the clip. | D |
| FR-4.2 | Start and end are entered in minutes and seconds (for example 2:15). An empty start counts as zero. | D |
| FR-4.3 | The system rejects the clip, with a specific message, when the link is not recognized as a YouTube video, when a time is not in the expected format, or when the end does not come after the start. | D |
| FR-4.4 | An exercise can have several clips, from the same video or from different videos. Each clip appears in the list with the video thumbnail, name, interval, and duration. | D |
| FR-4.5 | Each clip has the "Loop clip" option, which defines whether playback returns to the start on reaching the end. | D |
| FR-4.6 | The user removes a clip from the list. | D |
| FR-4.7 | The user previews the clip in the editor, in the same player as the session. | P |
| FR-4.8 | A clip without a name gets a numbered default name. | D |

## FR-5. Exercise editor: audio

| ID | Requirement | Origin |
|---|---|---|
| FR-5.1 | The user adds audio by entering the link to an external audio file and, optionally, start, end, and name. The system does not accept audio file uploads. | E |
| FR-5.2 | Without start and end, the whole audio is used. With only a start, it is used from that point on. | D |
| FR-5.3 | The system rejects, with a specific message, an address that is not a complete, secure link, a time in the wrong format, or an end that does not come after the start. | D |
| FR-5.4 | Each audio has a type: "Backing track" or "Reference". The user toggles the type in the list. | D |
| FR-5.5 | Each audio appears in the list with name, source (the link's domain), and interval, and can be removed. Audio without a name gets the domain as its name. | D |
| FR-5.6 | When the link points directly to a playable audio file, the system plays it in an embedded player that respects start and end. When it cannot play it, it offers to open the link in another tab. *[Assumption: A-6]* | P |

## FR-6. Exercise editor: tablature

| ID | Requirement | Origin |
|---|---|---|
| FR-6.1 | The tablature is a graphical six-string staff (as many lines as the instrument has strings, from wave 014), divided into measures, with the beat count above the staff. | D |
| FR-6.2 | The user chooses the time signature: 4/4, 3/4, or 6/8. In 4/4 each measure has 16 positions; in 3/4 and 6/8, 12 positions. | D |
| FR-6.3 | The user chooses the tuning: Standard, Drop D, or Half-step down. Wave 014 adds more ready tunings and custom ones. The string names on the staff follow the tuning. | D |
| FR-6.4 | The chosen tuning also applies to the fretboard of the same exercise. | D |
| FR-6.5 | The user selects a position by clicking on the string and the point in the measure. The selected position is highlighted and described in text (string, measure, position, fret). | D |
| FR-6.6 | The user enters the fret with the on-screen number pad or the physical keyboard. Frets range from 0 to 24; two digits are accepted in sequence. *[Assumption: A-21]* | D |
| FR-6.7 | The arrow keys move the selection between positions and strings. Backspace and Delete erase the selected note. | D |
| FR-6.8 | The user marks a technique on the selected note: hammer-on, pull-off, slide, bend, or vibrato. The mark appears next to the number. Marking the same technique again removes it. | D |
| FR-6.9 | The user marks a note as muted, shown as "x" in place of the number. | D |
| FR-6.10 | The user adds a measure at the end and removes the last measure. Removing erases the notes in that measure. The minimum is one measure. | D |
| FR-6.11 | "Clear" erases all notes and keeps the measures. | D |
| FR-6.12 | The staff wraps to a new line every two measures and scrolls horizontally on narrow screens. | D |
| FR-6.13 | Changing the time signature rearranges the positions; notes that end up past the last measure are no longer displayed and are discarded on save. The system warns before changing when this will happen. | P |

## FR-7. Exercise editor: guitar fretboard

The fretboard defines what the "Fretboard & scales" tool shows during practice.

### Content

| ID | Requirement | Origin |
|---|---|---|
| FR-7.1 | The user chooses what to show: scale, chord or arpeggio, scale with chord in layers, or manual drawing. | D |
| FR-7.2 | The user chooses the root among the twelve notes. | D |
| FR-7.3 | For a scale, the user chooses among: major, Dorian, Phrygian, Lydian, Mixolydian, natural minor, Locrian, harmonic minor, melodic minor, minor pentatonic, major pentatonic, and blues. | D |
| FR-7.4 | For a chord or arpeggio, the user chooses among: major, minor, diminished, augmented, sus2, sus4, major seventh, dominant seventh, minor seventh, half-diminished, diminished seventh, minor-major seventh, major sixth, minor sixth, add nine, and dominant ninth. | D |
| FR-7.5 | In layers, the user chooses the scale, the scale root, the chord, and the chord root. The chord notes appear in the foreground; the other scale notes appear smaller and faded. | D |
| FR-7.6 | In layers, degrees are counted from the chord root. | D |

### Degrees

| ID | Requirement | Origin |
|---|---|---|
| FR-7.7 | A grid shows the twelve intervals from the root, with two actions per interval: show and highlight. | D |
| FR-7.8 | Intervals that belong to the chosen scale or chord are always shown and identified as such. | D |
| FR-7.9 | The user adds any interval that does not belong to the scale or chord; it is then shown and identified as extra. | D |
| FR-7.10 | The user highlights any shown interval. Highlighted root, thirds, fifths, and sevenths have their own colors; other highlighted intervals share one color. The root is always highlighted. | D |
| FR-7.11 | Shortcuts highlight at once the thirds, fifths, or sevenths present, highlight all degrees, or clear extras and highlights. | D |
| FR-7.12 | When the drawing has no seventh, a shortcut adds and highlights one: a minor seventh when the third is minor, a major seventh otherwise. | D |

### Region and display

| ID | Requirement | Origin |
|---|---|---|
| FR-7.13 | The user chooses the region: whole neck (frets 0 to 17), a fret range, a CAGED shape, or a position by notes per string. | D |
| FR-7.14 | In fret range, the user sets the first and last fret. | D |
| FR-7.15 | In CAGED, the user chooses the shape (C, A, G, E, or D) and the system shows the corresponding region around the root, stating the frets covered. | D |
| FR-7.16 | In notes per string, the user chooses the position. Seven-note scales use three notes per string; pentatonics use two. The option is unavailable for chords and for the blues scale. | D |
| FR-7.17 | The user turns each of the six strings on and off; strings turned off get no notes and appear faded. | D |
| FR-7.18 | The user chooses the text inside the notes: interval, note name, or none. | D |
| FR-7.19 | The user mirrors the fretboard for left-handed players. | D |
| FR-7.20 | A legend below the fretboard lists the mark types present. A status line states how the drawing will be identified during practice and how many notes it has. | D |

### Manual drawing

| ID | Requirement | Origin |
|---|---|---|
| FR-7.21 | In manual mode, the user chooses the mark type (note, root, third, fifth, seventh, highlight) and clicks frets to apply it. Clicking with the same mark removes the note. | D |
| FR-7.22 | The user names the manual drawing, can start from the previous automatic configuration, and can clear the fretboard. | D |
| FR-7.23 | When an exercise is reopened, the editor restores the full fretboard configuration, not just the resulting drawing. | D |

## FR-8. Study plan

### Plans

| ID | Requirement | Origin |
|---|---|---|
| FR-8.1 | The user can have several plans. At most as many are active as the account's tier allows (3 on Pro, 1 on Free); the active plans are practiced as one session. *[Assumption: A-7]* | P |
| FR-8.2 | With no plans, the Plan screen shows two paths: choose a ready-made plan in the gallery or create an empty plan. | P |
| FR-8.3 | The user creates, renames, duplicates, and deletes plans. Deleting asks for confirmation. | P |
| FR-8.4 | The user sees the list of their plans, indicating which one is active and which are published, and switches the active plan. | P |

### Week and blocks

| ID | Requirement | Origin |
|---|---|---|
| FR-8.5 | The plan is a seven-day week, Monday to Sunday, that repeats. | D |
| FR-8.6 | The current day, in the user's time zone, is marked as today. *[Assumption: A-17]* | D |
| FR-8.7 | The screen shows the week's total minutes, the number of study days, and each day's total, updated on every change. | D |
| FR-8.8 | The user selects a day; the selected day is where new blocks go. | D |
| FR-8.9 | Activating an exercise from the library creates a block at the end of the selected day and selects that block. | D |
| FR-8.10 | The library next to the week has search by name, a category filter, and a shortcut to create an exercise. | D |
| FR-8.11 | The selected block shows category, day, and exercise name, and lets the user adjust duration (5 to 120 minutes), starting tempo, and target tempo (40 to 240). | D |
| FR-8.12 | The block's duration and tempos start with the exercise defaults. Changing them on the block applies only to that block. The screen explains this rule. | D |
| FR-8.13 | Per block, the user turns on the tools available during practice: metronome, tuner, fretboard & scales, recorder. | D |
| FR-8.14 | The user writes notes per block. Each block has its own. | D |
| FR-8.15 | The user moves the block up and down within the day. | D |
| FR-8.16 | The user moves the block to the previous or next day; the block goes to the end of the destination day. | D |
| FR-8.17 | The user duplicates the block; the copy goes right below and becomes the selected one. | D |
| FR-8.18 | The user removes the block. | D |
| FR-8.19 | A day without blocks appears as a rest day. | D |
| FR-8.20 | The same exercise can appear in several blocks, on the same day or on different days. | D |
| FR-8.21 | Every change to the plan is stored without a save action. | D |
| FR-8.22 | "Practice today" goes to the current day's session. | D |

## FR-9. Practice session

### Structure

| ID | Requirement | Origin |
|---|---|---|
| FR-9.1 | The session is made up of the current day's blocks in the active plan, in plan order. | D |
| FR-9.2 | The header shows the day, the number of blocks, the total minutes, and a progress bar with the minutes of completed blocks over the total. | D |
| FR-9.3 | If the current day has no blocks, the session states that it is a rest day and offers to practice the blocks of another day of the week. *[Assumption: A-8]* | P |
| FR-9.4 | The block list shows, for each block, name, category, duration, and status: pending, in progress, or completed. The user selects any block. | D |
| FR-9.5 | The block in focus shows category, duration, name, exercise instructions and, if any, the block notes. | D |

### Timer

| ID | Requirement | Origin |
|---|---|---|
| FR-9.6 | Each block has a countdown timer that starts at the block's duration. The user starts and pauses it. Switching blocks pauses the timer and preserves the remaining time. | D |
| FR-9.7 | "Restart timer" returns the block's time to its initial duration and marks it as not completed. | D |
| FR-9.8 | When the time reaches zero, the system plays a sound and shows a message offering to complete the block or restart the timer. | D |
| FR-9.9 | "Complete block" marks the block as completed and moves to the next one. The user can complete it before time runs out and can go to another block without completing the current one. | D |

### Exercise material

| ID | Requirement | Origin |
|---|---|---|
| FR-9.10 | The material section appears when the block's exercise has tablature, video, or audio. | D |
| FR-9.11 | The tablature appears in read-only mode, with time signature, tuning, count, and techniques as written. | D |
| FR-9.12 | Video clips appear in an embedded player. The user chooses the clip; playback starts at the clip's start and stops at its end. | D, E |
| FR-9.13 | The player shows the position within the clip and offers: play and pause, return to the start of the clip, loop the clip, and speed of 0.5×, 0.75×, or 1×. | D |
| FR-9.14 | "Loop clip" starts as defined in the exercise and can be changed during practice without changing the exercise. | D |
| FR-9.15 | The player offers to open the video on YouTube at the clip's start point. | D |
| FR-9.16 | Audio appears with name, type, and interval. Playable audio plays in an embedded player; the rest opens in another tab. | D, P |
| FR-9.17 | The metronome sound can be muted automatically while a video or audio plays; the option is the user's. *[Assumption: A-9]* | P |

### Wrap-up

| ID | Requirement | Origin |
|---|---|---|
| FR-9.18 | Once the last pending block is completed, the system shows the session summary: blocks, minutes, and tempos logged that day, with paths to Progress and to the Plan. | D |
| FR-9.19 | The system stores the completed session with date, minutes, and number of blocks. | D |
| FR-9.20 | The state of the day's session (completed blocks, remaining time of each block) is preserved if the user leaves and returns on the same day. On the next day, the session starts from scratch. | P |
| FR-9.21 | Changing the plan during a session in progress is reflected in the session when it is reopened: new blocks come in as pending; removed blocks drop out. | P |

## FR-10. Metronome

| ID | Requirement | Origin |
|---|---|---|
| FR-10.1 | The metronome shows the current tempo and lets the user adjust it in steps of 1 and 5, between 40 and 240. | D |
| FR-10.2 | When a block is opened, the tempo starts at the last clean tempo logged for the exercise; with no log entry, it starts at the block's starting tempo. The screen states where the value came from and what the target is. | D |
| FR-10.3 | The user turns the metronome on and off. When on, it clicks once per beat, with a distinct sound on the first beat of the measure, and lights an indicator per beat. | D |
| FR-10.4 | The user chooses the time signature: 2/4, 3/4, 4/4, or 6/8. | D |
| FR-10.5 | The user sets the tempo by pressing the tap button at the desired pace. | D |
| FR-10.6 | The metronome is independent of the timer: it can play with the timer stopped and vice versa. | D |

## FR-11. Tuner

| ID | Requirement | Origin |
|---|---|---|
| FR-11.1 | Before requesting microphone access, the system explains what it is for. | P |
| FR-11.2 | With the microphone allowed, the tuner shows the detected note, the frequency, and the deviation from the nearest note, with a needle that stays centered when the string is in tune. | D, E |
| FR-11.3 | The user can choose the string they are tuning; the tuner then compares against that string's note. | D |
| FR-11.4 | Reference notes follow the tuning set in the block's exercise. | P |
| FR-11.5 | The tuner also indicates the in-tune state in text, not only through the needle position. | P |
| FR-11.6 | With no microphone or with permission denied, the tuner shows the reason and how to fix it. The rest of the session remains available. | P |

## FR-12. Fretboard & scales during practice

| ID | Requirement | Origin |
|---|---|---|
| FR-12.1 | The tool shows the drawing defined in the exercise, with the same colors, text, orientation, and legend. | D |
| FR-12.2 | The fretboard is cropped to the region of the frets used, with at least five frets, and states the frets shown. | D |
| FR-12.3 | When the exercise has no drawing, the tool says so and leads to editing the exercise. *[Assumption: A-10]* | P |

## FR-13. Recorder

| ID | Requirement | Origin |
|---|---|---|
| FR-13.1 | With the microphone allowed, the user starts and stops a recording. While recording, the screen indicates that it is recording and the elapsed time. | D, E |
| FR-13.2 | Once the recording stops, the user listens to it on the same screen. | E |
| FR-13.3 | The user keeps or discards each recording. | P |
| FR-13.4 | Kept recordings are associated with the exercise, with date and time, and can be played and deleted in future sessions on this same device. | E, P |
| FR-13.5 | Recordings are stored only on the user's device. The system does not receive them, publish them, or include them in plan copies. *[Assumption: A-11]* | P |
| FR-13.6 | Each recording has a maximum duration, and the user is warned on reaching it. *[Assumption: A-12]* | P |
| FR-13.7 | With no microphone or with permission denied, the recorder shows the reason and how to fix it. | P |
| FR-13.8 | The screen states that recordings exist only on this device and may be lost if the browser data is cleared. | P |

## FR-14. Tempo log and progress

| ID | Requirement | Origin |
|---|---|---|
| FR-14.1 | In each block, the user logs the metronome's current tempo as a clean tempo. The log entry stores exercise, tempo, date, and time. | D |
| FR-14.2 | The block shows the exercise's previous log entries, from oldest to newest, with dates. | D |
| FR-14.3 | The user deletes a log entry made by mistake. | P |
| FR-14.4 | Log entries belong to the exercise, not to the block: the same exercise in different blocks shares the history. | D |
| FR-14.5 | The Progress screen is in the main menu. | D |
| FR-14.6 | The screen shows three numbers for the current week: minutes in completed sessions, completed sessions, and tempos logged. | D |
| FR-14.7 | The screen shows minutes per day for the current week, Monday to Sunday, with the current day highlighted and each day's exact value available on hover or focus. | D |
| FR-14.8 | For each exercise with log entries, the screen shows the latest tempo, the target, the first tempo, the number of entries, how far is left to the target, and a bar representing the path from the first entry to the target. A reached target is indicated in text. | D |
| FR-14.9 | With no data, the screen explains how data appears and leads to practice. | D |
| FR-14.10 | The user views previous weeks. *[Assumption: A-13]* | P |
| FR-14.11 | The target used in FR-14.8 is that of the exercise's most recent block in the active plan; with no block, the exercise's default target. | P |

## FR-15. Public gallery

### Publish

| ID | Requirement | Origin |
|---|---|---|
| FR-15.1 | The user publishes one of their plans that has at least one block. | E |
| FR-15.2 | When publishing, they enter title, description, level (Beginner, Intermediate, Advanced), and topics. *[Assumption: A-20]* | P |
| FR-15.3 | Before confirming, the system shows what becomes public: the week with its blocks, the full exercises (instructions, video and audio links, tablature, fretboard), and the author's display name. Block notes, tempo history, recordings, and email are not published. | E, P |
| FR-15.4 | Once confirmed, the publication appears in the gallery for all signed-in users and, from wave 010, for visitors. The confirmation says so. | E |
| FR-15.12 | The author updates the publication with the plan's current state. Until they do, the gallery shows the state as of the last publication. *[Assumption: A-19]* | P |
| FR-15.13 | The author withdraws the publication from the gallery at any time. | P |

### Find and copy

| ID | Requirement | Origin |
|---|---|---|
| FR-15.5 | The gallery lists publications with title, author, level, topics, study days per week, and minutes per week. The user searches text in the title and description. | E, P |
| FR-15.6 | The user filters by level and topic and separates team plans from user plans. | P |
| FR-15.7 | Opening a publication shows the week and the exercises in read-only mode, including videos, audio, tablature, and fretboard. | P |
| FR-15.8 | The gallery sorts publications from newest to oldest. *[Assumption: A-14]* | P |
| FR-15.9 | "Copy to my account" creates, in the user's account, a plan and a copy of each exercise used, with all material. | E |
| FR-15.10 | If the user already has an exercise with the same name as a copied one, both are kept and the copied one gets a mark in its name identifying its origin. | P |
| FR-15.11 | After copying, the system asks whether the copied plan should become the active plan. | P |
| FR-15.14 | The copy is independent: changes to or withdrawal of the original do not affect it, and changes to the copy do not affect the original. *[Assumption: A-25]* | P |
| FR-15.15 | The copied plan records which publication and which author it came from, and shows that origin to the copy's owner. | P |
| FR-15.16 | In the gallery, the user does not see their own plans as if they were someone else's: they appear identified as their own. | P |

## FR-16. Team content

| ID | Requirement | Origin |
|---|---|---|
| FR-16.1 | The product ships with template exercises, visible in every user's library, that cannot be edited or deleted, only customized (FR-2.7). | D |
| FR-16.2 | The product ships with ready-made plans, shown in the gallery in their own area and identified as from the team. | E |
| FR-16.3 | Ready-made plans are copied like any publication (FR-15.9). | E |
| FR-16.4 | Team content exists in Portuguese and English and is shown in the interface language. | E, P |
| FR-16.5 | Team content is loaded and updated outside the product's screens. Updates do not change copies already made. | E, P |

## FR-17. Reports

| ID | Requirement | Origin |
|---|---|---|
| FR-17.1 | Every user publication in the gallery has the "Report" action. | E |
| FR-17.2 | The reporter chooses a reason (inappropriate content, copyright infringement, broken or malicious link, other) and can write a comment. | P |
| FR-17.3 | The system confirms receipt to the reporter. | P |
| FR-17.4 | The system forwards each report to the team through an external channel, with the publication, the author, the reason, the comment, and the reporter. | E |
| FR-17.5 | The same user cannot report the same publication more than once; the action then indicates that the report has already been made. | P |
| FR-17.6 | The team withdraws a publication from the gallery outside the product's screens. The withdrawal takes effect immediately. | E |
| FR-17.7 | The author of a publication withdrawn by the team sees that information next to the plan and cannot republish it without changing it. *[Assumption: A-15]* | P |
| FR-17.8 | A reported publication remains visible until the team decides. *[Assumption: A-16]* | P |

## FR-18. Language

| ID | Requirement | Origin |
|---|---|---|
| FR-18.1 | The interface is available in Portuguese and English. | E |
| FR-18.2 | On first access, the language follows the browser preference; if it is neither of the two, English is used. | P |
| FR-18.3 | The user changes the language in the account menu; the choice is stored in the account. | P |
| FR-18.4 | User-created content (names, instructions, descriptions) is not translated and appears as written. | P |
| FR-18.5 | Note names in letter notation (C, D, E...) and intervals (1, ♭3, 5...) are the same in both languages. Names of scales, chords, categories, and days of the week are translated. | P |
