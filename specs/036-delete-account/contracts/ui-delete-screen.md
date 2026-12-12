# Contract: Delete account screen, menu entry and notice

**Feature**: `036-delete-account` | Research: R-01, R-04, R-06, R-07, R-08, R-14

## 1. Account menu entry (`FretmonkWeb.AccountMenu`)

Order inside `#account-menu-panel`, after the preference controls:

1. `#account-export-link` "Export my data" (existing)
2. **`#account-delete-link`** "Delete account": `<.link navigate={~p"/account/delete"}
   class="outline-button account-action">`, a neutral outline (not danger at rest)
3. `#sign-out` "Sign out" (existing)

## 2. Screen DOM (`FretmonkWeb.AccountDeleteLive`, inside `<Layouts.frame>`)

| Id | Element | Content / behavior |
|---|---|---|
| `account-delete` | `section` | page root |
| `account-delete-header` | page header (02 §7) | |
| `account-delete-back` | back link (02 §6.4) | → `/plan`, directly above the `h1` |
| `account-delete-title` | `h1` (only one) | "Delete account" / "Excluir conta" |
| `account-delete-subtitle` | `p` | "This permanently erases your account and everything in it. It cannot be undone." |
| `account-delete-erased` | card (02 §5) | `h2` `#account-delete-erased-heading` "What will be erased" + list items `#account-delete-erases-{exercises,plans,blocks,tempo_log,sessions,publications}` |
| `account-delete-export` | card | `h2` "Export your data first" + sentence (recommended first step) + `#account-delete-export-link` outline-button link → `/account/export` |
| `account-delete-recordings` | neutral notice (02 §8) | recordings stay on this device until you clear the browser data |
| `account-delete-form` | `form` `action="/account/delete"` `method="post"` | `phx-hook="AccountDelete"`, `data-confirm-word={word}`, `data-delete-state="idle"`, `data-signin-url="/sign-in"` |
| `account-delete-confirmation-label` | `label for="account-delete-confirmation"` | "Type {word} to confirm" (word shown, visible label) |
| `account-delete-confirmation` | `input type="text"` `name="confirmation"` | `autocomplete="off"`, `autocapitalize="characters"`, `spellcheck="false"`, `aria-describedby="account-delete-confirmation-hint"`; `aria-invalid="true"` after a `422` |
| `account-delete-confirmation-hint` | `p` | "The button turns on when the word matches." |
| `account-delete-cancel` | outline-button link | "Cancel" → `/plan` |
| `account-delete-submit` | `button type="submit"` | "Delete my account"; rendered `disabled`; outline at rest; `.danger-button` styling only while `data-armed="true"` |
| `account-delete-status` | `p role="status" aria-live="polite"` | announces busy ("Deleting your account…") and armed ("Ready to delete") from `data-*-text` |
| `account-delete-busy` | `p hidden` | spinner (reduced-motion fallback) + busy text |
| `account-delete-error` | error notice `role="alert" hidden` | "Your account could not be deleted." + "Nothing was erased and you are still signed in. Check your connection and try again." + `#account-delete-retry` "Try again" |
| `account-delete-offline` | neutral notice `hidden` | "You are offline. Connect to the internet to delete your account." |

Hook-owned attributes, protected with
`phx-mounted={JS.ignore_attributes(["hidden", "disabled", "aria-busy", "aria-disabled", "aria-invalid", "data-armed", "data-delete-state"])}`.

**Accent fills**: none. **Danger color**: only on `#account-delete-submit[data-armed="true"]`
and on `#account-delete-error`.

## 3. Hook `AccountDelete` (`assets/js/account_delete.ts`)

Pure exports (Vitest):

- `matches(input: string, word: string): boolean`: `input.trim().toLowerCase() === word.toLowerCase()`, and `false` for an empty word.
- `type DeleteState = "idle" | "armed" | "busy" | "failed" | "offline"`
- `inputChanged(state, matched)`: `idle ⇄ armed`; `failed` stays `failed` while matched and goes to `idle` when not; `busy`/`offline` are unchanged.
- `canSubmit(state, matched)`: `(state === "armed" || state === "failed") && matched`.
- `connectionChanged(state, previous, online)`: same contract as the export hook (`busy` → `failed` when the connection drops).
- `outcome(status: number): "deleted" | "signed_out" | "mismatch" | "failed"`: `200` → deleted, `401` → signed_out, `422` → mismatch, anything else or a network error → failed.
- `discardOwnerData(ownerId, deps)`: `Outbox.discardOwner`, `PracticeStore.removeOwner`, and removal of the `fretmonk-owner` key when it matches. Never throws.

Lifecycle:

