# 006-community-gallery / 001 — Publish a plan to the gallery

**Source:** [§ FR-15 Public gallery — Publish](../../guitar-ritual/03-functional-requirements.md#publish), [§ J-7 Publish a plan to the gallery](../../guitar-ritual/02-user-journeys.md#j-7-publish-a-plan-to-the-gallery), [§ P-4 The sharer](../../guitar-ritual/01-personas-and-jobs.md#p-4-the-sharer), [§ DM-12 Publication](../../guitar-ritual/04-data-model.md#dm-12-publication), [§ 4 Integrity rules](../../guitar-ritual/04-data-model.md#4-integrity-rules), [§ NFR-3 Security](../../guitar-ritual/06-non-functional-requirements.md#nfr-3-security), [§ NFR-4 Privacy](../../guitar-ritual/06-non-functional-requirements.md#nfr-4-privacy)

**Prerequisites:** 002-ready-made-plans/003-copy-plan, 005-account-and-languages/003-delete-account. Wave 006 goes public only as a whole, with team moderation (006/004) ready.

## Prompt

> Someone with a plan that works wants to publish it to help people studying the same subject, with little effort. On the Plan screen, "Publish to gallery" asks for title, description, level (beginner, intermediate, advanced) and topics from a product-defined list. Before confirming, the system shows exactly what becomes public: the week with its blocks, the complete exercises (instructions, video and audio links, tablature, fretboard) and the author's display name (their Google name). Block notes, tempo history, recordings and email are never published. Once confirmed, the publication appears in the gallery for all signed-in users, next to the team's plans, with a filter separating team plans from user plans. A publication is a snapshot of the plan at that moment. In the gallery, the user's own plans are marked as theirs. All published text and addresses are treated as untrusted and displayed as plain text. The product rate-limits publications per user. People who copy a published plan use the existing copy flow.
>
> Scenarios: when the plan has no blocks, "Publish" is unavailable with an explanation. When the user confirms, another user finds the plan by searching its title and sees "4 days · 180 min a week" and the author's name, without the email. When the description contains markup or script, it appears as literal text. When the author deletes their account, their publications leave the gallery and copies already made remain.

## Scope boundary

Does not include updating or withdrawing the publication (006-community-gallery/002) nor reports (006-community-gallery/003).

## Open questions

- Topic list (Q-5); per-user publication limits (Q-4).
- The terms of use must define what cannot be published (Q-2).
