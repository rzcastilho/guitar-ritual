# Contract: Language control in the account menu

**Feature**: `034-english-interface` | Design: `docs/system-design/02-components.md` § 6.3
(account menu), § 2.3 (segmented control); `04-patterns.md` § 6. The account menu has no
picture; its composition is the text of 02 § 6.3, which this feature extends.

## Placement and markup

Rendered by `FretmonkWeb.AccountMenu.language_control/1`, inside `account_menu/1`, as the
**first** preference (above theme and session-end animation).

| Element | DOM id / attribute | Content |
|---|---|---|
| Group | `#language-control`, `role="group"`, `aria-labelledby="language-control-label"`, `phx-hook="LanguageControl"`, `phx-update="ignore"`, `data-seq-start` | — |
| Label | `#language-control-label` | `account.language.label` ("Idioma" / "Language"), 13 `text.secondary` |
| Option (one per `Languages.all/0`, configured order) | `#language-option-<code>`, `data-language-value=<code>`, `lang=<code>`, `aria-pressed` | `native_name`, never translated |
| Status | `#language-save-status` | save indicator (`states/save_indicator`) |
| Live region | `#language-announcement`, `aria-live="polite"` | `account.language.announce` / `account.language.not_saved` |

- Visual: full-width `.segmented` control (02 § 2.3), wraps to two rows before truncating.
  Selected option: `color.bg.selected` with `color.accent.default` border (Principle VIII).
  44-point targets; visible focus; keyboard: Tab to the group, arrow keys or Tab between
  options, Enter/Space selects.
- Only rendered for a signed-in scope. Signed-out screens render no language control.

## Behavior

| Action | Result |
|---|---|
| Choose the selected option | Nothing is sent. |
| Choose another option | `contracts/live-events.md` sequence. Interface changes at once; the menu stays open with focus on the chosen option after the rejoin. |
| Save fails | Previous language restored; `#language-announcement` says the change was not saved and to try again. |

## Documentation changes in the same PR

- `02-components.md` § 6.3: Preferences list gains "language (one option per supported
  language, each in its own language)".
- `04-patterns.md` § 6.1: note names are letter names in both languages; § 6.3: "Where that
  control lives is not designed" → "The control is the first preference of the account
  menu (02 § 6.3)".
- `06-screens.md`: no new route; registry rows unchanged.
