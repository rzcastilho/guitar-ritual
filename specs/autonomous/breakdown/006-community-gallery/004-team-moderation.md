# 006-community-gallery / 004 — Team moderation

**Source:** [§ FR-17 Reports](../../guitar-ritual/03-functional-requirements.md#fr-17-reports), [§ INT-7 Team operations](../../guitar-ritual/05-integrations.md#int-7-team-operations), [§ P-5 The product team](../../guitar-ritual/01-personas-and-jobs.md#p-5-the-product-team), [§ 3 Lifecycles](../../guitar-ritual/04-data-model.md#3-lifecycles), [§ NFR-3 Security](../../guitar-ritual/06-non-functional-requirements.md#nfr-3-security), [§ NFR-7 Observability](../../guitar-ritual/06-non-functional-requirements.md#nfr-7-observability), [§ NFR-8 Compliance](../../guitar-ritual/06-non-functional-requirements.md#nfr-8-compliance)

**Prerequisites:** 001-mvp/009-template-exercises (team operations), 006-community-gallery/003-report-publication.

## Prompt

> The team must take down anything inappropriate in the gallery quickly — without screens inside the product. Through the same restricted operation used to load template content (its own identity, explicit authorization, separate from regular accounts), the team checks a publication's reports, withdraws a publication from the gallery and restores one withdrawn by mistake. Withdrawal takes effect immediately: the publication disappears from the gallery for everyone. Every operation creates a permanent record of who did it, when, and on which publication. The author of a publication withdrawn by the team sees, next to the plan, that the team withdrew it, and cannot republish without first changing the plan. Copies other users already made are not affected. The same operation serves takedown requests from rights holders, received through a procedure outside the product.
>
> Scenarios: when the team withdraws a publication reported for copyright, it leaves the gallery at once and the operation record shows who withdrew it and when. When the author opens the plan, they see "publication withdrawn by the team" and publishing stays unavailable until they change some block. When the team restores a publication withdrawn by mistake, it returns to the gallery as it was. When someone without authorization tries a team operation, they are refused and the attempt is recorded.

## Scope boundary

Does not include admin screens or an in-product moderator role — out of scope for the first version.

## Open questions

- Tooling, owners and response time (Q-1).
