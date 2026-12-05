# 006-community-gallery / 002 — Update and withdraw a publication

**Source:** [§ FR-15 Public gallery — Publish](../../guitar-ritual/03-functional-requirements.md#publish), [§ FR-8 Study plan — Plans](../../guitar-ritual/03-functional-requirements.md#plans), [§ 3 Lifecycles](../../guitar-ritual/04-data-model.md#3-lifecycles), [§ 3 Plan](../../guitar-ritual/08-edge-cases-and-error-handling.md#3-plan), [§ 8 Gallery](../../guitar-ritual/08-edge-cases-and-error-handling.md#8-gallery)

**Prerequisites:** 006-community-gallery/001-publish-plan.

## Prompt

> After publishing, the author still owns what they shared: they can carry the plan's improvements to the gallery or take it down. The list of plans now marks which ones are published. When the author edits a published plan, the gallery keeps showing the published snapshot, and the plan indicates there are unpublished changes. "Update publication" replaces the snapshot with the plan's current state, showing again what becomes public before confirming. "Withdraw from gallery" takes the publication down at any time; the author can publish again later. Withdrawing or updating does not affect copies other users already made. A publication moves between the states published, withdrawn by author and withdrawn by team.
>
> Scenarios: when the author adds a block to the published plan, the gallery still shows the previous version and the plan shows "unpublished changes"; after updating, the gallery shows the new block. When the author withdraws the publication, it leaves the gallery immediately and the plan no longer shows as published. When another user was viewing the withdrawn publication and tries to copy it, they are told the plan is no longer available. When the author deletes a published plan, the confirmation says the publication will be withdrawn as well.

## Scope boundary

Does not include withdrawal by the team (006-community-gallery/004) nor notifying people who copied (Q-7).
