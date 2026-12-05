# 005-account-and-languages / 002 — Export my data

**Source:** [§ FR-1 Access and account](../../guitar-ritual/03-functional-requirements.md#fr-1-access-and-account), [§ NFR-4 Privacy](../../guitar-ritual/06-non-functional-requirements.md#nfr-4-privacy), [§ NFR-8 Compliance](../../guitar-ritual/06-non-functional-requirements.md#nfr-8-compliance)

**Prerequisites:** 001-mvp/002-google-sign-in, 004-progress/001-progress-screen.

## Prompt

> The user gets a copy of their own data, on their own and without contacting support, as Brazil's General Data Protection Law (LGPD) requires. In the account menu, "Export my data" produces a readable file with everything the product keeps about them: account data (name, email, photo, language), exercises with all material (instructions, video clips, audio links, tablature, fretboard configuration), plans with blocks and notes, tempo log entries and completed sessions. Recorder recordings are not included, because they exist only on the device. The screen explains what the file contains before generating it.
>
> Scenarios: when a user with 40 exercises and 3 plans exports their data, they get a file with the 40 exercises, the 3 plans with their blocks, and the full history of tempos and sessions. When the user has no exercises of their own, the file contains the account and empty lists, with no error. When generation fails, the screen says so and allows retrying. When another user tries to obtain someone's export, they are refused: each person exports only their own data.

## Scope boundary

Does not include importing data back into the product.

## Open questions

- Which laws beyond Brazil's apply (Q-11)?
