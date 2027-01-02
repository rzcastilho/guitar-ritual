# Contract: limit notice, read-only marking and screens

## `<.limit_notice>` (`FretmonkWeb.LimitComponents`, `lib/fretmonk_web/components/limit_components.ex`)

| Attr | Type | Notes |
|---|---|---|
| `id` | string, required | e.g. `exercise-limit-notice`, `plans-limit-notice`, `plan-read-only-notice`, `progress-history-limit` |
| `kind` | atom, required | `:exercises, :plans, :active_plans, :clips, :tablatures, :read_only_plan, :read_only_exercise, :history` |
| `limit` | integer, required | always `Entitlements.limit/2`, never a literal |
| `count` | integer, optional | current count; used for "delete N" when over the limit |

Markup: Neutral notice of `02-components.md` §8 (border `border.neutral-emphasis`, notice icon in
`text.secondary`, padding 12 × 14, `radius.md`, `bg.page`, text 14), `role="alert"`, `tabindex="-1"`,
focused when it appears (assistive technology announces it immediately). Structure: lead phrase
(weight 600) naming the limit with its number → what to do now → "Pro raises this limit." No price,
no link or button to buy (FR-005, FR-023). The notice is documented as the "Limit" use of the
Neutral notice in `02-components.md` §8 in the same pull request.

## Texts (Gettext domain `limits`, en and pt_BR; plurals via `dngettext` with `count`)

| msgid | en (one / other) | pt_BR (one / other) |
|---|---|---|
| `limits.exercises` | You have reached the Free limit of %{count} exercise of your own. / …of %{count} exercises of your own. | Você chegou ao limite do Free de %{count} exercício seu. / …de %{count} exercícios seus. |
| `limits.plans` | …of %{count} plan. / …of %{count} plans. | …de %{count} plano. / …de %{count} planos. |
| `limits.active_plans` | …of %{count} active plan. / …of %{count} active plans. | …de %{count} plano ativo. / …de %{count} planos ativos. |
| `limits.clips` | …of %{count} video clip per exercise. / …clips per exercise. | …de %{count} trecho de vídeo por exercício. / …trechos… |
| `limits.tablatures` | …of %{count} tablature per exercise. / …tablatures per exercise. | …de %{count} tablatura por exercício. / …tablaturas… |
| `limits.history` | On Free, Progress shows the last %{count} week. / …last %{count} weeks. | No Free, o Progresso mostra a última %{count} semana. / …as últimas %{count} semanas. |
| `limits.read_only_plan` | Read-only: Free keeps %{count} plan editable, the ones changed most recently. / …%{count} plans… | Somente leitura: o Free mantém %{count} plano editável, … / …%{count} planos editáveis… |
| `limits.read_only_exercise` | Read-only: Free keeps %{count} exercise of your own editable… / …exercises… | Somente leitura: o Free mantém %{count} exercício seu editável… / … |
| `limits.do.delete_to_make_room` | Delete %{count} to make room; everything you typed stays here. / (plural) | Exclua %{count} para abrir espaço; o que você digitou continua aqui. |
| `limits.do.deactivate` | Deactivate the active plan to make room. | Desative o plano ativo para abrir espaço. |
| `limits.do.remove_material` | Remove one to add another. Everything here can still be played. | Remova um para adicionar outro. Tudo aqui continua tocando. |
| `limits.do.read_only` | You can still open, practice and delete it. | Você ainda pode abrir, praticar e excluir. |
| `limits.do.history` | Older weeks are kept and come back with Pro. | As semanas anteriores estão guardadas e voltam com o Pro. |
| `limits.pro_raises` | Pro raises this limit. | O Pro aumenta esse limite. |
| `limits.tag.read_only` | Read-only | Somente leitura |

Final wording is fixed in the catalogs during implementation; the table fixes the parts each text
must have (FR-005) and that the number is interpolated (FR-004, FR-020). Device texts (takes) live in
`assets/js/i18n/locales/{en-US,pt-BR}.json`: `recorder.limit.kept_takes` (plural with `{count}`),
`recorder.limit.delete_to_record`, `recorder.limit.pro_raises`.

## Screens touched (no new route)

| Screen | Route | Change |
|---|---|---|
| Exercise list | `/exercises` | "Read-only" Tag on read-only own exercises; `exercises` notice on New when at/over the limit is shown only after a refused attempt |
| Exercise editor | `/exercises/new`, `/exercises/:id` (and customize from template) | `exercises` notice on refused Save (form kept); read-only: notice at top, inputs disabled, no Save, Delete kept; add clip / add tablature disabled with `clips` / `tablatures` notice when at/over the limit; all existing items listed and playable |
| My plans | `/plans` | `plans` notice on refused create/duplicate; `active_plans` notice on refused activate; Tag on read-only plans; active marks use the effective set |
| Plan | `/plan`, `/plan/:id` | read-only: notice, rename and block editing hidden; Practice, Activate, Publish, Delete kept |
| Gallery plan / publication | `/gallery/plans/:key`, `/gallery/publications/:id` | `plans` notice on refused copy |
| Practice session | `/practice` | kept-takes notice before recording (device, see `device-and-test-support.md`) |
| Progress | `/progress?week=` | `history` notice in place of an older week's data |

All screens: Pro sees no notice, no Tag, no disabled control that was enabled before (FR-019).
