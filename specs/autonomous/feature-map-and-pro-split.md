# Fretmonk feature map and free vs. Pro split

Dec 23, 2026 · Rodrigo Zampieri Castilho

## Bottom line

Keep the whole daily loop free and charge for depth. The daily loop is: plan a week, practice with timer, metronome and tuner, log the clean tempo, see this week’s progress, copy plans from the gallery.

Pro should hold the features a committed player reaches for after a few weeks: several active plans, speed trainer, Note Reader, recorder, backing audio, playback speed, advanced diagrams, tablature variations and progress history.

Three facts from the code shape this:

- **Cost does not force a paywall.** Tools run in the browser and no media is stored, so one more user costs close to nothing. The split should follow value, not cost.
- **The product promises the opposite today.** The landing page says “Free, with no paid tier” twice, in both languages, and billing is listed as out of scope in the product spec.
- **Nothing in the code knows about tiers.** Every limit is a compile-time constant, the same for every account.

With one user, the constraint on profit is distribution, not gating. Build the tier plumbing now, keep everyone on Pro, and turn billing on once there are active users to convert.

## Feature map

Fretmonk has 36 user-facing capabilities in six areas, plus team tooling outside the screens. Spec numbers refer to `specs/NNN-*` in the repo.

| Area | Feature | What it does | Spec |
| --- | --- | --- | --- |
| Account | Google sign-in | Popup sign-in, return to the intended screen, session expiry recovery. Google is the only provider. | 002, 013 |
| Account | Theme | Dark, light or follow the system. | 011 |
| Account | Language | Portuguese and English, switched from the account menu. | 034 |
| Account | Export my data | Downloads all of the user’s own data as JSON. | 035 |
| Account | Delete account | Erases the account; other people’s copies of its plans stay. | 036 |
| Account | Public pages | Landing page with demo, terms, privacy, offline notice. | 001, 017 |
| Exercises | Library | Create, edit, delete, search, filter by six categories and by origin. | 003, 014, 030 |
| Exercises | Team templates | 59 template exercises in the repo; read-only, usable in plans, copied to customize. | 009, 033 |
| Exercises | Video clips | YouTube link with start and end points and loop; up to 20 per exercise. | 004, 032 |
| Exercises | Backing audio | Audio by external link with loop, speed and waveform; up to 20 per exercise. | 025, 032 |
| Exercises | Tablature | Six-string editor with techniques, muted notes, time signature, tuning; up to 16 measures. | 021 |
| Exercises | Tablature variations | Up to 8 labeled tablatures per exercise, each with a tempo hint. | 049 |
| Exercises | Fretboard diagrams | Scales and chords with degrees, note text, left-handed mirror. | 022 |
| Exercises | Fretboard regions | Crop to a fret range, a CAGED shape or a notes-per-string position. | 023 |
| Exercises | Manual drawing | Hand-placed marks on the fretboard, named. | 024 |
| Exercises | Chord diagrams | Build from root and variation, show notes, intervals or fingers, recognize a drawn chord; up to 12. | 041, 042 |
| Plans | Weekly plan | Blocks per day with duration, start and target tempo, tools and notes; reorder, move, duplicate; 30 blocks a day. | 005, 015 |
| Plans | Multiple plans | Create, rename, duplicate, delete; up to 100. | 010 |
| Plans | Several active plans | Up to 3 active at once, practiced as one session, with a chosen order. | 053, 054 |
| Practice | Daily session | Timer per block, block list, leave and resume, rest day, practice another day, end summary. | 006, 016, 026 |
| Practice | Material view | Tablature with variation switcher, fretboard and chords beside the timer. | 021, 041, 049 |
| Practice | Clip player | Loop, speed, restart, open on YouTube. | 007 |
| Practice | Audio player | Plays backing audio in the session. | 025 |
| Practice | Metronome | Starts at the last clean tempo; mutes while a video plays. | 008 |
| Practice | Speed trainer | Climbs from a start tempo to a target tempo automatically. | 052 |
| Practice | Tuner | Microphone tuner that says flat or sharp in words and follows the exercise tuning. | 043 |
| Practice | Note Reader | Shows the note and octave being played, with a short trail. | 046 |
| Practice | Recorder | Takes of up to 2 minutes, kept on the device only. | 044 |
| Practice | Clean tempo log | Log, review and delete the clean tempo per exercise. | 008 |
| Practice | Connection loss | Practice continues offline; facts queue locally and sync later. | 012 |
| Progress | This week | Minutes, completed sessions, tempos logged, minutes per day. | 027 |
| Progress | Per-exercise tempo | First, latest and target tempo with a progress bar, all-time. | 027 |
| Progress | Previous weeks | Browse earlier weeks. | 028 |
| Gallery | Ready-made plans | 16 team plans in the repo; search, filter by level and 8 topics, read in full. | 011 |
| Gallery | Copy a plan | Copies plan and exercises to the account, with name-clash handling. | 012 |
| Gallery | Publish a plan | Publish with preview, update, withdraw; report other people’s publications. | 037, 038, 039 |

