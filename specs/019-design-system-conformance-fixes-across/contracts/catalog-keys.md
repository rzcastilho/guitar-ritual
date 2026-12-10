# Catalog Keys: Design System Conformance Fixes (019)

**Where the keys live:**
- **Server:** Gettext msgids in `priv/gettext/default.pot` and in
  `priv/gettext/{pt_BR,en}/LC_MESSAGES/default.po`. Errors are in `errors.po`.
- **Client:** keys in `assets/js/i18n/locales/{pt-BR,en}.json`.
- `mix gettext.extract --check-up-to-date` and `catalog_coverage_test.exs` must pass.

**Copy rules:**
- pt-BR values come from `docs/system-design/strings.pt-BR.json` where it has them.
- Where the design copy names an unbuilt feature, the value is adapted, and the adaptation is
  recorded in `06-screens.md` (research R-09, R-10, R-18, R-20).

## 1. Changed values (keys unchanged)

| Catalog | Key | pt-BR (old → new) | en (old → new) |
|---|---|---|---|
| server | `exercise.category.improvisation` | Improvisação → **Improviso** | unchanged (Improvisation) |
| server | `exercise.category.ear_training` | Treino auditivo → **Ouvido** | unchanged (Ear training) |
| server | `gallery.topic.improvisation` | Improvisação → **Improviso** | unchanged |
| server | `gallery.topic.ear_training` | Percepção musical → **Ouvido** | unchanged |
| client | `category.improvisation` | Improvisação → **Improviso** | unchanged |
| client | `category.ear_training` | Treino auditivo → **Ouvido** | unchanged |
| client | `practice.category.improvisation` | Improvisação → **Improviso** | unchanged |
| client | `practice.category.ear_training` | Percepção → **Ouvido** | unchanged (Ear training) |
| server | `practice.heading` | Praticar → **Sessão de hoje** | Practice → **Today's session** |
| server | `gallery.heading` | Galeria de planos → **Galeria** | Plan gallery → **Gallery** |
| server | `login.feature.practice.text` | "…vídeos, tablatura e braço em uma tela." → **"Cronômetro, metrônomo e vídeos em uma tela."** | → **"Timer, metronome and videos on one screen."** |

## 2. New keys

### Server (Gettext, `default`)

| msgid | pt-BR | en |
|---|---|---|
| `plan.my_plans` | Meus planos | My plans |
| `page_title.plans` | Meus planos | My plans |
| `plans.title` | Meus planos | My plans |
| `plans.back` | ← Voltar ao plano ativo | ← Back to the active plan |
| `plans.intro` | Você pratica por um plano de cada vez, o plano ativo. Os outros ficam guardados aqui. | You practice one plan at a time, the active plan. The others are kept here. |
| `plans.new` | Novo plano | New plan |
| `plans.status.label` | Situação | Status |
| `plans.status.active` | Ativo | Active |
| `plans.status.copied_from` | Copiado de %{author} | Copied from %{author} |
| `plans.summary` (plural on `days`, via `dngettext`) | %{count} dia de estudo · %{duration} por semana / %{count} dias de estudo · %{duration} por semana | %{count} practice day · %{duration} a week / %{count} practice days · %{duration} a week |
| `plans.no_blocks` | Ainda sem blocos | No blocks yet |
| `plans.open` | Abrir | Open |
| `plans.open_named` | Abrir: %{name} | Open: %{name} |
| `plans.duplicate_named` | Duplicar: %{name} | Duplicate: %{name} |
| `plans.rename_named` | Renomear: %{name} | Rename: %{name} |
| `plans.delete_named` | Excluir: %{name} | Delete: %{name} |
| `plans.delete.confirm_named` | Confirmar exclusão: %{name} | Confirm deletion: %{name} |
| `plans.delete.hint` | Pressione de novo para excluir "%{name}" e seus blocos. Esc cancela. | Press again to delete "%{name}" and its blocks. Esc cancels. |
| `plans.empty.title` | Você ainda não tem um plano | You don't have a plan yet |
| `plans.empty.text` | Um plano é a sua semana de estudo: os exercícios de cada dia, com duração e andamento. Comece por um plano pronto ou monte o seu do zero. | (from `strings.en-US.json` `plans.empty.text`) |
| `plans.empty.ready.title` | Começar por um plano pronto | (from `strings.en-US.json`) |
| `plans.empty.ready.text` | Escolha na galeria um plano da equipe para o seu nível e copie para a sua conta. | (from `strings.en-US.json`) |
| `plans.empty.scratch.title` | Montar do zero | (from `strings.en-US.json`) |
| `plans.empty.scratch.text` | Crie um plano vazio e adicione exercícios dia a dia. | (from `strings.en-US.json`) |
| `exercises.intro` | Sua biblioteca. Cada exercício guarda instruções e trechos de vídeo, e pode virar um bloco em qualquer dia do plano. | Your library. Each exercise holds instructions and video clips, and can become a block on any day of the plan. |
| `editor.info.title` | Informações | Details |
| `editor.summary.material` | Material anexado | Attached material |
| `gallery.intro` | Planos prontos da equipe. Copie um plano para a sua conta e adapte como quiser. | Ready-made plans from the team. Copy a plan to your account and adapt it as you like. |
| `gallery.empty.action` | Voltar ao plano | Back to the plan |
| `landing.facts.install.value` | 0 | 0 |
| `landing.facts.install.label` | Instalações: roda no navegador | Installs: runs in the browser |
| `landing.nav.plans` | Planos prontos | Ready-made plans |
| `landing.plans.eyebrow` | Planos prontos | Ready-made plans |
| `landing.plans.title` | Não sabe por onde começar? Copie um plano. | Not sure where to start? Copy a plan. |
| `landing.plans.text` | A galeria tem planos prontos da equipe para cada nível. A cópia é sua: mude o que quiser. | The gallery has ready-made plans from the team for every level. The copy is yours: change anything you like. |
| `landing.plans.cta` | Entrar para ver a galeria | Sign in to see the gallery |
| `landing.faq.beginners.q` | Serve para quem está começando? | Is it for beginners? |
| `landing.faq.beginners.a` | Serve. A galeria tem planos da equipe para iniciantes, intermediários e avançados, e você pode copiar um e adaptar. | Yes. The gallery has team plans for beginners, intermediate and advanced players, and you can copy one and adapt it. |

**Reused server keys (no change):**
- `plan.make_active`, `plan.make_active_named`, `plan.duplicate`, `plan.rename`, `plan.delete`
- `plan.delete.active_note`, `common.confirm_delete`, `common.cancel`
- `plan.status.*`, `plan.not_found`, `plan.error.action_failed`, `plan.error.limit` (errors)
- `plan.list.no_active_notice`, `plan.name.label`, `plan.rename.save`, `plan.rename.cancel`
- `plan.creating`, `plan.origin.*`

### Client (JSON)

| Key | pt-BR | en |
|---|---|---|
| `plan.week.free` | Livre | Free |
| `practice.header.edit_plan` | Editar plano | Edit plan |

## 3. Removed keys

The following keys are removed from `.pot`/`.po` once no code references them, so
`gettext.extract --check-up-to-date` stays clean:
- `plan.list.title` ("Seus planos")
- `plan.list.new`
- `plan.delete.title`, `plan.delete.body`, `plan.delete.cancel`, `plan.delete.confirm`
  (the dialog is gone)
- `plan.state.active`, `plan.state.inactive` (`#plan-active-state` is gone)

`catalog_test.exs` and `catalog_coverage_test.exs` are updated to match.

`landing.facts.days.*` stays, because the days fact is kept.
