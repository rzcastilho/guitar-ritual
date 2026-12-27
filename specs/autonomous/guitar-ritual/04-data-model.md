# Logical data model

Entities, attributes, and relationships at the logical level. Types are descriptive (identifier, text, integer, date and time, enumerated value, address, list). No storage choice is implied.

## 1. Overview

```mermaid
erDiagram
    USER ||--o{ EXERCISE : owns
    USER ||--o{ PLAN : owns
    USER ||--o{ TEMPO_LOG_ENTRY : makes
    USER ||--o{ COMPLETED_SESSION : completes
    USER ||--o{ REPORT : submits
    EXERCISE ||--o{ VIDEO_CLIP : has
    EXERCISE ||--o{ AUDIO : has
    EXERCISE ||--o| TABLATURE : has
    EXERCISE ||--o| FRETBOARD_DIAGRAM : has
    EXERCISE ||--o{ TEMPO_LOG_ENTRY : receives
    PLAN ||--o{ BLOCK : contains
    BLOCK }o--|| EXERCISE : uses
    PLAN ||--o| PUBLICATION : originates
    PUBLICATION ||--o{ REPORT : receives
    PUBLICATION ||--o{ PLAN : "is copied as"
```

## 2. Entities

### DM-1. User

| Attribute | Logical type | Notes |
|---|---|---|
| Identifier | identifier | |
| Provider identity | external identifier | Who the person is at the sign-in provider. |
| Provider | enumerated value | In the first version, a single value. From wave 012 an account can have more than one sign-in method, each with its own identity. |
| Tier | enumerated value | Free or Pro. From wave 009; every account is on Pro until sales open (`11-pro-tier.md`). |
| Display name | text | Comes from the provider, or is typed by the user when the account is created by email; appears on publications. |
| Email | text | Comes from the provider, or is confirmed by the user through a link; never published. |
| Photo | address | Comes from the provider. |
| Language | enumerated value | Portuguese or English. |
| Active plan | reference to Plan | May be empty. |
| Created at | date and time | |
| Last access | date and time | |

### DM-2. Exercise

| Attribute | Logical type | Notes |
|---|---|---|
| Identifier | identifier | |
| Owner | reference to User | Empty for Team template exercises. |
| Origin | enumerated value | Own, Team template, copied from a publication. |
| Copied from | reference to Publication | Only when the origin is a copy. |
| Name | text | Required. |
| Category | enumerated value | Warm-up, Technique, Theory, Repertoire, Improvisation, Ear training. |
| Default duration | integer minutes | 5 to 120. |
| Default starting tempo | integer | 40 to 240. |
| Default target tempo | integer | 40 to 240. |
| Instructions | free text | |
| Tuning | enumerated value | Standard, Drop D, half-step down. Applies to tablature and fretboard. Wave 014 adds ready and custom tunings, and the exercise's instrument and number of strings. |
| Created at, updated at | date and time | |

Template exercises have a name and instructions in each supported language.

### DM-3. Video clip

| Attribute | Logical type | Notes |
|---|---|---|
| Exercise | reference to Exercise | |
| Order | integer | Position in the list. |
| Video | external identifier | The video on the video platform. |
| Start | number of seconds | |
| End | number of seconds | Greater than the start. |
| Name | text | |
| Loop | yes or no | |

### DM-4. Audio

| Attribute | Logical type | Notes |
|---|---|---|
| Exercise | reference to Exercise | |
| Order | integer | |
| Address | address | Link to an external file. The system does not store the file. |
| Start | number of seconds | Optional. |
| End | number of seconds | Optional; greater than the start. |
| Name | text | |
| Type | enumerated value | Backing track, reference. |

### DM-5. Tablature

| Attribute | Logical type | Notes |
|---|---|---|
| Exercise | reference to Exercise | Up to 8 labeled tablatures per exercise on Pro, 1 on Free. |
| Time signature | enumerated value | 4/4, 3/4, 6/8. |
| Number of measures | integer | Minimum 1. |
| Notes | list | Each note: string (1 to 6; up to 8 from wave 014), position on the staff, fret (0 to 24) or muted, optional technique (hammer-on, pull-off, slide, bend, vibrato). |

### DM-6. Fretboard diagram

Stores the configuration, not just the result, so the editor can restore it (FR-7.23).

| Attribute | Logical type | Notes |
|---|---|---|
| Exercise | reference to Exercise | At most one per exercise. |
| Mode | enumerated value | Scale, chord, layers, manual. |
| Root | enumerated value | One of the twelve notes. |
| Scale | enumerated value | One of the twelve scales in FR-7.3. |
| Chord | enumerated value | One of the sixteen chords in FR-7.4. |
| Chord root | enumerated value | Layers only. |
| Extra intervals | list of intervals | |
| Highlighted intervals | list of intervals | |
| Region | enumerated value | Whole fretboard, fret range, CAGED, notes per string. |
| First and last fret | integers | Fret range only. 0 to 17. |
| CAGED shape | enumerated value | C, A, G, E, D. |
| Position | integer | Notes per string only. |
| Strings used | list of six yes-or-no values | |
| Note labels | enumerated value | Interval, note name, none. |
| Mirrored | yes or no | |
| Manual marks | list | Each mark: string, fret, type (note, root, third, fifth, seventh, highlight). |
| Manual drawing name | text | |

