# Guitar Ritual — Wave Breakdown

## Summary

Guitar Ritual is a free, responsive web product in Portuguese and English, with mandatory sign-in through a Google account. Guitarists build a library of exercises (instructions, YouTube video clips, audio links, tablature and a fretboard diagram), spread those exercises over a weekly plan in blocks, practice the day's session with timer, metronome and material on one screen, log their clean tempo and track their progress. A public gallery lets people copy the team's ready-made plans and publish and copy other users' plans, with reports handled by the team outside the product.

## Source documents

| Document | Waves | Covers |
|---|---|---|
| [guitar-ritual/](../guitar-ritual/00-overview.md) (macro-spec in 11 files, `00-overview.md` to `10-glossary.md`) | 001–007 | The whole product, first version. Source: seven-screen design + interview of December 4, 2026. |
| [docs/system-design/](../../../docs/system-design/README.md) (design system in 7 documents plus tokens, string catalogs and 14 screen sources) | 008 | Visual design applied to everything built in wave 001, plus theme preference, system states and the landing page. Canvas as published on December 8, 2026. Not copied here: the folder is canonical in the repo (4 MB of screens), and links point at it directly. |

## Wave sequence

### 001 — MVP

The core loop end to end: sign in with Google, create exercises with video clips, build the week in blocks, practice the day with timer, clip player and metronome, and log the clean tempo to restart from there. Team template exercises make sure nobody starts with an empty library. This is the smallest product that delivers the priority-A jobs tied to practice (knowing what to study today, material ready on screen, logging tempo, planning the week, keeping the exact video clip). Everything the loop does not need stays out: tablature, fretboard, audio, the Progress screen, the gallery, English and the microphone. It has 9 files, above the usual 3–8, because the plan → practice → tempo loop is only complete with all of them.

