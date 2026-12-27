# Logical architecture overview

Components and responsibilities, with no choice of technology, topology, or infrastructure. The split below describes responsibilities; it does not determine how many deployable parts exist.

## 1. Division principle

The product has two halves with different demands:

- **What happens on the user's device and depends on precise timing or local audio:** timer, metronome, tuner, recorder, player control. These functions cannot depend on a round trip to the central part for each event (NFR-9).
- **What is durable, shared data:** accounts, exercises, plans, history, gallery, reports. These functions live in the central part, which is the source of truth.

## 2. Diagram

```mermaid
flowchart LR
    subgraph DEV["User's device"]
        UI[Interface]
        PR[Practice engine]
        AL[Local audio]
        GL[(Local recordings)]
    end
    subgraph CEN["Central part"]
        ID[Identity and sign-in session]
        EX[Exercises]
        PL[Plans]
        HS[History and progress]
        GA[Gallery]
        DN[Reports]
        CT[Team content]
        MD[Usage measurement]
    end
    subgraph EXT["External"]
        PV[Identity provider]
        VD[Video platform]
        AU[Audio hosting]
        EQ[Team channel]
    end
    UI --> ID
    UI --> EX
    UI --> PL
    UI --> HS
    UI --> GA
    UI --> PR
    PR --> AL
    AL --> GL
    PR --> VD
    PR --> AU
    PR --> HS
    ID --> PV
    GA --> EX
    GA --> PL
    GA --> DN
    DN --> EQ
    CT --> EX
    CT --> GA
    EQ --> GA
    HS --> MD
    GA --> MD
    ID --> MD
```

## 3. Components on the device

### Interface

Shows the screens (Sign in, Plan, Session, Exercises, Exercise editor, Gallery, Progress), in both languages, at any width. Applies changes on screen immediately and sends them to the central part in the background (NFR-1.3). Contains the presentation rules for the fretboard and tablature: given a configured diagram, it calculates the notes to show.

### Practice engine

Runs the session: the state of each block, the timer, moving between blocks, the summary. Controls the video player (start, end, loop, speed) and the audio. Keeps the correct time even with the tab in the background (NFR-9.3). Sends only durable facts to the central part: block completed, tempo logged, session completed, day's session state.

### Local audio

Generates the metronome click precisely (NFR-9.1), analyzes the microphone sound for the tuner (NFR-9.4), and captures recordings. Nothing that comes in through the microphone is transmitted.

### Local recordings

Stores recordings on the device, linked to the exercise (INT-5).

## 4. Central part components

| Component | Responsibility | Data it governs |
|---|---|---|
| Identity and sign-in session | Handles sign-in through the provider, creates and recognizes accounts, maintains and ends sign-in sessions, deletes accounts. | User |
| Exercises | Creates, changes, deletes, and lists exercises with all their material. Validates the format of video and audio links. | Exercise, video clip, audio, tablature, fretboard diagram |
| Plans | Maintains plans and blocks, block order, and the active plan. | Plan, block |
| History and progress | Receives tempo log entries and completed sessions; stores the day's session state; calculates the numbers on the Progress screen. | Tempo log entry, completed session, day's session state |
| Gallery | Publishes, updates, and withdraws publications; searches and filters; makes the full copy into the account of whoever copies. | Publication |
| Reports | Receives reports, prevents repeats, forwards them to the Team, and guarantees delivery. | Report |
| Team content | Receives the load of template exercises and ready-made plans; executes Team operations on publications; logs each operation. | Template content, operations log |
| Usage measurement | Receives events from the other components and produces metrics M-1 to M-4. | Usage events |

## 5. Communication patterns

| Interaction | Pattern | Reason |
|---|---|---|
| Interface with Exercises, Plans, Gallery, History | Request and response | The user waits for the result of the action. |
| Saving plan and editor changes | Background request, with retry on failure | The screen does not wait for the save (NFR-1.3). |
| Practice engine with History | Sending facts, with a local queue and retry | The session cannot freeze due to a connection failure (see `08-edge-cases-and-error-handling.md`, section 5). |
| Practice engine with video player | Commands and events on the device | Control of clip, loop, and speed. |
| Reports with the Team channel | Asynchronous, with guaranteed delivery | No report is lost (NFR-2.5). |
| Components with Usage measurement | Asynchronous, event-based | Measurement never delays a user action. |
| Copying a publication | Single operation, all or nothing | A half-copied plan would be unusable. |

## 6. Trust boundaries

1. **Between the device and the central part.** Every call is made on behalf of a signed-in user, except reading public plans; the central part checks who owns each piece of data (NFR-3.3) and what the account's tier allows.
2. **Between users, through the gallery.** The content of a publication was written by another person and is treated as untrusted when displayed (NFR-3.5).
3. **Between the product and external links.** Videos and audio come from third parties; the product stores only addresses and never executes content coming from them.
4. **Between users and the Team.** Team operations have separate authorization (NFR-3.6).
5. **Between the product and the payment company.** Only confirmations proven authentic change a subscription (INT-10).

## 7. Decisions left to the technical design

- How many deployable parts exist and how they communicate.
- How and where data is stored.
- How precise metronome timing is achieved in each browser.
- How tuning analysis is done.
- What concrete form the Team channel and the INT-7 operations take.
