# Personas and jobs to be done

All personas use the same product with the same permissions. There are no distinct access profiles in the first version. The personas are usage descriptions created for this specification from the audience defined in the interview; they do not come from user research.

## 1. Primary personas

### P-1. The beginner

**Who she is.** Started playing less than a year ago. Learns from free videos and has no teacher.

**Context.** Studies 15 to 30 minutes a day, at irregular times, often on a phone propped on a shelf.

**What she wants.** To know what to study today without having to decide. To understand what each exercise develops.

**What gets in her way.** She doesn't know the vocabulary (CAGED, triad, target tempo). She gives up when a tool demands a lot of setup before first use.

**What the product must guarantee.** An entry path that doesn't go through creating exercises: copy a ready-made plan from the team and practice the same day.

### P-2. The self-taught intermediate player

**Who he is.** Has been playing for a few years. Studies with a method (book and video), recorded courses, and transcriptions.

**Context.** Sessions of 45 to 60 minutes, four to six days a week, on a computer.

**What he wants.** To turn the material he already has into a weekly routine with rotating topics. To open each video exactly at the clip that matters. To raise the tempo methodically.

**What gets in his way.** He wastes time at the start of each exercise hunting for the point in the video and the tempo where he left off.

**What the product must guarantee.** Exercises with a video clip, tablature, and fretboard diagram; the metronome already set to the last clean tempo.

This is the persona the design took as its main reference.

### P-3. The advanced or professional player

**Who she is.** Plays professionally or studies at an advanced level. Has her own material and exact tempo goals.

**Context.** Long sessions with several technique and repertoire blocks. Uses alternate tunings, and left-handed players exist in this group as in any other.

**What she wants.** Fine control: which degrees to highlight on the fretboard, the metronome's time signature, video speed, recording to listen back later.

**What gets in her way.** Tools that oversimplify and don't allow configuration.

**What the product must guarantee.** Full configuration of the fretboard and tablature, without forcing those who don't need it to go through it.

### P-4. The sharer

**Who they are.** Any of the personas above at the moment they publish a plan to the gallery. Could be a self-taught player proud of their routine or someone who teaches informally.

**What they want.** To publish the plan with little effort and know that whoever copies it gets everything: blocks, exercises, videos, audio links, tablature, and fretboard.

**What the product must guarantee.** Publication in a few steps, with a clear notice of what becomes public, and the ability to withdraw the plan from the gallery.

## 2. Secondary personas

### P-5. The product team

Has no screens of its own inside the product in the first version. Acts in two areas:

- **Content.** Prepares the template exercises and ready-made plans, loaded into the product outside the user interface.
- **Reports.** Receives reports about gallery plans through an external channel and removes anything inappropriate, also outside the interface.

The absence of screens for the team is an interview decision and is recorded as a risk in `09-assumptions-and-open-questions.md` (Q-1).

## 3. Jobs to be done

Priority: **A** essential in the first version, **B** important, **C** nice to have.

| ID | When... | I want to... | so that... | Personas | Priority |
|---|---|---|---|---|---|
| JTBD-1 | I sit down to study | know what to practice today and for how long | I don't spend study time deciding | all | A |
| JTBD-2 | I start an exercise | have video, tablature, fretboard, and metronome ready on one screen | I practice instead of looking for material | P-2, P-3 | A |
| JTBD-3 | I can play cleanly at a tempo | log that tempo | I start from the right point next time and see my progress | P-2, P-3 | A |
| JTBD-4 | I plan the week | spread exercises across the days with a set duration | I balance technique, theory, and repertoire | P-2, P-3 | A |
| JTBD-5 | I don't know how to build a routine | start from a ready-made plan | I can practice on day one | P-1 | A |
| JTBD-6 | I find a useful clip in a video | save the exact interval inside an exercise | I can go back to it without searching | P-2, P-3 | A |
| JTBD-7 | I study a scale or arpeggio | see the notes on the fretboard, with the degrees that matter highlighted | I understand the shape, not just memorize it | all | B |
| JTBD-8 | I finish the week | see how much I studied and what improved | I stay motivated and adjust the plan | all | B |
| JTBD-9 | I have a plan that works | publish it for other people | I help those who study the same topic | P-4 | B |
| JTBD-10 | I'm looking for a new routine | find and copy someone else's plan | I don't start from scratch | P-1, P-2 | B |
| JTBD-11 | I play a passage | record and listen | I catch mistakes I don't notice while playing | P-3 | C |
| JTBD-12 | I pick up the guitar | tune without leaving the screen | I start studying in tune | all | C |

## 4. Edge users

| Case | What changes |
|---|---|
| Left-handed players | The fretboard diagram can be mirrored per exercise (FR-7.19). |
| Phone use | All screens work at narrow widths; wide tables scroll inside a box (NFR-5.6). |
| Keyboard-only or screen reader use | All controls are keyboard-reachable and have an accessible name (NFR-5.1 to NFR-5.4). |
| Low vision and color blindness | Highlighted degrees on the fretboard never rely on color alone: there is text inside the note and a legend (NFR-5.5). |
| Occasional use | Someone returning after weeks finds the plan, exercises, and history as they left them. |
| Heavy user | Dozens of exercises and several plans; the library has search and filters (FR-2.4). |
| No microphone or permission denied | Tuner and recorder explain why and the rest of the session continues normally (FR-11.6, FR-13.7). |
