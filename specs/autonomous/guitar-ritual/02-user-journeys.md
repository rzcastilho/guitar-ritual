# User journeys

Each journey lists the main steps, decision points, and alternative paths. The identifiers in parentheses point to `03-functional-requirements.md`.

## J-1. First access and sign-in

**Persona:** all. **Trigger:** the user opens any product address without being signed in.

1. The system shows the sign-in screen with a short product introduction and the "Sign in with Google" button (FR-1.1).
2. If the user arrived through an internal address, the screen notes that the area is only for signed-in users (FR-1.3).
3. The user activates the button. The provider asks to confirm the account.
4. The provider confirms the identity. The system creates the account on first access, with name, email, and photo (FR-1.5).
5. The system takes the user to the destination: the address they tried to open or, if there is none, the Plan (FR-1.6).

**Alternative paths**

- **4a. The user closes the provider window.** The sign-in screen shows "Sign-in canceled" and the button changes to "Try again with Google" (FR-1.7).
- **4b. The provider does not confirm access.** The screen shows "Couldn't sign in" with guidance to try again (FR-1.8).
- **5a. First access with no plan.** The Plan shows the empty state with two paths: start from a ready-made plan or build from scratch (FR-8.2).

```mermaid
flowchart TD
    A[Opens the product] --> B{Signed in?}
    B -- yes --> F[Requested destination or Plan]
    B -- no --> C[Sign-in screen]
    C --> D[Sign in with Google]
    D --> E{Result}
    E -- confirmed --> F
    E -- canceled --> C1[Notice: sign-in canceled] --> C
    E -- failed --> C2[Notice: couldn't sign in] --> C
```

## J-2. Start from a ready-made plan

**Persona:** P-1. **Trigger:** the user has no plan or wants to switch routines.

1. The user opens the gallery and picks the team plans tab (FR-16.2).
2. She filters by level and reads the description: days per week, minutes per day, topics (FR-15.5, FR-15.6).
3. She opens a plan and sees the full week, block by block, without being able to edit (FR-15.7).
4. She activates "Copy to my account". The system copies the plan and all the exercises it uses (FR-15.9).
5. The system asks whether the copied plan should become the active plan (FR-15.11).
6. The user confirms and goes on to "Practice today".

**Alternative paths**

- **4a. She already has an exercise with the same name.** The system keeps both and distinguishes the copied one by name (FR-15.10).
- **5a. She doesn't want to switch plans now.** The copied plan is kept in the plan list, inactive (FR-8.4).

## J-3. Create a complete exercise

**Persona:** P-2, P-3. **Trigger:** the user wants to turn a piece of material into an exercise.

1. In the exercise list, activates "New exercise" (FR-2.6).
2. Fills in name, category, default duration, starting and target tempo, and instructions (FR-3.1 to FR-3.5).
3. Pastes a YouTube video link, enters the clip's start, end, and name, and adds it. Repeats for other clips (FR-4.1 to FR-4.6).
4. Enters a backing audio link, with optional start and end, and chooses the type: backing track or reference (FR-5.1 to FR-5.5).
5. Writes the tablature: chooses time signature and tuning, clicks the string and position, types the fret, marks techniques (FR-6.1 to FR-6.12).
6. Configures the fretboard: chooses a scale, a chord, or both; root; degrees to highlight; fretboard region (FR-7.1 to FR-7.20).
7. Checks the side summary, which shows how the exercise appears in the plan and what material it has (FR-3.7).
8. Saves. The exercise goes into the library (FR-3.8).

**Alternative paths**

- **3a. Unrecognized link, invalid times, or end before start.** The form shows the specific message and does not add the clip (FR-4.3).
- **8a. Empty name.** The system asks for the name and does not save (FR-3.9).
- **8b. The user leaves without saving.** The system warns that there are unsaved changes (FR-3.10).
- **Any step from 3 to 6 is optional.** An exercise with only a name and instructions is valid (FR-3.6).

## J-4. Build the weekly plan

**Persona:** P-2, P-3. **Trigger:** start of a study cycle.

1. The user opens the Plan. The week appears from Monday to Sunday, with today marked (FR-8.5, FR-8.6).
2. Selects a day. Searches or filters the library and activates an exercise; the system creates a block at the end of that day (FR-8.8, FR-8.9).
3. Selects the block and adjusts duration, starting and target tempo; turns on the tools they want to see during practice; writes notes (FR-8.11 to FR-8.14).
4. Reorders blocks, moves them to another day, duplicates or removes them (FR-8.15 to FR-8.18).
5. Follows the week's total and each day's total while building (FR-8.7).
6. Days without blocks appear as rest days (FR-8.19).

**Decision point:** the block's values start out equal to the exercise defaults. Changing them in the block does not change the exercise or the other blocks (FR-8.12).

## J-5. Practice the day's session

**Persona:** all. **Trigger:** "Practice today" in the Plan or "Practice" in the menu.

