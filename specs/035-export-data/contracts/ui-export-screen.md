# Contract: account menu entry and export screen

Design references: no picture. The composition is recorded in
`docs/system-design/06-screens.md` § 2 (registry row) and § 8 by this feature. It builds from
`02-components.md` § 1 (Button), § 5 (Card), § 6.3 (Account menu), § 6.4 (Back link), § 7
(Page header) and § 8 (Notices), and from `04-patterns.md` § 1.1 (Page structure), § 2 (Action
hierarchy), § 3.1 (Saving indicator), § 3.2 (Offline), § 4 (Accessibility) and § 5 (Copy).

## 1. Account menu entry

Inside `#account-menu-panel`, after the preference controls and before `.account-sign-out`:

```heex
<.link id="account-export-link" navigate={~p"/account/export"} class="outline-button account-action">
  {gettext("account.export.menu")}
</.link>
```

- Full width, outline, 44-point height, keyboard reachable in the menu's focus order.
- Text: pt-BR "Exportar meus dados" / en-US "Export my data".

## 2. Screen DOM ids (stable, used by tests)

| Id | Element | Notes |
|---|---|---|
| `#data-export` | `<section>` root inside `<Layouts.app>` | |
| `#data-export-title` | `h1` | "Export my data" / "Exportar meus dados". The only h1. |
| `#data-export-back` | back link to `/plan` | page header `:back` slot |
| `#data-export-contents` | card with the list of included sections | 5 `<li>`, ids `#data-export-includes-{account,exercises,plans,tempo_log,sessions}` |
| `#data-export-exclusions` | card with exclusions | must contain `#data-export-excludes-recordings` (FR-002) |
| `#data-export-form` | `<form method="post" action="/account/export">` with `phx-hook="DataExport"` | CSRF hidden input. `data-signin-url="/sign-in?return_to=%2Faccount%2Fexport"` |
| `#data-export-submit` | primary `<button type="submit">` | the page's only accent-filled control. Hook sets `aria-busy`, `aria-disabled`, `disabled` |
| `#data-export-status` | `<p role="status" aria-live="polite">` | announcements: `data-busy-text`, `data-done-text` |
| `#data-export-busy` | ring spinner + "Preparing your file…" | `hidden` unless busy |
| `#data-export-error` | danger notice, `role="alert"` | title "We couldn't create your file." + "Check your connection and try again." + `#data-export-retry` (outline "Try again") |
| `#data-export-offline` | neutral notice | "Exporting needs a connection. It will be available again when you're back online." |

State attributes (`hidden`, `disabled`, `aria-busy`, `aria-disabled`, `data-export-state`)
are owned by the hook. They are protected from server patches with
`phx-mounted={JS.ignore_attributes([...])}`; texts stay server-rendered and follow a
language switch.

`#data-export-form[data-export-state]` ∈ `idle | busy | failed | offline`.

## 3. Hook `DataExport` (assets/js/data_export.ts)

```text
mounted(): state = navigator.onLine ? idle : offline; listen submit, window online/offline
submit (or #data-export-retry click):
  preventDefault
  if state ∈ {busy, offline}: ignore            (FR-014)
  state = busy; announce(busy text)
  res = await fetch(POST …) — network error → failed
  401 → location.assign(data-signin-url)        (FR-012, edge: expired session)
  200 → blob → <a download=filename-from-header> click → revoke URL; announce(done); state = idle
  other → failed                                 (FR-013)
disconnected() / window offline: state = offline (remember previous)
reconnected() / window online: state = previous (idle or failed)
updated(): re-apply the state attributes (defensive)
```

- No `setTimeout` loops and no polling. The hook has a single in-flight request.
- The file name comes from `content-disposition`. If the header is missing, the fallback is
  `fretmonk-data-<UTC today>.json`.
- Unit tested with Vitest and a fake `fetch`. The pure state transitions are exported from
  the module for tests.

## 4. Catalog keys (gettext, `priv/gettext/{pt_BR,en}/LC_MESSAGES/default.po`)

`account.export.menu`, `account.export.title`, `account.export.subtitle`,
`account.export.back`, `account.export.contents.heading`,
`account.export.contents.{account,exercises,plans,tempo_log,sessions}`,
`account.export.exclusions.heading`, `account.export.exclusions.recordings`,
`account.export.exclusions.internal`, `account.export.action`, `account.export.busy`,
`account.export.done`, `account.export.error.title`, `account.export.error.body`,
`account.export.retry`, `account.export.offline`, `account.export.page_title`.

All are present in both languages (the existing catalog parity test enforces this). No text
is hard-coded in the hook.

## 5. Layout and accessibility

- One column inside the app container, cards capped at `size.text-measure`, spacing and
  colors from `--fm-*` tokens only. No horizontal overflow at 320 points. All targets are at
  least 44 points.
- Focus is visible on every control. After a failure, focus stays on the action, and the
  alert is announced through `role="alert"`. Busy and done are announced politely.
- Notices carry an icon and a text, so they do not rely on color (04 § 4.5). The danger color
  is used only by the error notice (Principle VIII rule 2).
- Reduced motion: the spinner rotation is disabled under `prefers-reduced-motion`, and the
  busy text alone conveys the state.
