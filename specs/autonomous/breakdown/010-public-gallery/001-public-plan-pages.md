# 010-public-gallery / 001 — Public plan pages for visitors

**Source:** [§ What the code says about monetization](../../feature-map-and-pro-split.md#what-the-code-says-about-monetization), [§ Pro candidates not built yet](../../feature-map-and-pro-split.md#pro-candidates-not-built-yet), [§ Order of work before charging](../../feature-map-and-pro-split.md#order-of-work-before-charging)

**Prerequisites:** 002-ready-made-plans/002-ready-made-plans-gallery, 006-community-gallery (all four files).

## Prompt

> Someone who receives a link to a Fretmonk plan can now read it without an account. Until now the gallery asked everyone to sign in, so a shared plan was a closed door. A visitor who opens a team plan or a community publication sees the same read-only page as a signed-in user: title, description, level, topics, the week with its blocks, and each exercise with instructions, video clips, audio links, tablature, fretboard and chord diagrams, plus the author's display name for community plans. The main action is "Copy to my account"; for a visitor it leads to sign-in and then returns to the same plan ready to copy. Reporting a plan also asks the visitor to sign in first.
>
> Publishing becomes a more public act, so the publish and update screens state that anyone on the internet can read the plan and the author's name. Community plans published before this change were shared with signed-in users only: they stay that way until their author chooses "Make public" on the plan or updates the publication. Email, block notes, tempo history and recordings are never shown.
>
> Scenarios: when a visitor opens a team plan's address, the whole plan is readable and no sign-in is demanded. When a visitor chooses to copy and signs in, they return to that plan and can finish the copy. When a visitor opens an older community plan whose author has not agreed, they are asked to sign in, without seeing its title or author. When the author or the team withdraws a publication, its address immediately shows "plan not available" to everyone. When one address requests pages at an abusive rate, it is slowed down without affecting others.

## Scope boundary

Does not include the gallery list for visitors (002) or search-engine and sharing previews (003).

## Open questions

- Reopens assumption A-1 (gallery only for signed-in users). Asking authors of existing publications to agree is a proposal; the source document does not address it.
- Public pages reach more people than the signed-in gallery, so the team's response time to reports (Q-1) matters more. Settle it before this goes live.
