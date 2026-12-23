# Contract: Catalog text (Gettext, `priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po` + `default.pot`)

All strings come from the catalogs (Principle V, FR-025). Plan names are user text, interpolated as
plain text. `n` = number of active plans.

## New msgids

| msgid | en | pt_BR | Where |
|---|---|---|---|
| `plan.activate` | Activate | Ativar | `/plans` row, `/plan` header |
| `plan.activate_named` | Activate “%{name}” | Ativar “%{name}” | accessible name |
| `plan.deactivate` | Deactivate | Desativar | `/plans` row, `/plan` header |
| `plan.deactivate_named` | Deactivate “%{name}” | Desativar “%{name}” | accessible name |
| `plan.status.deactivated` | Plan deactivated. | Plano desativado. | status region |
| `plan.state.active` | Active | Ativo | `/plan` header state |
| `plan.state.inactive` | Inactive | Inativo | `/plan` header state |
| `plans.error.active_limit` | You can have up to %{count} active plans. Deactivate one to activate this plan. | Você pode ter até %{count} planos ativos. Desative um para ativar este plano. | error notice (`count` = 3) |
| `plan.practice_today_count` (plural, `ngettext`) | Practice today: %{count} active plan / Practice today: %{count} active plans | Praticar hoje: %{count} plano ativo / Praticar hoje: %{count} planos ativos | header, n ≥ 2 |
| `plan.delete.only_active_note` | This is your only active plan. No other plan will become active. | Este é o seu único plano ativo. Nenhum outro plano será ativado. | delete confirmation, n = 1 |
| `plan.delete.other_active_note` | This plan is active. Your other active plans stay active. | Este plano está ativo. Seus outros planos ativos continuam ativos. | delete confirmation, n ≥ 2 |
| `plan.copy.activate` | Activate | Ativar | copy dialog button |
| `practice.group_label` | Blocks of %{name} | Blocos de %{name} | `aria-label` of a plan group section; **client catalog** `assets/js/i18n/locales/{en-US,pt-BR}.json`, not Gettext |

## Changed msgstr

| msgid | en (new) | pt_BR (new) |
|---|---|---|
| `plan.copy.activate_title` | Activate “%{name}”? | Ativar “%{name}”? |

## Retired (removed from `.pot` and both `.po` files once unused)

`plan.make_active`, `plan.make_active_named`, `plan.copy.make_active`, `plan.delete.active_note`.

## Header "Practice today" selection

| Active set | This plan | Text |
|---|---|---|
| 0 | — | `plan.practice_today_choose` (unchanged) |
| 1 | is it | `plan.practice_today` (unchanged) |
| 1 | another | `plan.practice_today_active` with that plan's name (unchanged) |
| 2–3 | any | `plan.practice_today_count` with `count: n` |

## Practice screen

Group heading text is the plan name itself (no msgid); shown only with 2+ contributing plans.
Existing practice strings (`practice.no_active_plan`, `practice.choose_plan`, rest-day strings)
are unchanged.