### DM-7. Plan

| Attribute | Logical type | Notes |
|---|---|---|
| Identifier | identifier | |
| Owner | reference to User | Empty for Team ready-made plans. |
| Name | text | |
| Origin | enumerated value | Own, Team ready-made, copied from a publication. |
| Copied from | reference to Publication | |
| Created at, updated at | date and time | |

### DM-8. Block

| Attribute | Logical type | Notes |
|---|---|---|
| Plan | reference to Plan | |
| Day | enumerated value | Monday to Sunday. |
| Order | integer | Position within the day. |
| Exercise | reference to Exercise | |
| Duration | integer minutes | Starts equal to the exercise default. |
| Starting tempo, target tempo | integers | Start equal to the exercise defaults. |
| Tools | set of enumerated values | Metronome, tuner, fretboard & scales, recorder. |
| Notes | free text | Personal; not published. |

### DM-9. Day's session state

| Attribute | Logical type | Notes |
|---|---|---|
| User, date | reference, date | One per user per day. |
| Plan | reference to Plan | |
| Per block | list | Time remaining and state (pending, completed). |

Discarded when the day ends.

### DM-10. Completed session

| Attribute | Logical type | Notes |
|---|---|---|
| User | reference to User | |
| Date | date | In the user's time zone. |
| Minutes | integer | Sum of the durations of completed blocks. |
| Blocks | integer | |
| Plan | reference to Plan | May point to a plan that has been deleted. |

### DM-11. Tempo log entry

| Attribute | Logical type | Notes |
|---|---|---|
| User | reference to User | |
| Exercise | reference to Exercise | |
| Exercise name at the time | text | Keeps the history readable if the exercise is deleted. |
| Tempo | integer | |
| Date and time | date and time | |

### DM-12. Publication

| Attribute | Logical type | Notes |
|---|---|---|
| Identifier | identifier | |
| Source plan | reference to Plan | |
| Author | reference to User | Empty for Team publications. |
| Title, description | text | |
| Level | enumerated value | Beginner, Intermediate, Advanced. |
| Topics | list of enumerated values | List defined by the product. |
| Published content | snapshot | Copy of the plan, the blocks (without notes), and the exercises at the time of publication or of the last update. |
| State | enumerated value | Published, withdrawn by the author, withdrawn by the Team. |
| Published at, updated at | date and time | |
| Number of copies | integer | |

### DM-13. Report

| Attribute | Logical type | Notes |
|---|---|---|
| Publication | reference to Publication | |
| Reporter | reference to User | One report per user per publication. |
| Reason | enumerated value | Inappropriate, copyright, broken or malicious link, other. |
| Comment | free text | Optional. |
| Submitted at | date and time | |
| Forwarded | yes or no | Whether it has reached the Team's channel. |

### DM-14. Recording

Exists only on the user's device (FR-13.5). The central system has no such entity.

| Attribute | Logical type | Notes |
|---|---|---|
| Exercise | reference to Exercise | |
| Audio | audio content | |
| Duration | number of seconds | |
| Recorded at | date and time | |

## 3. Lifecycles

**Publication**

```mermaid
stateDiagram-v2
    [*] --> Published: author publishes
    Published --> Published: author updates
    Published --> WithdrawnByAuthor: author withdraws
    WithdrawnByAuthor --> Published: author publishes again
    Published --> WithdrawnByTeam: Team removes
    WithdrawnByTeam --> Published: author changes the plan and publishes again
```

**Block in the session:** pending, in progress, completed (diagram in `02-user-journeys.md`, J-5).

## 4. Integrity rules

| ID | Rule |
|---|---|
| DR-1 | A user has at most as many active plans as their tier allows (3 on Pro, 1 on Free), and every active plan belongs to them. |
| DR-2 | A block always points to an exercise owned by the plan's owner or to a template exercise. |
| DR-3 | Deleting an exercise removes the blocks that use it (FR-2.9) and keeps the tempo log entries (FR-2.10). |
| DR-4 | A publication is a snapshot: editing the source plan does not change it until the author updates it (FR-15.12). |
| DR-5 | Copying a publication creates new exercises and a new plan, owned by the user who copies, with no update link to the original (FR-15.14). |
| DR-6 | Deleting the account erases the user, exercises, plans, blocks, entries, sessions, and publications, and keeps the copies made by other users (FR-1.11). |
| DR-7 | Block notes, tempo log entries, sessions, and email are never part of a publication. |
| DR-8 | Session dates and the concept of "today" use the user's time zone; the week starts on Monday. |
| DR-9 | Changing an account's tier never deletes or alters its content (`11-pro-tier.md`, PR-3). |