- `mounted`: reads `data-confirm-word`, listens to `input` on the field, `submit` on the form (always `preventDefault`), `click` on retry, and `online`/`offline`. It renders the initial state from `isOffline()`.
- `updated`: re-reads `data-confirm-word` (language switch) and re-evaluates `matched`.
- `disconnected` / `reconnected`: offline / back.
- Submit: if `canSubmit`, set `busy`, capture `currentOwnerId()`, and `fetch(form.action, {method: "POST", body: new FormData(form), headers: {"x-csrf-token", accept: "application/json"}, credentials: "same-origin"})`. Then:
  - deleted → `await discardOwnerData`, `outbox.stop()`, `location.assign(body.redirect ?? "/sign-in")`
  - signed_out → `location.assign("/sign-in")`
  - mismatch → `idle` + `aria-invalid="true"`
  - failed → `failed`, focus moves to `#account-delete-retry`

Repeated submits while `busy` are ignored (FR-016).

## 4. Sign-in notice

`#notice-account-deleted` (`.notice.notice-info`, `lang`=deletion language) inside
`#sign-in-notice`:

- title "Your account was deleted."
- body "Your data was erased. You can sign in again at any time to start a new account."

## 5. Catalog keys (gettext, `en` and `pt_BR`; parity test enforces both)

| Key | en | pt_BR |
|---|---|---|
| `account.delete.menu` | Delete account | Excluir conta |
| `account.delete.page_title` | Delete account | Excluir conta |
| `account.delete.back` | Back to plan | Voltar ao plano |
| `account.delete.title` | Delete account | Excluir conta |
| `account.delete.subtitle` | This permanently erases your account and everything in it. It cannot be undone. | Isto apaga para sempre sua conta e tudo o que há nela. Não é possível desfazer. |
| `account.delete.erased.heading` | What will be erased | O que será apagado |
| `account.delete.erased.exercises` | Your exercises, with their clips, audio, tablature and fretboards | Seus exercícios, com trechos, áudios, tablaturas e braços |
| `account.delete.erased.plans` | Your plans | Seus planos |
| `account.delete.erased.blocks` | The blocks of every plan | Os blocos de todos os planos |
| `account.delete.erased.tempo_log` | Your tempo log entries | Seus registros de andamento |
| `account.delete.erased.sessions` | Your completed sessions | Suas sessões concluídas |
| `account.delete.erased.publications` | Your gallery publications | Suas publicações na galeria |
| `account.delete.export.heading` | Export your data first | Exporte seus dados antes |
| `account.delete.export.text` | Recommended first step: download a copy of your data before deleting. | Primeiro passo recomendado: baixe uma cópia dos seus dados antes de excluir. |
| `account.delete.export.link` | Export my data | Exportar meus dados |
| `account.delete.recordings` | Recordings stay on this device. They are outside our reach and remain until you clear your browser data. | As gravações ficam neste aparelho. Elas estão fora do nosso alcance e continuam aqui até você limpar os dados do navegador. |
| `account.delete.confirm_word` | DELETE | EXCLUIR |
| `account.delete.confirm_label` | Type %{word} to confirm | Digite %{word} para confirmar |
| `account.delete.confirm_hint` | The button turns on when the word matches. | O botão é liberado quando a palavra estiver certa. |
| `account.delete.cancel` | Cancel | Cancelar |
| `account.delete.action` | Delete my account | Excluir minha conta |
| `account.delete.armed` | Ready to delete | Pronto para excluir |
| `account.delete.busy` | Deleting your account… | Excluindo sua conta… |
| `account.delete.error.title` | Your account could not be deleted. | Não foi possível excluir sua conta. |
| `account.delete.error.body` | Nothing was erased and you are still signed in. Check your connection and try again. | Nada foi apagado e você continua conectado. Verifique sua conexão e tente de novo. |
| `account.delete.retry` | Try again | Tentar de novo |
| `account.delete.offline` | You are offline. Connect to the internet to delete your account. | Você está sem conexão. Conecte-se à internet para excluir sua conta. |
| `account.delete.mismatch` | The word does not match. Type it exactly as shown. | A palavra não confere. Digite exatamente como aparece. |
| `login.account_deleted.title` | Your account was deleted. | Sua conta foi excluída. |
| `login.account_deleted.text` | Your data was erased. You can sign in again at any time to start a new account. | Seus dados foram apagados. Você pode entrar de novo quando quiser para começar uma conta nova. |

The final wording may be polished during implementation. The keys, and the two
confirmation words, are fixed.

## 6. Accessibility and layout

- Keyboard path: menu link → back → export link → field → Cancel → Delete (only when armed) → retry. Visible focus everywhere. 44-point targets.
- Armed state is not conveyed by color alone: the status region announces "Ready to delete", and the button becomes enabled.
- Busy is announced politely, failure assertively (`role="alert"`), and offline politely.
- One column. No horizontal overflow at 320. The action row wraps (Cancel above Delete on narrow screens is acceptable). Max width follows the page container.
