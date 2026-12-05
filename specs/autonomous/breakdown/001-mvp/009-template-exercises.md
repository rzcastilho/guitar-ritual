# 001-mvp / 009 — Team template exercises

**Source:** [§ FR-16 Team content](../../guitar-ritual/03-functional-requirements.md#fr-16-team-content), [§ FR-2 Exercise library](../../guitar-ritual/03-functional-requirements.md#fr-2-exercise-library), [§ INT-7 Team operations](../../guitar-ritual/05-integrations.md#int-7-team-operations), [§ P-5 The product team](../../guitar-ritual/01-personas-and-jobs.md#p-5-the-product-team), [§ NFR-3 Security](../../guitar-ritual/06-non-functional-requirements.md#nfr-3-security), [§ NFR-7 Observability](../../guitar-ritual/06-non-functional-requirements.md#nfr-7-observability)

**Prerequisites:** 001-mvp/003-exercise-library, 001-mvp/005-weekly-plan.

## Prompt

> Someone new to Guitar Ritual should not start with an empty library. The product team prepares template exercises — for example chromatic warm-ups, scales and technique exercises, each with clear instructions on what it develops — and they appear in every user's library, labeled "template" next to those labeled "your exercise". Templates can be placed directly in plan blocks and practiced, but cannot be edited or deleted. "Customize" on a template opens the editor with its data; on save, the system creates a user exercise and the template stays unchanged.
>
> The team has no screens inside the product: it loads and updates templates outside the user interface, through an operation restricted to authorized people, with its own identity separate from regular accounts. Every load or update creates a permanent record of who did it, when, and on what. Updating a template does not change exercises users already customized from it. Templates store name and instructions per language (in this wave, only Portuguese is shown).
>
> Scenarios: when a new user opens Exercises, they see the list with the templates and an invitation to create or customize. When they try to delete a template, the action is not offered. When they customize "Chromatic 1-2-3-4", change the duration to 10 minutes and save, they have their own exercise with 10 minutes and the template keeps its original duration. When the team updates a template's instructions, users see the new text on the template, and customized versions do not change.

## Scope boundary

Does not include team ready-made plans or the gallery (002-ready-made-plans), nor withdrawal of publications (006-community-gallery/004).

## Open questions

- Concrete form of the team tool and who owns it (Q-1).
- How many template exercises at launch and who writes them (Q-18).
