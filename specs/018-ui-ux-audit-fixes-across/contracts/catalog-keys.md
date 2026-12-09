# Catalog Keys: UI/UX Audit Fixes (018)

Every new or changed string in both locales (FR-028, constitution V). Server strings are Gettext
msgids in `priv/gettext/{default.pot, pt_BR, en}`. Run `mix gettext.extract --merge` after
editing the templates, and make sure `scripts/check.sh` (`--check-up-to-date`) passes. Client
strings live in `assets/js/i18n/locales/{pt-BR,en}.json`, which must have identical key sets
(`assets/test/catalog.test.ts`). The operator may adjust the copy at PR review (spec
Assumptions).

## Server (Gettext)

| msgid | Change | pt_BR | en |
|---|---|---|---|
| `brand.home_link` | new | Guitar Ritual — página inicial | Guitar Ritual — home page |
| `exercises.search.placeholder` | new | Nome do exercício | Exercise name |
| `exercise.unit.minutes` | value | min | min |
| `exercise.field.instructions_hint` | removed (obsolete after extract) | — | — |
| `landing.facts.days.value` | new | 7 | 7 |
| `landing.facts.days.label` | new | dias no plano da semana | days in the weekly plan |
| `landing.facts.install.value`, `landing.facts.install.label` | removed | — | — |
| `landing.facts.languages.value`, `landing.facts.languages.label` | removed | — | — |
| `landing.faq.eyebrow` | new | Perguntas | Questions |

The two legal texts change value as well:

**`terms.body`**

- pt_BR: Os termos de uso descreverão as regras de utilização do Guitar Ritual. Enquanto o
  produto estiver em construção, este texto é provisório. Ao entrar com o Google, guardamos
  apenas seu nome, e-mail e foto de perfil; seu e-mail não é mostrado a outras pessoas. O áudio
  da prática nunca sai do seu dispositivo.
- en: These terms of use will describe the rules for using Guitar Ritual. While the product is
  under construction, this text is provisional. When you sign in with Google, we store only your
  name, email and profile photo; your email is not shown to other people. Practice audio never
  leaves your device.

**`privacy.body`**

- pt_BR: A política de privacidade explicará quais dados o Guitar Ritual coleta e como eles são
  usados. Enquanto o produto estiver em construção, este texto é provisório. Ao entrar com o
  Google, guardamos apenas seu nome, e-mail e foto de perfil; seu e-mail não é mostrado a outras
  pessoas. O áudio da prática nunca sai do seu dispositivo.
- en: The privacy policy will explain which data Guitar Ritual collects and how it is used. While
  the product is under construction, this text is provisional. When you sign in with Google, we
  store only your name, email and profile photo; your email is not shown to other people.
  Practice audio never leaves your device.

Constraints:

- `landing_catalog.ex` `pending_ids/0` adds the new landing ids and drops the removed ones.
- `catalog_test.exs` landing id list and `@landing_interim` are updated to match.
- Neither legal body may contain "nenhum dado pessoal" / "no personal data" (ExUnit
  assertion).
- `login.agreement` is unchanged; only its rendering whitespace is fixed.

## Client (JSON catalogs)

| key | Change | pt-BR | en |
|---|---|---|---|
| `plan.duration.hours` | value | `{hours}h {minutes}min` | `{hours}h {minutes}min` |
| `plan.block.more_actions` | new | Mais ações | More actions |
| `practice.state.up_next` | new | Próximo | Up next |
| `practice.tools.none_with_video` | new | Os vídeos vêm do exercício. Ferramentas do plano, como o metrônomo, não estão ligadas neste bloco — vincule-as {link}. | Videos come from the exercise. Plan tools, like the metronome, are not linked to this block — link them {link}. |

Constraints:

- `practice.tools.none_with_video` contains `{link}` exactly once, so the existing split
  renders `#practice-tools-plan-link`.
- No `practice.*` value is all capitals (`catalog.test.ts`).
- `catalog_coverage_test.exs` required-key lists add `plan.block.more_actions`,
  `practice.state.up_next` and `practice.tools.none_with_video`.
- The keys `plan.block.move_up`, `plan.block.move_down`, `plan.block.move_prev_day` and
  `plan.block.move_next_day` are unchanged and now feed `aria-label` and `title` of the icon
  buttons.
