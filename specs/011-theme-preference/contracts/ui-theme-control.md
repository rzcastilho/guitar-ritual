# Contract: Theme control in the account menu panel

**Feature**: `011-theme-preference` | Decisions: [research.md](../research.md) R-04, R-08, R-09

## 1. Placement and DOM

Inside `#account-menu-panel` (slice 010), after `#account-provider` and before the sign-out form.

```text
#account-menu-panel
├── #account-photo / #account-name / #account-email / #account-provider   (unchanged)
├── #theme-preference            div   phx-hook="ThemeControl" phx-update="ignore"
│   ├── #theme-label             p     "Theme" / "Tema"   (visible, above the control)
│   ├── #theme-options           div   role="group" aria-labelledby="theme-label"   (segmented track)
│   │   ├── #theme-option-system button type="button" data-theme-value="system" aria-pressed
│   │   ├── #theme-option-dark   button type="button" data-theme-value="dark"   aria-pressed
│   │   └── #theme-option-light  button type="button" data-theme-value="light"  aria-pressed
│   ├── #theme-save-status       div   save indicator line (§ 3); empty when idle
│   └── #theme-announcement      p     role="status" class="sr-only"
└── form.account-sign-out > #sign-out   (unchanged)
```

- Exactly one item has `aria-pressed="true"`; the server renders it from the stored preference (or
  the visit override) and the hook keeps it in sync with `<html data-theme-preference>`.
- Item order is fixed: System, Dark, Light. Tab moves through the three items in order, then to
  `#theme-save-retry` when present, then to `#sign-out`. Enter and Space activate (native buttons).
- Activating the already-pressed item does nothing (no event, no announcement).
- Escape and click-away still close the panel (slice 010 behavior), focus returns to the trigger.

## 2. Appearance (tokens only)

| Part | Rule |
|---|---|
| Label | text 14, weight 500, `text.secondary`, `space.3` above the track |
| Track | `bg.page`, `radius.lg`, padding `space.2`, gap `space.2`, full panel width, single row, `display: flex` |
| Item | min height 44, padding 6 × `space.6`, `radius.sm`, text 14 weight 500, `white-space: nowrap`, `flex: 1 1 auto`, border `border-width.default` |
| Item, not pressed | transparent background, `border.control` border, `text.secondary` |
| Item, pressed | `bg.selected` background, `accent.default` border at `border-width.emphasis` (2 instead of 1), `text.on-selected`; inline and block padding each reduced by the 1-point width difference (`calc()` of tokens) so the item's outer size is identical to the unpressed state |
| Hover / focus | slice 010 shared hover step and keyboard-only focus ring |

Deviation from 02 § 2.3 (recorded in research R-09): full-width track and 12-point inline padding,
required to fit 320 wide in Portuguese; the selected item keeps the accent border required by the
single-selection rule clarification.

## 3. Save indicator `#theme-save-status`

One line of 14, directly below the track, `space.3` gap. Driven only by the hook.

| State | Content | Live semantics |
|---|---|---|
| idle | empty | — |
| saving (after 300 ms without reply) | ring spinner 14 (`border.default` ring + `accent.default` arc; static under reduced motion) + `state.saving` in `text.secondary` | inside `role="status"` (polite) |
| saved | check icon + `state.saved` in `text.success`; cleared after 3 s | `role="status"` (polite) |
| not saved | warning icon + `state.not_saved` in `text.danger` + outline danger button `#theme-save-retry` (`common.retry`, min height 44, so the indicator line grows to 44 in this state) | message in `role="alert"` (immediate); stays until a save succeeds |

`#theme-announcement` receives `theme.announce.<value>` on every effective choice (polite). It is
separate from the indicator so both are announced.

## 4. Behavior

1. Activate an item → `applyPreference(value)` (theme changes in the same frame, no transition,
   < 1 s — SC-003) → pressed state moves → announcement → `theme:set` sent
   ([live-events.md](./live-events.md)).
2. Reply handling, timeout, last-wins and Try again: see live-events.md § Client-side failure rules
   and data-model.md § 4.
3. While unsaved, in-app link clicks write the visit cookie (data-model § 3), so a full-document
   navigation keeps the chosen theme and the indicator comes back as "Not saved". A full reload
   renders the stored preference.

## 5. Accessibility checklist (PR review, Principle V)

- Accessible name of the group = visible label; each item's name = its visible text.
- `aria-pressed` conveys state. Visually, selection is not shown by color alone: the pressed item's
  border is twice as thick (`border-width.emphasis` vs `border-width.default`), a shape cue that
  survives grayscale and color-blind viewing; fill, border and text color differences are
  additional. A Playwright check asserts the pressed item's computed border width is greater than
  each unpressed item's and that all three items have equal outer height.
- 44-point minimum height; focus ring visible in both themes (`focus.ring-color` flips with theme).
- axe zero violations with the panel open, in both themes, at 1440 and 320.
- No interface string hard-coded: Gettext for server-rendered labels, client catalog for
  hook-rendered text.
