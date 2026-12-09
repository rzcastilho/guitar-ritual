# Contract: Catalog Keys

Server Gettext, `default` domain (`priv/gettext/default.pot`, `pt_BR/LC_MESSAGES/default.po`,
`en/LC_MESSAGES/default.po`). Every key below MUST exist in both locales with a non-empty
`msgstr` and no `!` (research R-06). Copy is taken verbatim from
`docs/system-design/strings.{pt-BR,en-US}.json` unless marked *new* or *split*.

## 1. Keys used by the sign-in screen

| Gettext msgid | Design key | pt_BR | en |
|---|---|---|---|
| `page_title.sign_in` | — (existing) | Entrar | Sign in |
| `login.tagline` | `login.tagline` | Seu estudo de guitarra, um bloco por vez | Your guitar practice, one block at a time |
| `login.intro` | `login.intro` | (design) | (design) |
| `login.feature.plan.title` | *new* (= `nav.plan`) | Plano | Plan |
| `login.feature.plan.text` | `login.feature.plan.text` | (design) | (design) |
| `login.feature.practice.title` | `login.feature.practice.title` | Prática | Practice |
| `login.feature.practice.text` | `login.feature.practice.text` | (design) | (design) |
| `login.feature.progress.title` | *new* (= `nav.progress`) | Progresso | Progress |
| `login.feature.progress.text` | `login.feature.progress.text` | (design) | (design) |
| `login.title` | `login.title` | Entrar | Sign in |
| `login.explain` | `login.explain` | (design) | (design) |
| `login.with_google` | `login.withGoogle` | Entrar com Google | Sign in with Google |
| `login.retry_with_google` | `login.retryWithGoogle` | Tentar de novo com Google | Try again with Google |
| `login.data_use` | `login.dataUse` | (design) | (design) |
| `login.agreement` | `login.agreement` (`{terms}`→`%{terms}`, `{privacy}`→`%{privacy}`) | Ao entrar, você concorda com os %{terms} e a %{privacy}. | By signing in, you agree to the %{terms} and the %{privacy}. |
| `login.terms` | `login.terms` | Termos de uso | Terms of use |
| `login.privacy` | `login.privacy` | Política de privacidade | Privacy policy |
| `login.restricted.title` | *split* of `login.restricted` | Esta área é só para quem está conectado. | This area is for signed-in users only. |
| `login.restricted.text` | *split* of `login.restricted` | Entre para continuar de onde parou. | Sign in to pick up where you left off. |
| `login.cancelled.title` | `login.cancelled.title` | Login cancelado. | Sign-in cancelled. |
| `login.cancelled.text` | `login.cancelled.text` | (design) | (design) |
| `login.failed.title` | `login.failed.title` | Não foi possível entrar. | We couldn't sign you in. |
| `login.failed.text` | `login.failed.text` | O Google não confirmou o seu acesso desta vez. Verifique a conexão e tente de novo em instantes. | Google didn't confirm your access this time. Check your connection and try again in a moment. |
| `sign_in.notice.blocked.title` | — (existing, kept) | A janela de login foi bloqueada | (new en) The sign-in window was blocked |
| `sign_in.notice.blocked.body` | — (existing, kept) | Permita pop-ups para este site no navegador e pressione o botão novamente. | (new en) Allow pop-ups for this site in your browser and press the button again. |
| `app.name` | — (existing) | Guitar Ritual | Guitar Ritual |

Rules:

- `login.agreement` contains `%{terms}` and `%{privacy}` exactly once each in both locales
  (tested); the link labels come from `login.terms` / `login.privacy`.
- Design catalog files `docs/system-design/strings.pt-BR.json` and `strings.en-US.json` gain
  `login.feature.plan.title`, `login.feature.progress.title`, `login.restricted.title`,
  `login.restricted.text` (the original `login.restricted` entry stays as the joined sentence).

## 2. Keys used by the other public pages

Unchanged ids and copy: `terms.*`, `privacy.*`, `legal.back_to_start`, `offline.notice.*`,
`page_title.{terms,privacy,offline,sign_in_outcome}`, `sign_in.popup.{working,continue}`,
`layout.skip_to_content`, errors domain `errors.*`, `page_title.{not_found,server_error}`.
English `msgstr`s are added for any of these the en catalog lacks (so every string on the six
pages exists in both languages, SC-006).

## 3. Obsolete ids removed (same change, both locales and the `.pot`)

`sign_in.heading`, `sign_in.introduction`, `sign_in.social_only`, `sign_in.data_used`,
`sign_in.google_button`, `sign_in.google_button_retry`, `sign_in.notice.restricted`,
`sign_in.notice.canceled.title`, `sign_in.notice.canceled.body`, `sign_in.notice.failed.title`,
`sign_in.notice.failed.body`, `legal.terms_link`, `legal.privacy_link`.
