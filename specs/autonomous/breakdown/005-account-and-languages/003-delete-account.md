# 005-account-and-languages / 003 — Delete account

**Source:** [§ FR-1 Access and account](../../guitar-ritual/03-functional-requirements.md#fr-1-access-and-account), [§ J-11 Sign out and close the account](../../guitar-ritual/02-user-journeys.md#j-11-sign-out-and-close-the-account), [§ 4 Integrity rules](../../guitar-ritual/04-data-model.md#4-integrity-rules), [§ NFR-4 Privacy](../../guitar-ritual/06-non-functional-requirements.md#nfr-4-privacy), [§ 8 Gallery](../../guitar-ritual/08-edge-cases-and-error-handling.md#8-gallery)

**Prerequisites:** 001-mvp/002-google-sign-in, 005-account-and-languages/002-export-data.

## Prompt

> The user closes their own account without contacting support. In the account menu, "Delete account" opens an explanation of what will be erased — exercises, plans, blocks, tempo log entries, completed sessions and gallery publications — and suggests exporting the data first. Deletion requires explicit confirmation (for example, typing a confirmation word). Once confirmed, the system erases the data and ends the sign-in session, returning to the sign-in screen. Plans other users have already copied are not affected: copies are independent and keep the author's name as it was at copy time. Local recordings are out of the system's reach; the screen says they stay on the device until the user clears the browser data.
>
> Scenarios: when the user confirms deletion, they return to the sign-in screen and, signing in again with the same Google account, start from scratch as a new user. When they cancel at confirmation, nothing changes. When another user had copied one of their plans, the copy stays intact, with all exercises. When deletion fails midway, nothing is left half-done: the user is told and can retry.

## Scope boundary

Does not include a grace period or recovery of a deleted account — not in the specification.
