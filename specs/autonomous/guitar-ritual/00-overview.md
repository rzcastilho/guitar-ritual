# Guitar Ritual: overview

Technology-agnostic product macro-specification. Source: the design of the seven screens (Sign in, Sign in with error, Plan, Session, Create exercise, Exercise list, Progress) and the interview answers of December 4, 2026.

## 1. Vision

Guitar Ritual is the place where guitarists organize what they will study, practice with everything they need on one screen, and see whether they are improving.

## 2. Problem

Self-taught guitarists scatter their study across many places: the method in a book or video, the metronome in one app, the tablature in another, tempo notes in a notebook. Three things get lost in this arrangement:

1. **The plan.** Without a written routine, the guitarist plays what they already know and puts off what they need to work on.
2. **Context at practice time.** For every exercise they have to reopen the video at the right point, find the tablature, set the metronome, and remember the tempo where they left off.
3. **A sense of progress.** Without a log, there is no way to know whether an exercise's clean tempo has gone up over the last few weeks.

## 3. Target audience

- **Beginners.** Just starting out and don't know how to build a routine. They need ready-made plans and clear instructions in each exercise.
- **Self-taught intermediate players.** Already play, study with methods, videos, and books, and want to turn that material into a weekly routine.
- **Advanced players and professionals.** Keep up a technique and repertoire routine, with precise tempo goals and their own material.
- **The sharer.** Any user can publish a plan to the public gallery for others to copy.

Details in `01-personas-and-jobs.md`.

## 4. Scope of the first version

The first version is waves 001 to 008 of the breakdown. Waves 009 to 015 add the Pro tier and change some of the limits below; each change names its wave, and `11-pro-tier.md` holds the rules.

### 4.1 In scope

| Area | What it includes |
|---|---|
| Access | Mandatory sign-in with a social account; in the first version, Google only. |
| Exercises | Personal library, team template exercises, creation and editing with instructions, video clips, audio links, tablature, and fretboard diagram. |
| Study plan | Weekly plan in blocks, with duration, starting and target tempo, tools, and notes per block. |
| Practice session | Running the day's plan with a timer per block, the exercise material, and supporting tools. |
| Tools | Metronome, microphone tuner, guitar fretboard, clip recorder. |
| Progress | Clean tempo log per exercise, minutes studied, completed sessions. |
| Public gallery | Publish a plan, search other users' plans, copy a complete plan. |
| Ready-made plans | Plans and template exercises created by the team. |
| Report | Any user can report a gallery plan; the team handles it outside the product. |
| Languages | Portuguese and English. |

### 4.2 Out of scope

- User uploads of audio or video files. All audio and video media is a link to external content.
- Billing, subscriptions, or any form of payment. *Enters in wave 013.*
- Administrator or moderator roles inside the product.
- Teacher–student relationships (assigning a plan to someone else, tracking other people's progress).
- Installed mobile app from an app store. The product is responsive web. *Wave 011 lets the user install the web product from the browser; app stores stay out.*
- Offline use. *Wave 011 allows starting practice offline; the other screens still need a connection.*
- Other instruments, seven- or eight-string guitars, custom tunings. *Wave 014 adds custom tunings, 7 and 8 strings, and 4- and 5-string bass; other instruments stay out.*
- Rhythmic notation in the tablature (note durations, rests, tuplets) and audio playback of the tablature.
- Comments, likes, followers, or messages between users.
- Reminders and notifications. *Wave 011 adds opt-in practice reminders by email; notifications pushed to the device stay out.*

## 5. Success metrics

| ID | Signal | How it is observed |
|---|---|---|
| M-1 | Study consistency | Number of completed sessions per active user per week. |
| M-2 | Tempo progress | Change between the first and the last clean tempo logged per exercise, relative to the target. |
| M-3 | Retention | Share of users who complete at least one session between day 30 and day 37 after sign-up. |
| M-4 | Sign-up growth | New accounts per month. |

Numeric targets for each metric have not been defined yet (see `09-assumptions-and-open-questions.md`, Q-14).

## 6. Constraints

| ID | Constraint |
|---|---|
| C-1 | Access to any feature requires the user to be signed in with a social account. In the first version the only provider is Google. From wave 010, visitors read the gallery's public plans without signing in; from wave 012, a one-time link sent by email is a second way in. Everything else still requires sign-in. |
| C-2 | Video clips are YouTube videos, played in an embedded player. |
| C-3 | The product does not receive or store audio files uploaded by the user. Backing audio is a link to external files. |
| C-4 | The product is free in the first version. From wave 013 it has two tiers, Free and Pro. The daily practice loop stays free (`11-pro-tier.md`, PR-1). |
| C-5 | The product runs in the browser, on desktop, tablet, and phone. |
| C-6 | The interface is available in Portuguese and English from launch. |
| C-7 | The expected capacity for the first year is up to one thousand users. |
| C-8 | The product is new and standalone; it does not integrate with any existing system. |

## 7. Context

Guitar Ritual starts from scratch. The design took visual reference from an earlier tool by the same author, but the two products are separate and share no data, accounts, or navigation.

## 8. File map

| File | Contents |
|---|---|
| `01-personas-and-jobs.md` | Personas and what each one wants to accomplish |
| `02-user-journeys.md` | End-to-end journeys |
| `03-functional-requirements.md` | Numbered functional requirements |
| `04-data-model.md` | Logical data model |
| `05-integrations.md` | External systems |
| `06-non-functional-requirements.md` | Non-functional requirements |
| `07-architecture-overview.md` | Logical components |
| `08-edge-cases-and-error-handling.md` | Edge cases and error handling |
| `09-assumptions-and-open-questions.md` | Assumptions and open questions |
| `10-glossary.md` | Glossary |
| `11-pro-tier.md` | Free and Pro tiers: rules, limits, and what changed in the other files |