Outside the screens, the team has token-protected APIs for loading templates and plans, moderating publications and reading four usage signals (specs 009, 029, 040).

## What the code says about monetization

The product was specified as free, so charging needs changes in copy, data model and limits before any billing code.

- **Running cost is nearly fixed.** `fly.toml` runs one shared-CPU machine with 512 MB in São Paulo that stops when idle, plus Postgres. Video and audio are external links, recordings stay in browser storage, and the metronome, tuner, Note Reader and recorder run on the device.
- **Limits exist but are global.** They are module constants, for example `@max_plans 100` and `@max_active_plans 3` in `lib/fretmonk/plans.ex`, `@max_clips 20` and `@max_audio 20` in the exercise editor, `@max_variations 8` in tablature, `MAX_TAKE_MS = 120_000` in the recorder. None reads the account.
- **There is no cap on the number of exercises** or on tempo history. Publishing is rate-limited (5 per time window) but has no total cap.
- **The landing page promises no paid tier.** The strings `landing.facts.free.label` and `landing.faq.free.a` say so in English and Portuguese. The product spec lists billing and subscriptions as out of scope (`00-overview.md`, section 4.2 and constraint C-4).
- **Retention features are missing.** Reminders, notifications, streaks and an installable offline app are all out of scope today. A subscription lives on retention.
- **The gallery is closed to visitors.** Only signed-in users see plans (assumption A-1), so published plans bring no search traffic.
- **Two bundled content files are named after commercial methods** (`rock-discipline.json`, `petrucci-five-essentials.json`). If their plans follow published material, check the rights before putting them behind a paywall.

## Proposed split for built features

Free keeps everything a new player needs to form the habit and everything that grows the gallery. Pro takes the features that only matter once the habit exists. The numbers are starting points to test.

| Feature | Free | Pro | Reason |
| --- | --- | --- | --- |
| Sign-in, theme, language | Yes | Yes | Basic access. |
| Export and delete account | Yes | Yes | Data-protection rights; never gate these. |
| Exercise library | Up to 30 own exercises | Unlimited | Enough for months of practice; serious players exceed it. |
| Team templates | All starter templates | Plus premium method packs | Content is the easiest thing to keep adding to Pro. |
| Video clips | 3 per exercise, with loop | 20 per exercise | One clip covers the core use. |
| Clip and audio speed control | No | Yes | Slow-down is a classic paid practice feature. |
| Backing audio | No | Yes, with waveform | Used by intermediate and advanced players. |
| Tablature | 1 per exercise | 8 labeled variations | Variations are a power-user need. |
| Fretboard scales and chord diagrams | Yes | Yes | Core teaching material, also needed to render gallery plans. |
| Fretboard regions, CAGED, manual drawing | View only | Create and edit | Viewing must stay free so copied plans work. |
| Weekly plan | 3 plans, 1 active | 100 plans, 3 active | The limit already exists in code; several active plans is clearly an advanced need. |
| Daily session and timer | Yes | Yes | The product’s core. |
| Metronome and clean tempo log | Yes | Yes | The loop that makes progress visible. |
| Tuner | Yes | Yes | Free everywhere; gating it looks petty. |
| Speed trainer | No | Yes | Distinct, easy to explain, zero cost to serve. |
| Note Reader | No | Yes | Novel tool with no free expectation. |
| Recorder | 1 kept take per exercise | Unlimited takes on the device | Lets free users taste it. |
| Progress, this week | Yes | Yes | Shows the habit working. |
| Progress, previous weeks | Last 4 weeks | Full history | History grows in value the longer someone stays. |
| Gallery: browse and copy | Yes | Yes | Acquisition channel. |
| Gallery: publish | Yes | Yes | Published plans are free content and free marketing. |

