# Non-functional requirements

The numbers in this file are proposals of this specification, sized for the scale given in the interview (up to one thousand users in the first year). None of them has been measured. All must be confirmed by the Team before becoming acceptance criteria (Q-15).

## NFR-1. Performance

| ID | Requirement |
|---|---|
| NFR-1.1 | The Plan, Exercises, Gallery, and Progress screens become usable within 2 seconds on a typical home connection. |
| NFR-1.2 | The practice session becomes usable within 2 seconds. The video player and audio load afterward, without blocking the timer and metronome. |
| NFR-1.3 | Changes to the plan and in the exercise editor appear on screen immediately; saving happens in the background. |
| NFR-1.4 | Search in the library and the gallery responds as the user types, with no confirm action. |

## NFR-2. Scale and availability

| ID | Requirement |
|---|---|
| NFR-2.1 | The product serves up to one thousand registered users and one hundred concurrent users without noticeable degradation. |
| NFR-2.2 | Per user, the product supports at least 500 exercises, 50 plans, and five years of tempo history. |
| NFR-2.3 | The gallery supports at least 5,000 publications with search and filtering within NFR-1.1. |
| NFR-2.4 | The product is available 99.5% of the time each month, excluding announced maintenance windows. |
| NFR-2.5 | No report is lost: reports whose forwarding fails are resent until confirmed. |
| NFR-2.6 | User data has a daily backup, with tested recovery. |

## NFR-3. Security

| ID | Requirement |
|---|---|
| NFR-3.1 | All communication between the device and the product is encrypted. |
| NFR-3.2 | The product does not store user passwords. Identity is always confirmed by the provider (INT-1) or, from wave 012, by a one-time link sent to the user's email. |
| NFR-3.3 | A user can only read and change their own exercises, plans, entries, and sessions. Other users' content is accessible only through publications in the gallery. |
| NFR-3.4 | The sign-in session expires after a period of inactivity and can be ended by the user (FR-1.10). |
| NFR-3.5 | All text and every address entered by users is treated as untrusted data when displayed to other users, especially in the gallery. Audio addresses are accepted only with a secure protocol. |
| NFR-3.6 | Team operations (INT-7) require their own identity and explicit authorization, separate from regular user accounts. |
| NFR-3.7 | The product limits the frequency of actions that can be abused: publications, copies, and reports per user per period. |

## NFR-4. Privacy

| ID | Requirement |
|---|---|
| NFR-4.1 | The product collects only name, email, and photo from the provider. Beyond that it stores only what a feature needs: a display name for accounts created by email, reminder settings, and subscription and payment records without card data. |
| NFR-4.2 | The email is never shown to other users. |
| NFR-4.3 | Publishing a plan requires confirmation after the user sees exactly what becomes public (FR-15.3). |
| NFR-4.4 | Microphone audio does not leave the device (INT-4). |
| NFR-4.5 | The user gets a copy of their own data and deletes their account without depending on support (FR-1.11). |
| NFR-4.6 | Usage measurement data (INT-8) does not contain the content of exercises, notes, or plans. |
| NFR-4.7 | The reporter's identity is known to the Team and never shown to the publication's author. |
| NFR-4.8 | A community plan published before the gallery opened to visitors becomes readable by them only after its author agrees. |

## NFR-5. Accessibility

The product meets the international web content accessibility guidelines at the intermediate level (AA).

