# Contract: UI, accessibility and design system for audio

Applies to the editor Audio section ([editor-form.md](./editor-form.md)) and the session audio
list/player ([practice-audio.md](./practice-audio.md)).

## 1. Layout (design 03 § 15, 04 "Audio that does not play")

- **Editor row**: name (17, weight 600); below, "{domain} · {interval}" in 13
  `text.tertiary`; secondary button with the type ("Backing track" / "Reference"); circular
  outline remove button. No "Open link" (spec override, documented in 03 § 15).
- **Editor form**: link (full width), start and end (time width), name; "Add audio" secondary
  button; hint under link. Wraps to one column at 320.
- **Session row**: `hero-musical-note` icon, name, type, interval; selected =
  `color.bg.selected` + `color.accent.default` border + "Selected" text.
- **Session failure**: metadata line replaced by "Couldn't play here" in `text.danger`, outline
  pill link "Open in another tab". Not an exception style; no error code.
- Only `--fm-*` tokens; no raw values. Any missing size is added to `tokens.json` then both
  `tokens.css` copies.

## 2. Accessibility (WCAG 2.x AA)

- All controls reachable and operable by keyboard with visible focus; tab order: link, start,
  end, name, Add, then each row's type toggle and remove.
- Every control has an accessible name naming the item (toggle: "Audio type: {type}. Change
  type of {name}"; remove: "Remove {name}"; play: "Play {name}").
- Errors are tied to fields (`aria-describedby`, `aria-invalid`), announced, focus moves to the
  first invalid field.
- Type and state are text, never color alone; `aria-pressed` on play/pause; `aria-current` on
  the selected item.
- Touch targets ≥ 44 points; usable from 320 to 1920 points wide without horizontal overflow.
- Reduced motion respected (no new animation beyond existing transitions).

## 3. Verification

- Playwright + axe: `audio-a11y.spec.ts` (editor and session, both themes), keyboard walk.
- Playwright layout: `audio-layout.spec.ts` at 320 and 1440 (no overflow, 44-pt targets,
  container alignment) using existing `e2e/support/layout.ts`, `targets.ts`.
- Picture comparison at 1440/320: pre-merge manual verification (quickstart § 4).
