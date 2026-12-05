# 005-account-and-languages / 001 — English interface

**Source:** [§ FR-18 Language](../../guitar-ritual/03-functional-requirements.md#fr-18-language), [§ NFR-6 Internationalization](../../guitar-ritual/06-non-functional-requirements.md#nfr-6-internationalization), [§ FR-16 Team content](../../guitar-ritual/03-functional-requirements.md#fr-16-team-content), [§ 9 Language](../../guitar-ritual/08-edge-cases-and-error-handling.md#9-language), [§ 6 Constraints](../../guitar-ritual/00-overview.md#6-constraints)

**Prerequisites:** 001-mvp/001-skeleton (text catalog), 002-ready-made-plans/002-ready-made-plans-gallery.

## Prompt

> Guitar Ritual becomes available in Portuguese and English, as the launch constraint requires. On first visit, the language follows the browser preference; if it is neither, English is used. The user switches language in the account menu and the choice is saved to the account, applying on any device. Every interface string exists in both languages, including error messages, notices, and strings with plurals and inserted values ("3 of 11 exercises" / "3 exercícios de 11"). Dates, times and numbers follow the language's format. Names of scales, chords, categories and weekdays are translated; note names (C, D, E…) and intervals (1, ♭3, 5…) are the same in both. Team content (template exercises and ready-made plans) appears in the interface language. User-created content appears as written. The interface accommodates text up to 40% longer without truncation or overlap. Adding a third language requires no behavior change, only new texts.
>
> Scenarios: when a browser set to Spanish opens the product for the first time, the interface appears in English. When the user switches to English with the exercise editor open, what they already typed is preserved. When a template exercise has no English translation yet, it appears in Portuguese rather than leaving the screen empty. When an English-speaking user opens an exercise they wrote in Portuguese, the text stays in Portuguese.

## Scope boundary

Does not include translating user-created content.

## Open questions

- If public launch happens before this wave, constraint C-6 (both languages at launch) is not met — see README.