1. [001 — Navigable skeleton](001-mvp/001-skeleton.md) — deployable product with sign-in screen, menu, security baseline, accessibility and text catalog.
2. [002 — Google sign-in](001-mvp/002-google-sign-in.md) — account created on first sign-in, restricted area, account menu and sign-out.
3. [003 — Exercise library](001-mvp/003-exercise-library.md) — list, search, filter, create, edit and delete exercises.
4. [004 — Video clips in the exercise](001-mvp/004-video-clips.md) — keep exact intervals of YouTube videos.
5. [005 — Weekly plan in blocks](001-mvp/005-weekly-plan.md) — build the week with adjustable blocks and automatic saving.
6. [006 — Day's practice session](001-mvp/006-daily-session.md) — the day's blocks, accurate timer, completion, summary and resume.
7. [007 — Video clip player](001-mvp/007-clip-player.md) — play the clip with loop and speed in the session and the editor.
8. [008 — Metronome and clean tempo](001-mvp/008-metronome-and-clean-tempo.md) — accurate metronome that starts at the last logged clean tempo.
9. [009 — Team template exercises](001-mvp/009-template-exercises.md) — templates visible to everyone, customizable, loaded by the team from outside.

### 002 — Ready-made plans

The beginner's way in: pick a ready-made team plan and practice the same day. It comes right after the MVP because "start from a ready-made plan" (JTBD-5) is priority A and is what keeps people who cannot build a routine. It requires multiple plans per user, a read-only gallery with the team's plans and a full copy. User publishing waits until wave 006, so this wave goes live with no third-party content to moderate.

1. [001 — Multiple plans and the active plan](002-ready-made-plans/001-multiple-plans.md) — create, duplicate, delete plans and switch the active one.
2. [002 — Ready-made plans gallery](002-ready-made-plans/002-ready-made-plans-gallery.md) — search, filter and view team plans read-only.
3. [003 — Copy plan to my account](002-ready-made-plans/003-copy-plan.md) — all-or-nothing, independent copy, with active-plan choice.

### 003 — Exercise material

Completes the exercise for the intermediate self-taught player and the advanced player: tablature, configurable fretboard (scales, chords, degrees, regions, manual drawing) and backing audio by link, all visible in the session. It comes after ready-made plans because exercises are already useful with instructions and video alone, and because this is the heaviest wave; as each file lands, its material is included in the existing plan copies.

1. [001 — Tablature](003-exercise-material/001-tablature.md) — staff editor with time signature, tuning, techniques and read-only view in the session.
2. [002 — Fretboard: scales, chords and degrees](003-exercise-material/002-fretboard-scales-and-chords.md) — automatic diagram with highlighted degrees and the "Fretboard & scales" tool in practice.
3. [003 — Fretboard regions](003-exercise-material/003-fretboard-regions.md) — fret range, CAGED and notes per string.
4. [004 — Manual fretboard drawing](003-exercise-material/004-manual-drawing.md) — mark frets by hand under a name of your own.
5. [005 — Backing audio by link](003-exercise-material/005-backing-audio.md) — backing tracks and references played in the session when possible.

### 004 — Progress

Shows guitarists what improved and shows the team whether the product works. The data (completed sessions and tempo log entries) has been recorded since the MVP; this wave turns it into screens and metrics. It comes here because JTBD-8 is priority B and needs weeks of accumulated use to be worth anything.

1. [001 — Weekly progress screen](004-progress/001-progress-screen.md) — minutes, sessions, minutes per day and per-exercise progress toward the target.
2. [002 — Previous weeks](004-progress/002-previous-weeks.md) — navigate past weeks.
3. [003 — Usage metrics for the team](004-progress/003-usage-metrics.md) — anonymous events and the four signals M-1 to M-4.

### 005 — Account and languages

Prepares the open launch: English (required by constraint C-6), data export and account deletion (Brazil's General Data Protection Law, LGPD). It comes before the community gallery because publishing content to strangers requires account deletion and the data policy to already work.

1. [001 — English interface](005-account-and-languages/001-english-interface.md) — Portuguese and English, language per account, translated team content.
2. [002 — Export my data](005-account-and-languages/002-export-data.md) — a file with everything the product keeps about the user.
3. [003 — Delete account](005-account-and-languages/003-delete-account.md) — erase everything with explicit confirmation, without affecting other users' copies.

### 006 — Community gallery

Users publish their own plans and copy other people's (JTBD-9 and JTBD-10, priority B). Reporting and team moderation are in the same wave on purpose: the gallery distributes third-party links without prior review (Q-1, the biggest risk in scope), so the wave goes public only as a whole.

1. [001 — Publish a plan to the gallery](006-community-gallery/001-publish-plan.md) — publish with an exact preview of what becomes public.
2. [002 — Update and withdraw a publication](006-community-gallery/002-manage-publication.md) — published snapshot, unpublished changes, withdraw and republish.
3. [003 — Report a publication](006-community-gallery/003-report-publication.md) — report with a reason, guaranteed delivery to the team.
4. [004 — Team moderation](006-community-gallery/004-team-moderation.md) — withdraw and restore publications outside the product, with an audit record.

### 007 — Microphone tools

Tuner and recorder (JTBD-11 and JTBD-12, priority C). They come last because they are the lowest-priority jobs, carry the hardest audio-precision requirements and block nothing else in the product.

1. [001 — Tuner](007-microphone-tools/001-tuner.md) — note, frequency and deviation, following the exercise tuning.
2. [002 — Clip recorder](007-microphone-tools/002-recorder.md) — record, listen, keep or discard, on the device only.

### 008 — Design system (runs right after 001)

Applies the published design system to everything wave 001 built — sign-in, exercise list and editor, plan, practice session — and adds what the design defines around them: dark and light themes with a per-account choice, consistent loading, saving and offline states, the pick brand and tab icon, and a public landing page in front of sign-in. It was sliced after waves 002–007 existed, so it carries the next free number, but it **runs right after 001-mvp**: every later wave builds new screens (gallery, my plans, progress, tuner, recorder, fretboard, tablature) that the design already draws, and building them on the old look would mean restyling them twice. The wave is shippable alone: stopping after it leaves the MVP feature set unchanged but fully on the new design. Foundations come first because every other file consumes its tokens and shell; the landing page comes last because it needs the sign-in screen at its own address. Copy on each restyled screen follows the design catalogs (Portuguese live, English kept in step for wave 005).

1. [001 — Visual foundations and app shell](008-design-system/001-foundations-and-shell.md) — dark tokens, fonts, top bar with lockup, navigation, account menu, layout, interaction states, tab icon.
2. [002 — Light theme and theme preference](008-design-system/002-theme-preference.md) — light values, system/dark/light choice per account, no flash on load.
3. [003 — Loading, saving and offline states](008-design-system/003-system-states.md) — skeletons, save indicator, load failure, offline banner, pending items, video unavailable.
4. [004 — Sign-in screen](008-design-system/004-sign-in-screen.md) — two-column sign-in with its three notices; terms, privacy and error pages on the new look.
5. [005 — Exercise list and editor](008-design-system/005-exercise-screens.md) — exercise rows, two-step delete, editor form, steppers, clip rows and player.
6. [006 — Plan screen](008-design-system/006-plan-screen.md) — week, blocks, side library and selected block editor.
7. [007 — Practice session screen](008-design-system/007-practice-screen.md) — block list, timer, clip player, tempo log, metronome, summary.
8. [008 — Public landing page](008-design-system/008-landing-page.md) — landing page at the root for visitors, limited to shipped features; sign-in moves to its own address.

**Waves 002–007 and the design system.** Their files were written before the design system and stay unchanged. When running any of them, `/speckit.plan` must build to `docs/system-design/`: the screens already drawn there (Gallery, Published plan, My plans, Progress, the tuner and recorder states, fretboard, tablature, degree grid) are the reference for layout, and the landing page gains its feature card, fact and demo panel for each feature as it ships.

## How to use this folder

Work through waves in order, and files in order within a wave — with one exception: run wave 008 right after 001, before 002. Open a file, copy the block under **Prompt**, and paste it after `/speckit.specify`. Each wave is shippable on its own — finish one before starting the next.

Execution order: 001 → 008 → 002 → 003 → 004 → 005 → 006 → 007.

## Manual items (outside the autonomous backlog)

These need a person (accounts, credentials, spending). They have no numbered file, so no package runs them, and they are not tasks of any feature.

| Item | When | How | Done when |
|---|---|---|---|
| First public go-live | After 001-mvp/001-skeleton is merged, and before the product is announced to anyone | [Go-live runbook](../../../docs/operations/go-live-runbook.md) | Every field of the [go-live log](../../../docs/operations/go-live-log.md) is filled |
| Google OAuth client for development | Before trying real sign-in locally (001-mvp/002-google-sign-in merged) | Google Cloud console, Google Auth Platform: External, Testing, scopes `openid` `email` `profile`, web client with redirect address `http://localhost:4000/auth/google/callback`; keep `GOOGLE_CLIENT_ID` and `GOOGLE_CLIENT_SECRET` in a git-ignored `.env` | Client created (done 2026-12-07) and a real local sign-in works |
| Google OAuth client for production | With the first public go-live, once 001-mvp/002-google-sign-in is merged | Separate project and client with redirect address `https://<domain>/auth/google/callback`; verify the domain, publish real privacy policy and terms (Q-2), set publishing status to In production and verify branding | A real sign-in works at the public address |
| Trademark check of the pick symbol | Before registering the brand or printing anything; not needed to ship 008-design-system | Search existing marks in music education and music software ([brand § 3](../../../docs/system-design/05-brand.md#3-not-defined)) | Result recorded next to `docs/system-design/05-brand.md` |

## Coverage map

### guitar-ritual/

Requirements in the same group may be split across files; the identifier in parentheses shows which part went where.

#### 00-overview.md

| Source section | Covered by |
|---|---|
| § 1 Vision | Not sliced — context; the vision line is on the sign-in screen in 001-mvp/001-skeleton.md |
| § 2 Problem | Not sliced — motivation; drives the wave order |
| § 3 Target audience | Not sliced — detailed in 01-personas-and-jobs.md |
| § 4 Scope of the first version | Not sliced — groups 4.1 and 4.2 |
| § 4.1 In scope | Not sliced — summary; each area is in the FR rows below |
| § 4.2 Out of scope | Not sliced — exclusions; cited in the files' scope boundaries |
| § 5 Success metrics | 004-progress/003-usage-metrics.md |
| § 6 Constraints | 001-mvp/001-skeleton.md (C-4, C-5, C-7, C-8); 001-mvp/002-google-sign-in.md (C-1); 001-mvp/004-video-clips.md (C-2); 003-exercise-material/005-backing-audio.md (C-3); 005-account-and-languages/001-english-interface.md (C-6) |
| § 7 Context | Not sliced — standalone product, no integration to migrate |
| § 8 File map | Not sliced — navigation |

#### 01-personas-and-jobs.md

| Source section | Covered by |
|---|---|
| § 1 Primary personas | Not sliced — group heading |
| § P-1 The beginner | 002-ready-made-plans/002-ready-made-plans-gallery.md, 002-ready-made-plans/003-copy-plan.md |
| § P-2 The self-taught intermediate player | Not sliced — reference persona; shapes 001-mvp/004, 007, 008 and wave 003 |
| § P-3 The advanced or professional player | Not sliced — shapes wave 003 and 003-exercise-material/004-manual-drawing.md |
| § P-4 The sharer | 006-community-gallery/001-publish-plan.md, 006-community-gallery/002-manage-publication.md |
| § 2 Secondary personas | Not sliced — group heading |
| § P-5 The product team | 001-mvp/009-template-exercises.md, 006-community-gallery/004-team-moderation.md |
| § 3 Jobs to be done | Not sliced — A/B/C priorities used to order the waves |
| § 4 Edge users | 001-mvp/001-skeleton.md (phone, keyboard); 003-exercise-material/002-fretboard-scales-and-chords.md (left-handed, color blindness); 003-exercise-material/001-tablature.md (keyboard on the staff); 007-microphone-tools/001-tuner.md and 002-recorder.md (no microphone); 001-mvp/003-exercise-library.md (heavy user) |

#### 02-user-journeys.md

| Source section | Covered by |
|---|---|
| § J-1 First access and sign-in | 001-mvp/002-google-sign-in.md |
| § J-2 Start from a ready-made plan | 002-ready-made-plans/002-ready-made-plans-gallery.md, 002-ready-made-plans/003-copy-plan.md |
| § J-3 Create a complete exercise | 001-mvp/003-exercise-library.md, 001-mvp/004-video-clips.md, wave 003-exercise-material |
| § J-4 Build the weekly plan | 001-mvp/005-weekly-plan.md |
| § J-5 Practice the day's session | 001-mvp/006-daily-session.md, 001-mvp/007-clip-player.md, 001-mvp/008-metronome-and-clean-tempo.md |
| § J-6 Track progress | 004-progress/001-progress-screen.md |
| § J-7 Publish a plan to the gallery | 006-community-gallery/001-publish-plan.md, 006-community-gallery/002-manage-publication.md |
| § J-8 Find and copy someone else's plan | 002-ready-made-plans/003-copy-plan.md, 006-community-gallery/001-publish-plan.md |
| § J-9 Report a plan | 006-community-gallery/003-report-publication.md, 006-community-gallery/004-team-moderation.md |
| § J-10 Use the tuner and recorder for the first time | 007-microphone-tools/001-tuner.md, 007-microphone-tools/002-recorder.md |
| § J-11 Sign out and close the account | 001-mvp/002-google-sign-in.md (sign out), 005-account-and-languages/003-delete-account.md |

#### 03-functional-requirements.md

| Source section | Covered by |
|---|---|
| § FR-1 Access and account | 001-mvp/002-google-sign-in.md (1.1–1.10, 1.12, 1.13); 001-mvp/001-skeleton.md (links in 1.2); 005-account-and-languages/003-delete-account.md (1.11); 005-account-and-languages/002-export-data.md (1.14) |
| § FR-2 Exercise library | 001-mvp/003-exercise-library.md (2.1–2.6, 2.8); 001-mvp/009-template-exercises.md (2.7); 001-mvp/005-weekly-plan.md (2.9); 001-mvp/008-metronome-and-clean-tempo.md (2.10) |
| § FR-3 Exercise editor: general information | 001-mvp/003-exercise-library.md |
| § FR-4 Exercise editor: video clips | 001-mvp/004-video-clips.md; 001-mvp/007-clip-player.md (4.7) |
| § FR-5 Exercise editor: audio | 003-exercise-material/005-backing-audio.md |
| § FR-6 Exercise editor: tablature | 003-exercise-material/001-tablature.md |
| § FR-7 Exercise editor: guitar fretboard | Not sliced — groups the four subsections below |
| § FR-7 Content | 003-exercise-material/002-fretboard-scales-and-chords.md; 003-exercise-material/004-manual-drawing.md (manual mode in 7.1) |
| § FR-7 Degrees | 003-exercise-material/002-fretboard-scales-and-chords.md |
| § FR-7 Region and display | 003-exercise-material/002-fretboard-scales-and-chords.md (7.17–7.20, whole neck); 003-exercise-material/003-fretboard-regions.md (7.13–7.16) |
| § FR-7 Manual drawing | 003-exercise-material/004-manual-drawing.md |
| § FR-8 Study plan | Not sliced — groups the two subsections below |
| § FR-8 Plans | 002-ready-made-plans/001-multiple-plans.md (8.1, 8.3, 8.4); 001-mvp/005-weekly-plan.md and 002-ready-made-plans/002-ready-made-plans-gallery.md (8.2); 006-community-gallery/002-manage-publication.md (published indicator in 8.4) |
| § FR-8 Week and blocks | 001-mvp/005-weekly-plan.md (the 8.13 tools also land in 003/002, 007/001, 007/002) |
| § FR-9 Practice session | Not sliced — groups the four subsections below |
| § FR-9 Structure | 001-mvp/006-daily-session.md |
| § FR-9 Timer | 001-mvp/006-daily-session.md |
| § FR-9 Exercise material | 001-mvp/007-clip-player.md (9.10, 9.12–9.15); 003-exercise-material/001-tablature.md (9.11); 003-exercise-material/005-backing-audio.md (9.16); 001-mvp/008-metronome-and-clean-tempo.md (9.17) |
| § FR-9 Wrap-up | 001-mvp/006-daily-session.md |
| § FR-10 Metronome | 001-mvp/008-metronome-and-clean-tempo.md |
| § FR-11 Tuner | 007-microphone-tools/001-tuner.md |
| § FR-12 Fretboard & scales during practice | 003-exercise-material/002-fretboard-scales-and-chords.md |
| § FR-13 Recorder | 007-microphone-tools/002-recorder.md |
| § FR-14 Tempo log and progress | 001-mvp/008-metronome-and-clean-tempo.md (14.1–14.4); 004-progress/001-progress-screen.md (14.5–14.9, 14.11); 004-progress/002-previous-weeks.md (14.10) |
| § FR-15 Public gallery | Not sliced — groups the two subsections below |
| § FR-15 Publish | 006-community-gallery/001-publish-plan.md (15.1–15.4); 006-community-gallery/002-manage-publication.md (15.12, 15.13) |
| § FR-15 Find and copy | 002-ready-made-plans/002-ready-made-plans-gallery.md (15.5–15.8); 002-ready-made-plans/003-copy-plan.md (15.9–15.11, 15.14, 15.15); 006-community-gallery/001-publish-plan.md (15.16, team × user filter in 15.6) |
| § FR-16 Team content | 001-mvp/009-template-exercises.md (16.1, 16.5); 002-ready-made-plans/002-ready-made-plans-gallery.md (16.2, 16.3, 16.5); 005-account-and-languages/001-english-interface.md (16.4) |
| § FR-17 Reports | 006-community-gallery/003-report-publication.md (17.1–17.5, 17.8); 006-community-gallery/004-team-moderation.md (17.6, 17.7) |
| § FR-18 Language | 005-account-and-languages/001-english-interface.md |

#### 04-data-model.md

| Source section | Covered by |
|---|---|
| § 1 Overview | Not sliced — diagram; each entity is mapped below |
| § 2 Entities | Not sliced — group heading |
| § DM-1 User | 001-mvp/002-google-sign-in.md (language in 005/001, active plan in 002/001) |
| § DM-2 Exercise | 001-mvp/003-exercise-library.md (origin in 001-mvp/009, tuning in 003/001) |
| § DM-3 Video clip | 001-mvp/004-video-clips.md |
| § DM-4 Audio | 003-exercise-material/005-backing-audio.md |
| § DM-5 Tablature | 003-exercise-material/001-tablature.md |
| § DM-6 Fretboard diagram | 003-exercise-material/002-fretboard-scales-and-chords.md, 003-fretboard-regions.md, 004-manual-drawing.md |
| § DM-7 Plan | 001-mvp/005-weekly-plan.md, 002-ready-made-plans/001-multiple-plans.md |
| § DM-8 Block | 001-mvp/005-weekly-plan.md |
| § DM-9 Day's session state | 001-mvp/006-daily-session.md |
| § DM-10 Completed session | 001-mvp/006-daily-session.md, 004-progress/001-progress-screen.md |
| § DM-11 Tempo log entry | 001-mvp/008-metronome-and-clean-tempo.md, 004-progress/001-progress-screen.md |
| § DM-12 Publication | 002-ready-made-plans/002-ready-made-plans-gallery.md, 006-community-gallery/001-publish-plan.md |
| § DM-13 Report | 006-community-gallery/003-report-publication.md |
| § DM-14 Recording | 007-microphone-tools/002-recorder.md |
| § 3 Lifecycles | 006-community-gallery/002-manage-publication.md, 006-community-gallery/004-team-moderation.md (publication); 001-mvp/006-daily-session.md (block in the session) |
| § 4 Integrity rules | 002-ready-made-plans/001-multiple-plans.md (DR-1); 001-mvp/005-weekly-plan.md (DR-2, DR-3, DR-8); 001-mvp/008-metronome-and-clean-tempo.md (DR-3); 006-community-gallery/002-manage-publication.md (DR-4); 002-ready-made-plans/003-copy-plan.md (DR-5); 005-account-and-languages/003-delete-account.md (DR-6); 006-community-gallery/001-publish-plan.md (DR-7) |

#### 05-integrations.md

| Source section | Covered by |
|---|---|
| § INT-1 Identity provider | 001-mvp/002-google-sign-in.md |
| § INT-2 Video platform | 001-mvp/004-video-clips.md, 001-mvp/007-clip-player.md |
| § INT-3 External audio | 003-exercise-material/005-backing-audio.md |
| § INT-4 Device microphone | 007-microphone-tools/001-tuner.md, 007-microphone-tools/002-recorder.md |
| § INT-5 On-device storage | 007-microphone-tools/002-recorder.md |
| § INT-6 Report channel | 006-community-gallery/003-report-publication.md |
| § INT-7 Team operations | 001-mvp/009-template-exercises.md (load templates); 002-ready-made-plans/002-ready-made-plans-gallery.md (load ready-made plans); 006-community-gallery/004-team-moderation.md (withdraw, restore, review) |
| § INT-8 Usage measurement | 004-progress/003-usage-metrics.md |

#### 06-non-functional-requirements.md

| Source section | Covered by |
|---|---|
| § NFR-1 Performance | 001-mvp/001-skeleton.md (1.1); 001-mvp/006-daily-session.md and 007-clip-player.md (1.2); 001-mvp/005-weekly-plan.md (1.3); 001-mvp/003-exercise-library.md and 002-ready-made-plans/002-ready-made-plans-gallery.md (1.4) |
| § NFR-2 Scale and availability | 001-mvp/001-skeleton.md (2.1, 2.4, 2.6); 001-mvp/003, 002-ready-made-plans/001, 004-progress/002 (2.2); 002-ready-made-plans/002 (2.3); 006-community-gallery/003 (2.5) |
| § NFR-3 Security | 001-mvp/001-skeleton.md (3.1); 001-mvp/002-google-sign-in.md (3.2–3.4); 003-exercise-material/005 and 006-community-gallery/001 (3.5); 001-mvp/009 and 006-community-gallery/004 (3.6); 002-ready-made-plans/003, 006-community-gallery/001, 006-community-gallery/003 (3.7) |
| § NFR-4 Privacy | 001-mvp/002 (4.1, 4.2); 006-community-gallery/001 (4.3); 007-microphone-tools/001 (4.4); 005-account-and-languages/002 and 003 (4.5); 004-progress/003 (4.6); 006-community-gallery/003 (4.7) |
| § NFR-5 Accessibility | 001-mvp/001-skeleton.md (baseline), with specific scenarios in each file; 003-exercise-material/001, 002, 004 (5.4, 5.5) |
| § NFR-6 Internationalization | 001-mvp/001-skeleton.md (text catalog); 005-account-and-languages/001-english-interface.md |
| § NFR-7 Observability | 001-mvp/001 (7.2); 001-mvp/002 (7.3, sign-in); 004-progress/003 (7.1); 006-community-gallery/003 (7.3, reports); 001-mvp/009 and 006-community-gallery/004 (7.4) |
| § NFR-8 Compliance | 001-mvp/001 (8.2); 005-account-and-languages/002 (8.1); 006-community-gallery/004 (8.4); 001-mvp/002 and 001-mvp/004 (8.5); 8.3 and 8.6 not sliced — content of the terms of use, outside the product (Q-2, Q-12) |
| § NFR-9 Timing and audio accuracy | 001-mvp/008 (9.1, 9.2, 9.7); 001-mvp/006 (9.3); 001-mvp/007 (9.6); 007-microphone-tools/001 (9.4, 9.5) |

#### 07-architecture-overview.md

| Source section | Covered by |
|---|---|
| § 1 Division principle | Not sliced — guidance for `/speckit.plan`; the visible effect ("practice never stalls") is in 001-mvp/006 and 008 |
| § 2 Diagram | Not sliced — guidance for `/speckit.plan` |
| § 3 Components on the device | Not sliced — group heading |
| § Interface | Not sliced — guidance for `/speckit.plan` |
| § Practice engine | Not sliced — guidance for `/speckit.plan`; behavior in 001-mvp/006 |
| § Local audio | Not sliced — guidance for `/speckit.plan`; behavior in 001-mvp/008 and wave 007 |
| § Local recordings | Not sliced — guidance for `/speckit.plan`; behavior in 007-microphone-tools/002 |
| § 4 Central part components | Not sliced — guidance for `/speckit.plan` |
| § 5 Communication patterns | Not sliced — guidance for `/speckit.plan`; visible effects in 001-mvp/005 (background saving), 002-ready-made-plans/003 (all or nothing), 006-community-gallery/003 (guaranteed delivery) |
| § 6 Trust boundaries | Not sliced — guidance for `/speckit.plan`; effects in 003-exercise-material/005 and 006-community-gallery/001 |
| § 7 Decisions left to the technical design | Not sliced — belongs to `/speckit.plan` |

#### 08-edge-cases-and-error-handling.md

| Source section | Covered by |
|---|---|
| § Principles | Not sliced — applied in every file ("practice never stalls" in 001-mvp/006 and 007) |
| § 1 Access | 001-mvp/002-google-sign-in.md (EC-1.1–1.4, 1.6, 1.7); 001-mvp/006-daily-session.md (EC-1.5) |
| § 2 Exercises | 001-mvp/003 (EC-2.1, 2.9, 2.10); 001-mvp/004 (EC-2.2); 001-mvp/007 (EC-2.3); 003-exercise-material/005 (EC-2.4, 2.5); 003-exercise-material/001 (EC-2.6, 2.8); 003-exercise-material/002 and 003 (EC-2.7); 003-exercise-material/004 (EC-2.8) |
| § 3 Plan | 001-mvp/005-weekly-plan.md (EC-3.1–3.5, 3.8); 002-ready-made-plans/001 (EC-3.6); 006-community-gallery/002 (EC-3.7) |
| § 4 Practice session | 001-mvp/006 (EC-4.1–4.4, 4.8, 4.9); 001-mvp/007 (EC-4.5, 4.12); 001-mvp/008 (EC-4.6, 4.7, 4.10, 4.11) |
| § 5 Connection | 001-mvp/001 (EC-5.4); 001-mvp/005 (EC-5.2, 5.3); 001-mvp/006 (EC-5.1) |
| § 6 Microphone, tuner, and recorder | 007-microphone-tools/001-tuner.md (EC-6.1–6.5); 007-microphone-tools/002-recorder.md (EC-6.1–6.3, 6.6–6.8) |
| § 7 Progress | 004-progress/001-progress-screen.md |
| § 8 Gallery | 002-ready-made-plans/002 (EC-8.2); 002-ready-made-plans/003 (EC-8.3–8.5); 001-mvp/004 and 003-exercise-material/005 (EC-8.6); 006-community-gallery/001 (EC-8.1, 8.7, 8.11); 006-community-gallery/002 (EC-8.8); 006-community-gallery/003 (EC-8.9, 8.10) |
| § 9 Language | 005-account-and-languages/001-english-interface.md |

#### 09-assumptions-and-open-questions.md

| Source section | Covered by |
|---|---|
| § 1 Decisions confirmed in the interview | Not sliced — already reflected in the constraints and the files |
| § 2 Assumptions | Not sliced — each assumption is built into the file that uses it; confirm before the matching wave |
| § 3 Open questions | Not sliced — listed under [Open questions](#open-questions) with the file each one gates |
| § 4 Discrepancies between the design and this specification | Not sliced — design gaps; G-2, G-3, G-4 need screens before waves 001–002, G-5 before 007, G-6 before 005 |

#### 10-glossary.md

| Source section | Covered by |
|---|---|
| Glossary (whole document) | Not sliced — reference |

### docs/system-design/

Components the design defines for features not built yet are not sliced into wave 008; they apply when the wave that builds the feature runs (see the note under wave 008).

#### README.md

| Source section | Covered by |
|---|---|
| § Where the values come from | Not sliced — provenance |
| § A note on language | Not sliced — documentation convention |
| § Files | Not sliced — navigation |
| § Principles | 008-design-system/001-foundations-and-shell.md (all six; "practice comes first" in 007) |
| § Using the tokens | 008-design-system/001-foundations-and-shell.md |
| § Status of the open points | Not sliced — status report; each item is mapped in its own section below |
| § Decisions taken on December 8, 2026 | 008-design-system/001 (symbol, control borders); fretboard "No text" removal applies in 003-exercise-material/002; active-plan deletion applies in 002-ready-made-plans/001 |
| § What is still open | 008-design-system/002 (theme location, light screens); 008-design-system/008 (landing phone width); 008-design-system/001 (tab icon); trademark check in Manual items; English review in 005-account-and-languages/001 |

#### 01-foundations.md

| Source section | Covered by |
|---|---|
| § 1 Color (1.1–1.7) | 008-design-system/001-foundations-and-shell.md (dark values, control borders, accent, data colors with text); 1.5 recording color applies in 007-microphone-tools/002; 1.6 instrument colors apply in wave 003 |
| § 2 Typography | 008-design-system/001-foundations-and-shell.md |
| § 3 Spacing | 008-design-system/001-foundations-and-shell.md |
| § 4 Radii | 008-design-system/001-foundations-and-shell.md |
| § 5 Borders and elevation | 008-design-system/001-foundations-and-shell.md |
| § 6 Icons | 008-design-system/001-foundations-and-shell.md |
| § 7 Motion | 008-design-system/001-foundations-and-shell.md |
| § 8 Themes (8.1–8.4) | 008-design-system/002-theme-preference.md |

#### 02-components.md

| Source section | Covered by |
|---|---|
| § 1 Button | 008-design-system/001-foundations-and-shell.md; two-step delete in 008-design-system/005 |
| § 2 Selection: the single rule | 008-design-system/001-foundations-and-shell.md; applied in 005, 006, 007 |
| § 3 Text field | 008-design-system/001-foundations-and-shell.md; inline form and errors in 008-design-system/005 |
| § 4 Stepper | 008-design-system/005-exercise-screens.md, 008-design-system/006-plan-screen.md |
| § 5 Card and well | 008-design-system/005-exercise-screens.md, 006, 007 (emphasis card) |
| § 6 Navigation | 008-design-system/001-foundations-and-shell.md |
| § 7 Page header | 008-design-system/001-foundations-and-shell.md |
| § 8 Notices | 008-design-system/003-system-states.md, 008-design-system/004-sign-in-screen.md |
| § 9 Bars | 008-design-system/007-practice-screen.md (session progress, clip position); tempo meter applies in 004-progress/001 |
| § 10 Stat | 008-design-system/006-plan-screen.md (inline stat); stat card applies in 004-progress/001 |
| § 11 Small marks | 008-design-system/005-exercise-screens.md (category dot, definition list), 008-design-system/007-practice-screen.md (order number) |

#### 03-domain-components.md

| Source section | Covered by |
|---|---|
| § 1 Plan week | 008-design-system/006-plan-screen.md |
| § 2 Plan block | 008-design-system/006-plan-screen.md |
| § 3 Side library item | 008-design-system/006-plan-screen.md |
| § 4 Selected block editor | 008-design-system/006-plan-screen.md |
| § 5 Session block list | 008-design-system/007-practice-screen.md |
| § 6 Block timer | 008-design-system/007-practice-screen.md |
| § 7 Tempo log | 008-design-system/007-practice-screen.md |
| § 8 Metronome | 008-design-system/007-practice-screen.md |
| § 9 Tuner | Not sliced — applies in 007-microphone-tools/001-tuner.md |
| § 10 Recorder | Not sliced — applies in 007-microphone-tools/002-recorder.md |
| § 11 Guitar fretboard | Not sliced — applies in 003-exercise-material/002, 003, 004 |
| § 12 Degree grid | Not sliced — applies in 003-exercise-material/002-fretboard-scales-and-chords.md |
| § 13 Tablature | Not sliced — applies in 003-exercise-material/001-tablature.md |
| § 14 Video clip player | 008-design-system/005-exercise-screens.md, 008-design-system/007-practice-screen.md |
| § 15 Clip and audio lists (editor) | 008-design-system/005-exercise-screens.md (clips); audio rows apply in 003-exercise-material/005 |
| § 16 Exercise row | 008-design-system/005-exercise-screens.md |
| § 17 Minutes per day chart | Not sliced — applies in 004-progress/001-progress-screen.md |
| § 18 Per-exercise tempo row | Not sliced — applies in 004-progress/001-progress-screen.md |
| § 19 Sign-in screen | 008-design-system/004-sign-in-screen.md |
| § 20 Gallery plan card | Not sliced — applies in 002-ready-made-plans/002 and 006-community-gallery/001 |
| § 21 Published plan view | Not sliced — applies in 002-ready-made-plans/002 and 003 |
| § 22 Report panel | Not sliced — applies in 006-community-gallery/003-report-publication.md |
| § 23 Plan list row | Not sliced — applies in 002-ready-made-plans/001 and 006-community-gallery/002 |
| § 24 Publish panel | Not sliced — applies in 006-community-gallery/001-publish-plan.md |
| § 25 Landing page | 008-design-system/008-landing-page.md |
| § 26 Tool and system states | 008-design-system/003-system-states.md |

#### 04-patterns.md

| Source section | Covered by |
|---|---|
| § 1 Layout | 008-design-system/001-foundations-and-shell.md (structure, widths); per-screen columns in 004–007 |
| § 2 Action hierarchy | 008-design-system/001-foundations-and-shell.md |
| § 3 Interaction states | 008-design-system/001-foundations-and-shell.md |
| § 3.1 Loading and saving | 008-design-system/003-system-states.md |
| § 3.2 Offline | 008-design-system/003-system-states.md (audio row state applies in 003-exercise-material/005) |
| § 4 Accessibility | 008-design-system/001-foundations-and-shell.md (baseline), with screen-specific scenarios in 003–008 |
| § 5 Copy | 008-design-system/004, 005, 006, 007 (copy aligned per screen) |
| § 6 Language | 008-design-system/004–007 (Portuguese copy aligned, English kept in step); switching language stays in 005-account-and-languages/001 |
| § 7 Checklist for a new component | Not sliced — review checklist for every later wave |

#### 05-brand.md

| Source section | Covered by |
|---|---|
| § 1 Wordmark | 008-design-system/001-foundations-and-shell.md, 008-design-system/004-sign-in-screen.md |
| § 2 Symbol | 008-design-system/001-foundations-and-shell.md (lockup, tab icon), 008-design-system/008-landing-page.md (full symbol) |
| § 3 Not defined | Manual items (trademark check); app icons and link preview not sliced — not designed |

#### 06-screens.md

| Source section | Covered by |
|---|---|
| § 1 How to use this folder | Not sliced — guidance for `/speckit.plan` |
| § 2 Screens | 008-design-system/004–008 (Sign in, Plan, Session, Exercise editor and list, Landing); remaining screens apply in waves 002, 004, 006, 007 |
| § 3 What each source shows beyond the picture | 008-design-system/004–008 (states per screen) |
| § 4 How the pictures were made | Not sliced — provenance |
| § 5 Defects found while capturing, and fixed | 008-design-system/006-plan-screen.md (long names in day columns); tablature mark spacing applies in 003-exercise-material/001 |

#### Token and string files

| Source | Covered by |
|---|---|
| `tokens.json`, `tokens.light.json`, `tokens.css` | 008-design-system/001 (dark), 002 (light) |
| `strings.pt-BR.json`, `strings.en-US.json` | 008-design-system/004–007 (copy aligned per screen) |

## Open questions

1. **Q-1 — Team operations without screens** (report channel, withdrawal and loading tool, owners, response time) → gates 001-mvp/009, 002-ready-made-plans/002 and all of wave 006. The biggest risk in scope.
2. **Q-2 — Terms of use and privacy policy texts** → 001-mvp/001 (placeholder version possible), 006-community-gallery/001.
3. **Q-3 — Other providers and merging accounts** → 001-mvp/002.
4. **Q-4 — Per-user limits** (exercises, plans, clips, measures, publications) → 001-mvp/003, 003-exercise-material/001, 006-community-gallery/001.
5. **Q-5 — Gallery topic list** → 002-ready-made-plans/002.
6. **Q-6 — Sorting by popularity** → 002-ready-made-plans/002.
7. **Q-7 — Notifying people who copied of changes to the original** → 002-ready-made-plans/003, 006-community-gallery/002.
8. **Q-8 / A-12 — Maximum length and syncing of recordings** → 007-microphone-tools/002.
9. **Q-9 — CAGED as a region or exact fingering** → 003-exercise-material/003.
10. **Q-10 — Checking video and audio links** → 001-mvp/004, 003-exercise-material/005.
11. **Q-11 — Laws beyond Brazil's** → 005-account-and-languages/002 and 003.
12. **Q-12 — Minimum age** → 001-mvp/002, wave 006.
13. **Q-13 — Automatic hiding after reports** → 006-community-gallery/003.
14. **Q-14 — Numeric targets for M-1 to M-4** → 004-progress/003.
15. **Q-15 — NFR-1, NFR-2 and NFR-9 numbers as acceptance criteria** → 001-mvp/001, 006, 007, 008; 007-microphone-tools/001.
16. **Q-16 — Study streaks** → 004-progress/001.
17. **Q-17 — Another day's session and more than one session per day** → 001-mvp/006, 004-progress/001.
18. **Q-18 — Volume and authorship of team content at launch** → 001-mvp/009, 002-ready-made-plans/002.
19. **Q-19 — Light theme in addition to dark** → 001-mvp/001 (does not block; decide before the final design).
20. **Constraint C-6 (both languages at launch)** — English is in wave 005, as agreed at calibration. If the public launch happens before wave 005, move 005-account-and-languages/001 ahead of the launch.
21. **Where the theme choice lives** — not designed; 008-design-system/002 places it in the account menu panel. Q-19 is decided: dark default plus light, chosen per account.
22. **Landing page claims before English ships** — the design says "in Portuguese and English"; interim copy must say Portuguese only until wave 005 → 008-design-system/008.
23. **Landing page and light screens at phone width** — not designed or looked at → 008-design-system/002, 008-design-system/008.
24. **Long exercise names in day columns** — known design defect, two-line clamp proposed → 008-design-system/006.
25. **Proposed numbers** (300 ms skeleton delay, 16-point tab icon legibility) are untested → 008-design-system/003, 008-design-system/001.
