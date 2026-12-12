# Contract: Language resolution per request

**Feature**: `034-english-interface` | Decisions: [research.md](../research.md) R-02, R-03, R-04

## Precedence

| Situation | Language |
|---|---|
| Build with test routes and session `"pseudo_locale"` | `qps-ploc` |
| Signed in (`:browser`, `:auth_json`, `:practice_json` pipelines; LiveView `on_mount`) | `users.locale` |
| Signed out, or a response that never reached a pipeline (404/500) with a supported session `"locale"` | session `"locale"` |
| Otherwise | `Languages.from_accept_language(accept-language)` |

## `from_accept_language/1`

Input: the raw header (or `nil`). Output: a supported code.

| Header | Result |
|---|---|
| `nil` / empty | `en-US` |
| `pt-BR,pt;q=0.9,en;q=0.8` | `pt-BR` |
| `pt-PT` | `pt-BR` |
| `en-GB,en;q=0.9` | `en-US` |
| `es-ES,es;q=0.9` | `en-US` |
| `es, pt;q=0.8, en;q=0.5` | `pt-BR` |
| `en;q=0.4, pt;q=0.6` | `pt-BR` (weights win over order) |
| `*` / `fr;q=0, *;q=0.5` | `en-US` (wildcard skipped) |
| `PT-br` | `pt-BR` (case-insensitive) |
| `pt;q=abc, en` | `en-US` (invalid weight → 0, entry dropped) |

Matching is by primary subtag against each configured language, in configured order on
ties. Ties among header entries keep header order.

## Outputs of resolution

- `Gettext.put_locale(FretmonkWeb.Gettext, Languages.gettext_locale(code))`.
- `conn.assigns.locale` / `socket.assigns.locale` = code.
- `<html lang={code}>` in `root.html.heex`, error pages and `offline.html.heex` (the
  hard-coded `pt-BR` is removed).
- Signed in: session `"locale"` = account language. Sign-out clears it.

## First sign-in

`Accounts.sign_in_with_identity(identity, locale)`: a new row gets `locale` = the language
resolved for the sign-in request; an existing row keeps its stored `locale`.
