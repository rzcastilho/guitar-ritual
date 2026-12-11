# Implementation Plan: Design Conformance Audit Fixes

**Branch**: `feature/031-design-conformance-audit` | **Date**: 2026-12-11 | **Spec**: [spec.md](spec.md)

## Summary

Rebuild the three gallery views to their pictures, move the shared fixes into components
(`back_link/1`, the page header `back` slot, the duration formatters, outline destructive
buttons, chip and segmented rules), fix the per-screen findings, rewrite the `06-screens.md`
registry with three statuses, and add the two guards: a registry test over the router and a
shared Playwright conformance audit over every registry route.

## Technical Context

- Elixir + Phoenix LiveView, Gettext; TypeScript client (plan board, practice, exercise editor,
  clip player) tested with Vitest; Playwright for layout and the audit.
- `Fretmonk.Gallery.get_plan/2` also returns the plan's exercises with their material counts.
- `FretmonkWeb.Duration.format_block/1` and `format_total/1`; client `formatBlock` and
  `formatTotal` in `assets/js/i18n/format.ts`, from the same `duration.*` catalog texts.
- One new token: `font.size.stat-inline` (24), in `tokens.json` and both `tokens.css`.

## Design references, per touched screen

- Gallery: `gallery.png`, 03 §20. Published plan: `published-plan.png`, 03 §21–22. Gallery
  exercise: no picture; composition recorded in `06-screens.md` §8.
- Plan: `plan.png`, 03 §1–4. My plans: `my-plans.png`, 03 §23–24.
- Exercise editor: `exercise-editor.png`, 03 §11–15, `06-screens.md` §6.
- Practice: `session.png`, 03 §5–15, `06-screens.md` §6.
- Shell and account menu: 02 §2.3, §6.3. Landing: `landing.png`, 03 §25. Sign-in: `sign-in.png`,
  03 §19. Text and system pages: 02 §6.4, §8; 04 §3.1.
- Shared: 02 §1.4, §2, §2.3, §3, §6.4, §7; 04 §5.3.

## Constitution Check

- I, III: practice keeps working; only markup and styles of the tool heading, mute chip and
  metronome toggle change.
- II, IV: the gallery queries read listed team content only.
- V: back links keep a 44-point target; the mute chip reports `aria-pressed`; every field has a
  visible label; all copy is in both catalogs.
- VII: manual build of a ready issue, with these artifacts.
- VIII: tokens only; one token added through `tokens.json`; deviations recorded in
  `06-screens.md` §8; the registry and the runtime audit are the rule 1 and rule 2 tooling.

## Complexity Tracking

None.
