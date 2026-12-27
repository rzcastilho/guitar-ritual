# Assumptions and open questions

## 1. Decisions confirmed in the interview

Recorded here to separate what was decided from what was assumed.

| Topic | Decision |
|---|---|
| Audience | Beginners, self-taught intermediate players, advanced players, and professionals. Users share plans. |
| Platform | Responsive web. |
| Business model | Free in the first version. Free and Pro tiers from wave 013 (decided December 27, 2026). |
| Success | Study consistency, tempo progress, retention, growth in sign-ups. |
| Sharing | Public gallery. A copy brings the complete plan and exercises. |
| Audio | Links to external files only. No file uploads. |
| Ready-made plans | Yes, made by the Team. |
| Other roles | None inside the product. |
| Scale | Up to one thousand users in the first year. |
| Languages | Portuguese and English. |
| Microphone | Tuner and recorder work in the first version. |
| Inappropriate content | Reported by any user; removed by the Team outside the product. |
| Access | Required, via social network; initially Google. A second way to sign in must exist before anything is sold (decided December 27, 2026). |
| Product | New and separate, called Guitar Ritual. |

## 2. Assumptions

Each assumption was adopted to complete the specification and needs confirmation.

| ID | Assumption | Where it appears |
|---|---|---|
| A-1 | The gallery is visible only to signed-in users. There is no public page for a plan for visitors. Superseded by A-26 from wave 010. | FR-1.4 |
| A-2 | Deleting the account erases everything belonging to the user, including publications, and does not affect copies made by others. | FR-1.11 |
| A-3 | Deleting an exercise removes the blocks that use it, after a confirmation stating how many there are. | FR-2.9 |
| A-4 | Tempo history survives the deletion of the exercise. | FR-2.10 |
| A-5 | Exercise names may repeat within the same account. | FR-3.12 |
| A-6 | Direct audio file links play inside the product; others open in another tab. | FR-5.6 |
| A-7 | The user can have several plans, with one active. The design shows a single plan; the gallery with copying makes several plans necessary. | FR-8.1 |
| A-8 | On a rest day, the user can practice another day's blocks. | FR-9.3 |
| A-9 | The user can mute the metronome while video or audio plays. Not in the design. | FR-9.17 |
| A-10 | An exercise without a fretboard diagram shows a notice in practice. In the prototype, a sample scale appears. | FR-12.3 |
| A-11 | Recordings stay only on the device. Follows from the decision not to allow audio uploads. | FR-13.5 |
| A-12 | There is a maximum duration per recording, to be defined. | FR-13.6 |
| A-13 | The Progress screen allows viewing previous weeks. The design shows only the current week. | FR-14.10 |
| A-14 | The gallery sorts by publication date. | FR-15.8 |
| A-15 | A plan withdrawn by the Team can only be republished after being changed. | FR-17.7 |
| A-16 | A reported publication remains visible until the Team decides. | FR-17.8 |
| A-17 | The week starts on Monday and "today" follows the user's time zone. | DR-8 |
| A-18 | The display name on publications is the name received from the provider; the user doesn't choose another. | DM-1 |
| A-19 | A publication is a snapshot of the plan; it does not automatically follow the author's edits. | FR-15.12 |
| A-20 | The gallery's list of topics is defined by the product, not typed freely. | FR-15.2 |
| A-21 | The tablature accepts frets 0 to 24; the fretboard shows frets 0 to 17, as in the design. | FR-6.6, FR-7.13 |
| A-22 | The user can get a copy of their own data. Not in the design; follows from data protection law. | FR-1.14 |
| A-23 | The personas were written for this specification and do not come from research. | `01-personas-and-jobs.md` |
| A-24 | The numbers in the non-functional requirements are proposals, not measurements. | `06-non-functional-requirements.md` |
| A-25 | Whoever copies a plan is not notified when the original changes or is withdrawn. | FR-15.14 |
| A-26 | Visitors read team plans, and community plans whose authors made them public. Plans published before that need the author's agreement. | FR-1.4, NFR-4.8 |
| A-27 | The second way to sign in is a one-time link by email. Apple can come later. | C-1, INT-9 |
| A-28 | Practice reminders go by email. | INT-9 |
| A-29 | Exercises that arrive with a copied plan do not count towards the Free limit. | PR-2 |
| A-30 | After a move to Free, the items changed most recently stay editable and the rest become read-only. | PR-3 |
| A-31 | The Free limits and the prices are starting points, not tested values. | PR-4, PR-7 |

## 3. Open questions

