# Contract: "Install app" entry in the account menu

Component: `FretmonkWeb.AccountMenu` (02-components.md § 6.3), hook `InstallApp`
(`assets/js/install_app.ts`). Documented in `02-components.md` § 6.3 and `06-screens.md` (account
menu composition) in the same change (FR-018).

## Markup (server, every signed-in page with the account menu)

Placed after `#account-reminders-link` and before `#account-export-link`:

```heex
<div id="account-install" class="account-install" phx-hook="InstallApp" hidden>
  <button id="account-install-button" type="button"
          class="outline-button account-action"
          aria-expanded="false" aria-controls="account-install-help">
    {gettext("account.install.menu")}
  </button>
  <div id="account-install-help" class="account-install-help" hidden>
    <ol>
      <li>{gettext("account.install.step_menu")}</li>
      <li>{gettext("account.install.step_choose")}</li>
      <li>{gettext("account.install.step_open")}</li>
    </ol>
    <p>{gettext("account.install.other_browser")}</p>
  </div>
</div>
```

- No `phx-update="ignore"`: texts re-render after a language rejoin; the hook re-applies its state
  in `updated()` and `reconnected()`.
- CSS: `@media (display-mode: standalone) { .account-install { display: none } }`; panel styles use
  only `--fm-*` tokens; the button keeps the outline-button 44-point target.

## Catalog keys (PT and EN, `priv/gettext/*/LC_MESSAGES/default.po`)

| Key | EN text |
|---|---|
| `account.install.menu` | Install app |
| `account.install.step_menu` | Open your browser's menu, or the Share button on iPhone and iPad. |
| `account.install.step_choose` | Choose "Install app" or "Add to Home Screen". |
| `account.install.step_open` | Open Fretmonk from the new icon. |
| `account.install.other_browser` | If your browser has no such command, another browser on this device may offer it. |

## States

| Mode | Container | Button | `aria-expanded` | Panel |
|---|---|---|---|---|
| hidden (standalone, or installed in this load) | `hidden` | — | — | — |
| prompt (browser offer kept) | shown | starts the browser's install dialog | absent | hidden |
| manual (no offer) | shown | toggles the panel | `false` / `true` | hidden / shown |

## Behaviour

1. Choosing in `prompt` mode calls `prompt()` once; the used offer is dropped. `accepted` ->
   `appinstalled` -> hidden until the next full load. `dismissed` -> manual until a new offer.
2. Choosing in `manual` mode toggles the panel; focus stays on the button.
3. Escape closes the menu (existing) and collapses the panel; click-away the same.
4. No push event, no request and no storage write happens in any mode (FR-019).
5. Same for Free and Pro (FR-015).

## Accessibility (FR-017)

Native `<button>` (keyboard, accessible name = visible text), visible focus from the outline-button
style, `aria-expanded` announced, ordered list for steps, 44-point target, no overflow at 320 wide.