Two rules keep the split fair. A free account must be able to view and practice anything it copies from the gallery, even material made with Pro tools. Downgrading must never delete data: extra plans and exercises become read-only until the user is back under the limit or upgrades.

## Pro candidates not built yet

The strongest reasons to pay are not in the product yet. Gating built features gives Pro a start; these would give it lasting value.

| Candidate | Tier | Why it fits |
| --- | --- | --- |
| Recordings synced across devices | Pro | Has a real storage cost, so charging is natural. Open question Q-8 in the spec. |
| Long-term analytics | Pro | Tempo curve per exercise, monthly and yearly totals, time per category. |
| Audio file upload for backing tracks | Pro | Removes the need to host files elsewhere; also a real cost. |
| Tablature playback and rhythm notation | Pro | Out of scope today; a large step in perceived value. |
| Guitar Pro import and PDF export | Pro | Saves typing tabs by hand; useful to teachers. |
| 7 and 8 strings, custom tunings, bass | Pro | Niche needs with high willingness to pay. |
| Premium method packs | Pro | Multi-week courses written by the team or licensed from teachers. |
| Teacher plan | Separate, higher tier | Assign plans to students and see their progress. Teachers pay for tools and bring students with them. |
| Streaks and practice reminders | Free | Retention first; a user who leaves never upgrades. |
| Installable offline app | Free | Same reason; practice rooms often have poor signal. |
| Public plan pages for visitors | Free | Turns every published plan into a search entry point. |

## Pricing references and break-even

Comparable apps charge US$8 to US$15 a month, and the closest one gates the same things proposed here. Prices are from store and review listings read on the as-of date; confirm before deciding.

| App | Monthly (US$) | Yearly (US$) | What paying unlocks |
| --- | --- | --- | --- |
| [Modacity](https://www.itechguides.com/products/modacity/) | 11.99 | 143.88 | Statistics, full history, all metronome features, cloud-synced recordings, reminders |
| [Go Practice Music](https://apps.apple.com/us/app/id6748659586) | 7.99 | 79.99 | Premium practice features |
| [Justin Guitar](https://apps.apple.com/kn/app/id1176125504?l=en-gb) | 10.99 | 99.99 | Full lesson and song access |
| [Yousician](https://www.guitarchalk.com/yousician-cost/) | 14.99 |  | Lessons and songs for one instrument |

Modacity is the nearest model: a practice organizer with free tools that charges for history, statistics and sync. Fretmonk has no lesson catalog, so it should sit below the lesson apps. A starting hypothesis is US$5 a month or US$39 a year, with a lower regional price in Brazil.

Break-even on infrastructure is a handful of subscribers, since hosting is one small machine and a database. The harder number is the funnel. If 3% of active users pay, which is an assumption and not a measurement, 100 subscribers need about 3,300 active users. The spec plans capacity for 1,000 users in the first year (constraint C-7).

## Order of work before charging

1. **Fix the promise.** Change the landing stat, the FAQ answer and the terms in both languages before new users sign up under “no paid tier”. Wording such as “free to start” keeps the door open.
2. **Add a tier to the account and one place that answers limits.** Replace the module constants with a lookup by tier. Ship it with every account on Pro, so nothing changes for users yet.
3. **Measure feature use.** The team metrics cover four signals. Add an event per Pro candidate (speed trainer, Note Reader, recorder, backing audio, history) to learn which ones people use.
4. **Open the gallery to visitors.** Public plan pages give search traffic and something to share.
5. **Add streaks and reminders.** These raise the retention metric the spec already defines (M-3).
6. **Turn on billing.** Monthly and yearly plans, a 14-day Pro trial for new accounts, and Pix alongside cards for Brazil.

Open decisions: whether early users get a lifetime or founder price, the minimum age for paying accounts (spec question Q-12), and whether email or Apple sign-in is needed before selling outside the Google audience (Q-3).