1. The system builds the session from the current day's blocks, in plan order, and shows blocks, minutes, and progress (FR-9.1, FR-9.2).
2. The first pending block is in focus: category, name, instructions, block notes, and a timer set to the block's duration (FR-9.4, FR-9.5).
3. The user consults the material: tablature, video clip in the embedded player, backing audio (FR-9.10 to FR-9.16).
4. Turns on the metronome, which is already at the last clean tempo logged for the exercise (FR-10.2).
5. Starts the timer and practices. Can pause and resume (FR-9.6).
6. When playing cleanly, logs the current tempo (FR-14.1).
7. When time runs out, the system alerts with a sound and a message (FR-9.8).
8. The user completes the block. The system advances to the next pending one (FR-9.9).
9. On completing the last block, the system shows the session summary and saves the session as completed (FR-9.18, FR-9.19).

**Alternative paths**

- **1a. Today is a rest day.** The system says so and offers to practice another day's blocks (FR-9.3).
- **5a. The user wants more time.** Restarts the block's timer (FR-9.7).
- **8a. Wants to skip a block.** Moves to the next one without completing it; the block stays pending (FR-9.9).
- **9a. Leaves before finishing.** The state of the day's session is saved; on returning the same day, it continues where it left off (FR-9.20).

```mermaid
stateDiagram-v2
    [*] --> Pending
    Pending --> InProgress: user selects the block
    InProgress --> InProgress: start, pause, restart timer
    InProgress --> Pending: user goes to another block
    InProgress --> Completed: complete block
    Completed --> InProgress: restart timer
    Completed --> [*]
```

## J-6. Track progress

**Persona:** all. **Trigger:** end of a session or access through the menu.

1. The user opens Progress (FR-14.5).
2. Sees minutes studied in the week, completed sessions, and logged tempos (FR-14.6).
3. Sees minutes per day, Monday to Sunday, with the current day highlighted (FR-14.7).
4. Sees, per exercise, the first and last clean tempo, the target, and how far there is to go (FR-14.8).
5. Decides to adjust the plan: raises a block's target or swaps the exercise.

**Alternative path:** with no sessions or log entries, the screen explains how the data appears and leads to practice (FR-14.9).

## J-7. Publish a plan to the gallery

**Persona:** P-4. **Trigger:** the user wants to share a plan.

1. In the Plan, activates "Publish to gallery" (FR-15.1).
2. Enters title, description, level, and topics (FR-15.2).
3. The system shows what becomes public: the blocks, the complete exercises with video and audio links, tablature and fretboard, and the author's display name. Personal block notes and tempo history are not published (FR-15.3).
4. The user confirms. The plan appears in the gallery (FR-15.4).

**Alternative paths**

- **3a. The plan has no blocks.** The system does not allow publishing (FR-15.1).
- **After publishing.** The author can update the publication with the plan's current state or withdraw it from the gallery (FR-15.12, FR-15.13).

## J-8. Find and copy someone else's plan

**Persona:** P-1, P-2. **Trigger:** looking for a new routine.

1. The user opens the gallery, searches by text, and filters by level and topic (FR-15.5, FR-15.6).
2. Opens a plan to see the week and the exercises, without editing (FR-15.7).
3. Copies it to their account (FR-15.9). The copy is independent of the original (FR-15.14).
4. Decides whether the copied plan becomes the active one (FR-15.11).

Continues in J-5.

## J-9. Report a plan

**Persona:** all. **Trigger:** the user finds a plan in the gallery that is inappropriate or links to content that should not be distributed.

1. On the plan's page, activates "Report" (FR-17.1).
2. Chooses the reason and may write a comment (FR-17.2).
3. The system confirms receipt and forwards the report to the team through an external channel (FR-17.3, FR-17.4).
4. The team reviews it and, if warranted, removes the plan from the gallery outside the product (FR-17.6).
5. The author of the removed plan sees, on the plan itself, that the publication was withdrawn by the team (FR-17.7).

## J-10. Use the tuner and recorder for the first time

**Persona:** all. **Trigger:** the user opens the tuner or the recorder in a block that has that tool turned on.

1. The system explains why it needs the microphone before asking for permission (FR-11.1).
2. The user grants it. The tuner shows the detected note and the deviation; the recorder is ready to record (FR-11.2, FR-13.1).
3. In the recorder, the user records a passage, listens, and decides to keep or discard it (FR-13.2 to FR-13.4).

**Alternative path:** permission denied or no microphone. The tool shows the reason and how to fix it; the rest of the session is unaffected (FR-11.6, FR-13.7).

## J-11. Sign out and close the account

1. The user opens the account menu, which shows photo, name, and email, and activates "Sign out". The system ends the sign-in session and returns to the sign-in screen (FR-1.9, FR-1.10).
2. To close the account, activates "Delete account" in the menu, reads what will be erased, and confirms (FR-1.11).