| ID | Requirement |
|---|---|
| NFR-5.1 | Every action is possible with the keyboard alone, with visible focus and a navigation order consistent with reading order. |
| NFR-5.2 | Every control has an accessible name. Icon-only buttons have a text label. |
| NFR-5.3 | Toggle controls report their state (on or off, selected or not) to assistive technologies. |
| NFR-5.4 | The tablature staff and the fretboard are keyboard-operable: each position reports string, measure or fret, and content. |
| NFR-5.5 | No information depends on color alone. Categories have names; degrees on the fretboard have text and a legend; block states have text. |
| NFR-5.6 | All screens work from 320 to 1920 points wide. On narrow screens, columns stack and wide areas (week, tablature, fretboard, degree grid) scroll within their own box. |
| NFR-5.7 | Text has a minimum contrast of 4.5 to 1 with the background; large text and essential graphic elements, 3 to 1. |
| NFR-5.8 | Touch targets are at least 44 points, except the tablature and fretboard cells, which have a keyboard alternative and an on-screen numeric keypad. |
| NFR-5.9 | Notices that appear without user action (block time up, validation error, sign-in canceled) are announced to assistive technologies. |
| NFR-5.10 | The time-up notice is both audible and visual. The metronome click has a visual equivalent (FR-10.3). |
| NFR-5.11 | The product respects the system preference for reduced motion. |

## NFR-6. Internationalization

| ID | Requirement |
|---|---|
| NFR-6.1 | All interface text exists in Portuguese and in English. No text is hard-coded in one language. |
| NFR-6.2 | Dates, times, and numbers follow the format of the chosen language. |
| NFR-6.3 | Adding a third language does not require changing the product's behavior, only supplying the texts. |
| NFR-6.4 | Texts with plurals and inserted values (for example "3 of 11 exercises") are correct in both languages. |
| NFR-6.5 | The interface accommodates texts up to 40% longer than those in the design without truncating or overlapping. |

## NFR-7. Observability

| ID | Requirement |
|---|---|
| NFR-7.1 | The Team tracks metrics M-1 to M-4 without querying raw data. |
| NFR-7.2 | Errors that prevent a user action are logged with enough context to reproduce them, with no personal data beyond the user identifier. |
| NFR-7.3 | The Team is alerted when sign-in through the provider fails above a threshold or when report forwarding builds up a backlog. |
| NFR-7.4 | Every Team operation (INT-7) generates a permanent record with author, date, and target. |

## NFR-8. Compliance

| ID | Requirement |
|---|---|
| NFR-8.1 | The processing of personal data follows Brazil's General Data Protection Law (LGPD). Since the interface exists in English and access is open, the Team evaluates whether other countries' laws apply (Q-11). |
| NFR-8.2 | Terms of use and the privacy policy are published and accessible from the sign-in screen before first access. |
| NFR-8.3 | The terms of use define what cannot be published in the gallery and the user's responsibility for the links they publish. |
| NFR-8.4 | There is a procedure, outside the product, to receive and handle content takedown requests from rights holders. |
| NFR-8.5 | Use of the identity provider and the video platform follows the terms of each. |
| NFR-8.6 | The minimum age of use, and of buying Pro, is defined in the terms (Q-12). |
| NFR-8.7 | Before sales open, the terms state the prices, the renewal and cancellation rules, and the refund rule. |

## NFR-9. Timing and audio accuracy

Domain-specific requirements. A music study tool with inaccurate timing is worse than none.

| ID | Requirement |
|---|---|
| NFR-9.1 | The interval between metronome clicks does not vary by more than 5 milliseconds from the set tempo, including with the tab in the background and with video playing. |
| NFR-9.2 | The metronome does not accumulate delay: after 10 minutes, the total drift is less than one click. |
| NFR-9.3 | The block timer does not fall behind when the tab is in the background or the device locks the screen; on return, it shows the correct time. |
| NFR-9.4 | The tuner detects the notes of all six strings in the three supported tunings, with a display resolution of 1 cent and an error under 3 cents. From wave 014 the same error applies to added tunings, strings, and bass. |
| NFR-9.5 | The tuner reacts to a plucked string in less than 200 milliseconds. |
| NFR-9.6 | Playback of a video clip starts less than 1 second from the set start and stops or loops less than 1 second from the end. |
| NFR-9.7 | The metronome's visual beat indicator lights up together with the click, with no noticeable delay. |
