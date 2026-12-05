# 006-community-gallery / 003 — Report a publication

**Source:** [§ FR-17 Reports](../../guitar-ritual/03-functional-requirements.md#fr-17-reports), [§ J-9 Report a plan](../../guitar-ritual/02-user-journeys.md#j-9-report-a-plan), [§ INT-6 Report channel](../../guitar-ritual/05-integrations.md#int-6-report-channel), [§ DM-13 Report](../../guitar-ritual/04-data-model.md#dm-13-report), [§ NFR-2 Scale and availability](../../guitar-ritual/06-non-functional-requirements.md#nfr-2-scale-and-availability), [§ NFR-4 Privacy](../../guitar-ritual/06-non-functional-requirements.md#nfr-4-privacy), [§ 8 Gallery](../../guitar-ritual/08-edge-cases-and-error-handling.md#8-gallery)

**Prerequisites:** 006-community-gallery/001-publish-plan.

## Prompt

> The gallery distributes third-party links without prior review, so any user must be able to alert the team about an inappropriate plan. Every user publication has a "Report" action. The reporter picks a reason — inappropriate content, copyright infringement, broken or malicious link, or other — and may write a comment. The system confirms receipt and forwards the report to the team through an external channel, with the publication's title and address, author, reason, comment, reporter and date. No report is lost: if forwarding fails, the report is kept and resent until confirmed, and the team is alerted when a backlog builds up. The reporter's identity is known to the team and never shown to the author. A reported publication stays visible until the team decides. The product rate-limits reports per user.
>
> Scenarios: when the user reports a plan for "broken or malicious link", they see the confirmation and the action changes to "report sent"; they cannot report the same publication again. When the team channel is down, the reporter gets the confirmation as usual and delivery is retried automatically. When the user views their own plan in the gallery, "Report" is not offered. When the publication is a team plan, the action does not appear either.

## Scope boundary

Does not include how the team handles the report (006-community-gallery/004) nor automatic hiding after several reports (Q-13).

## Open questions

- Concrete form of the channel, owners and response time (Q-1) — the biggest risk in scope.
- Hide automatically after N reports (Q-13)?