Ordered by impact: the first ones block design decisions.

| ID | Question | Why it matters |
|---|---|---|
| Q-1 | How does the Team operate without screens in the product? Still to be defined: the channel that receives reports, the tool for withdrawing publications and loading content, who is responsible, and the response time. | The public gallery distributes third-party links without prior review. Without defined operations, inappropriate content stays up indefinitely. This is the biggest risk in the scope. |
| Q-2 | What are the texts of the terms of use and the privacy policy? | They are required before first access (NFR-8.2) and define what can be published. |
| Q-3 | Which providers come after Google, and how are accounts of the same person at different providers merged? What happens to someone who loses their account at the provider? Partly answered by A-27 and wave 012; still open for someone who has lost their only method. | Affects the identity model from the start. |
| Q-4 | What are the per-user limits: exercises, plans, clips per exercise, measures per tablature, publications? | Without limits, a single user can degrade the gallery and search. |
| Q-5 | What is the gallery's list of topics? | Defines the filters (FR-15.6). |
| Q-6 | Should the gallery sort or highlight by popularity (number of copies)? | Changes discovery and creates an incentive to publish. |
| Q-7 | Should someone who copied a plan be notified of updates to the original and be able to pull them? | Currently the copy is independent (A-25). |
| Q-8 | Should recordings, in the future, follow the user across devices? What is the maximum duration of each? | Reopens the decision not to store audio. |
| Q-9 | Should the CAGED shapes be a fret region, as in the design, or the exact fingering of each shape? | The approximate region may include or exclude notes a teacher would expect to see. |
| Q-10 | Should the product check audio and video links when they are entered and periodically in publications? | Broken links degrade the gallery over time. |
| Q-11 | Besides Brazilian law, which others apply, given that the interface exists in English? | May require different consents and deadlines. |
| Q-12 | What is the minimum age of use? | The product attracts beginners, many of them minors; the gallery is public. |
| Q-13 | Should a publication be hidden automatically after a certain number of reports? | Reduces exposure time while the Team hasn't responded, at the cost of allowing bad-faith takedowns. |
| Q-14 | What are the numeric targets for M-1 to M-4? | Without targets, the metrics don't guide decisions. |
| Q-15 | Are the performance, availability, and accuracy numbers proposed in NFR-1, NFR-2, and NFR-9 accepted? | They become acceptance criteria. |
| Q-16 | Should the Progress screen show consecutive days of study? | It appeared in the reference tool; it is not in the current design. |
| Q-17 | Does practicing another day's blocks count as a session for the day it was practiced? Can there be more than one completed session per day? | Affects M-1 and minutes per day. |
| Q-18 | How many plans and exercises will the Team content have at launch, and who writes them? | It is the beginner's entry path (J-2). |
| Q-19 | Should the product have a light theme, in addition to the design's dark one? | Not decided. |
| Q-20 | What are the final prices, including the one for Brazil? | Blocks opening sales. |
| Q-21 | What is the refund rule? | Must be in the terms before sales open (NFR-8.7). |
| Q-22 | Do accounts created before sales open get a founder or lifetime price? | Must be decided before sales open; it cannot be offered fairly afterwards. |
| Q-23 | Can a second trial be prevented without keeping a trace of a deleted account? | Conflicts with the promise that deletion erases everything (DR-6). |

## 4. Discrepancies between the design and this specification

The design was made before the interview. The points below are specified but not yet designed, or are designed differently.

| ID | Discrepancy |
|---|---|
| G-1 | The design's exercise editor still has the area for attaching audio files. The specification accepts only links (FR-5.1). |
| G-2 | There are no screens for the gallery: list, publication page, publish, copy, report. |
| G-3 | There is no plan list or switching of the active plan. The design has a single plan. |
| G-4 | There is no empty state of the Plan for first access. |
| G-5 | Tuner and recorder are visual only in the design. The permission, listening, recording, and recordings-list states are missing. |
| G-6 | The account menu has no language switch, data export, or account deletion. |
| G-7 | The design's main menu has no Gallery item. |
| G-8 | The design's session is always Friday's; the specification uses the current day. |
| G-9 | In the design, linked audio only opens in another tab; the specification provides an embedded player when possible (FR-5.6). |
| G-10 | The design does not show the unsaved-changes notice, the exercise-in-use notice when deleting, or the offline states. |
| G-11 | The design exists only in Portuguese. |
| G-12 | The video clip preview in the editor (FR-4.7) is not designed; the list shows a placeholder instead of the thumbnail. |
