# Integrations

The product depends on few external systems. Two of them were fixed during the interview and the design: the sign-in provider (Google) and the video platform (YouTube). The others are described at the logical level.

## INT-1. Identity provider

**Purpose.** Confirm who the user is. The product has no registration or password of its own.

**Provider in the first version.** Google. The integration is designed to accept other social network providers later, without changing the rest of the product.

| Aspect | Description |
|---|---|
| Direction | The product sends the user to the provider; the provider returns confirmation of the identity. |
| Data received | The person's identifier at the provider, name, email, photo. Nothing else is requested. |
| Data sent | No user data. |
| Frequency | At every sign-in and when the sign-in session is renewed. |
| Failures | Cancellation by the user (FR-1.7); refusal or unavailability of the provider (FR-1.8). With the provider unavailable, no one can sign in; those already signed in continue until the sign-in session expires. |
| Provider rules | The sign-in button follows the provider's brand guidelines. |

**Consequence for the model.** The account is identified by the pair of provider and identifier at the provider, not by email. When a second provider exists, it will be necessary to decide how to merge accounts belonging to the same person (Q-3).

## INT-2. Video platform

**Purpose.** Play video clips inside the practice session and the editor.

**Platform in the first version.** YouTube, in an embedded player.

| Aspect | Description |
|---|---|
| Direction | The product asks the player to play a video and controls position, pause, and speed. The player reports the current position and state. |
| Data stored by the product | Video identifier, start, end, clip name. The product neither stores nor redistributes the video. |
| Supplementary data | Video thumbnail and title, for the clip list. |
| Required behaviors | Start at a given point; detect reaching the end of the clip to stop or loop; speeds of 0.5×, 0.75×, and 1×. |
| Failures | Video removed, private, with embedding blocked by the owner, or region-restricted: the product's player shows that the video is unavailable and offers to open it on the platform (see `08-edge-cases-and-error-handling.md`). |
| Platform rules | Use of the embedded player follows the platform's terms, including the display of ads and of its own controls. |

## INT-3. External audio

**Purpose.** Play backing tracks and reference audio that the user keeps elsewhere.

| Aspect | Description |
|---|---|
| Direction | The user's device fetches the audio directly from the given address. The product neither intermediates nor copies the file. |
| Data stored by the product | Address, start, end, name, type. |
| Formats | The audio formats the user's browser plays. |
| Failures | Address down, a file the origin server does not allow to be played on another site, unsupported format: the product informs the user and offers to open the link in another tab (FR-5.6). |
| Responsibility | The content of the link belongs to whoever hosts it. The product distributes only the address, including in Gallery publications. |

The product does not check what is at the address when the user enters it. This point is open (Q-10).

## INT-4. Device microphone

**Purpose.** Tuner and recorder.

| Aspect | Description |
|---|---|
| Direction | Audio input from the device to the product, on the device itself. |
| Permission | Requested from the user the first time they open the tuner or the recorder, after an explanation (FR-11.1). |
| Audio destination | Tuner: analyzed on the device, nothing is stored. Recorder: stored on the device (INT-5). In no case does the audio leave the device. |
| Failures | No microphone, permission denied, microphone in use by another program (FR-11.6, FR-13.7). |

## INT-5. On-device storage

**Purpose.** Store the user's recordings without uploading them.

| Aspect | Description |
|---|---|
| Content | Recordings and their data (exercise, date, duration). |
| Limits | Depends on the space the browser grants. The product informs the user when space runs out and asks them to delete recordings. |
| Loss | Clearing the browser's data erases the recordings. The product warns about this (FR-13.8). |
| Other devices | Recordings do not appear on another device of the same user. |

## INT-6. Report channel

**Purpose.** Deliver each report to the Team, which has no screen inside the product.

| Aspect | Description |
|---|---|
| Direction | From the product to the Team. |
| Data sent | Publication (title and address), author, reason, comment, reporter, date. |
| Frequency | On every report. |
| Failures | If sending fails, the report is stored and sending is retried until it succeeds (NFR-2.5). The reporter receives the confirmation either way. |

The concrete form of the channel is open (Q-1).

## INT-7. Team operations

**Purpose.** Let the Team load the template content and withdraw publications, without screens in the product.

| Operation | Description |
|---|---|
| Load and update content | Template exercises and ready-made plans, in Portuguese and English (FR-16.5). |
| Withdraw publication | Changes the publication's state to "withdrawn by the Team" (FR-17.6). |
| Restore publication | Undoes a withdrawal made by mistake. |
| View reports | Lists the reports for a publication. |

Every Team operation is logged with who did it, when, and on what (NFR-7.4). Access to these operations is restricted to authorized people (NFR-3.6).

## INT-8. Usage measurement

**Purpose.** Calculate the success metrics (M-1 to M-4).

| Aspect | Description |
|---|---|
| Events | Account created, session completed, tempo logged, plan published, plan copied, report submitted. |
| Data | User identifier, event type, date. No exercise content. |
| Consent | In accordance with the privacy policy and applicable law (NFR-8). |
