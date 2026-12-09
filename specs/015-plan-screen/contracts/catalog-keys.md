# Contract — Catalog keys (Plan screen)

Server copy: Gettext (`priv/gettext/default.pot`, `pt_BR`/`en` `default.po`; validation in
`errors.*`). Client copy: `assets/js/i18n/locales/{pt-BR,en}.json` (key-identical, checked by
`assets/test/catalog.test.ts`). Ids match `^[a-z0-9_]+(\.[a-z0-9_]+)+$`; design keys are
snake-cased. Existing ids are kept and revalued with design copy; only missing strings get new
ids. Every id the Plan screen renders MUST have an `en` msgstr (`catalog_test.exs` asserts the
server ids listed here). No exclamation marks; placeholders are interpolated, never concatenated.

## 1. New server (Gettext) ids

| Gettext id | Design key | pt_BR | en |
|---|---|---|---|
| `plan.intro` | `plan.intro` | Escolha um dia, adicione exercícios da biblioteca e ajuste duração, andamento e ferramentas de cada bloco. | Pick a day, add exercises from the library and adjust the duration, tempo and tools of each block. |
| `plan.week_total` | `plan.weekTotal` | Total na semana | Week total |
| `plan.study_days` | `plan.studyDays` | Dias de estudo | Practice days |
| `plan.library.search_placeholder` | `plan.library.searchPlaceholder` | Nome do exercício | Exercise name |
| `plan.library.filter_label` | `plan.library.filterLabel` | Filtrar por categoria | Filter by category |
| `plan.library.label` | `plan.library.label` | Biblioteca de exercícios | Exercise library |
| `plan.library.item_meta` | **added to design catalogs** as `plan.library.itemMeta` | %{category} · %{minutes} min | %{category} · %{minutes} min |

## 2. Existing server ids revalued (design copy wins)

| Id | pt_BR now → new | en new |
|---|---|---|
| `plan.library.search_label` | Buscar exercício (unchanged) | Search exercises |
| `plan.library.category_all` | Todas as categorias → Todas | All |
| `plan.library.no_results` | Nenhum exercício corresponde à busca. → Nenhum exercício com esse filtro. | No exercises match this filter. |
| `plan.library.new_exercise` | Novo exercício → Criar novo exercício | Create new exercise |
| `plan.library.clear_filters` | Limpar filtros (unchanged) | Clear filters |
| `plan.library.title` | Biblioteca (unchanged) | Library |
| `plan.library.empty` | (unchanged 003 empty-library copy) | You don't have exercises yet. Create the first one to build your plan. |
| `plan.practice_today` | Praticar hoje (unchanged) | Practice today |
| `plan.day.monday` … `plan.day.sunday` | Segunda-feira → Segunda, Terça-feira → Terça, Quarta-feira → Quarta, Quinta-feira → Quinta, Sexta-feira → Sexta (Sábado, Domingo unchanged) | Monday … Sunday |
| `plan.default_name`, `plan.empty.*`, `plan.create`, `plan.creating`, `plan.leave.*`, `plan.status.gone`, `plan.error.generic`, `page_title.plan` | unchanged | en msgstr filled if empty |

## 3. Client catalog keys

### 3.1 New

| Key | Design key | pt-BR | en |
|---|---|---|---|
| `plan.duration.minutes` | `common.minutes` | one/other: `{count} min` | one/other: `{count} min` |
| `plan.duration.hours` | 04 § 5.3 format | `{hours}h {minutes}` | `{hours}h {minutes}` |
| `plan.week.today_note` | `plan.week.todayNote` | `{total} · hoje` | `{total} · today` |
| `plan.week.label` | `plan.week.label` | Semana | Week |
| `plan.study_days_value` | `plan.studyDaysValue` | `{count} de 7` | `{count} of 7` |
| `plan.block.meta` | `common.minutes` + `common.bpmRange` (**added as `plan.block.meta`**) | `{duration} min · {start}→{target} bpm` | same |
| `plan.block.context` | 03 § 4 header | `{category} · {day}` | same |
| `plan.block.tools` | `plan.block.tools` | Ferramentas na hora de praticar | Tools while practicing |
| `plan.block.notes_placeholder` | `plan.block.notesPlaceholder` | Ex.: manter a mão direita relaxada, subir 4 bpm por dia | E.g. keep the picking hand relaxed, go up 4 bpm a day |
| `plan.block.unit_minutes` | **added** `plan.block.unitMinutes` | min | min |
| `plan.block.unit_bpm` | **added** `plan.block.unitBpm` | bpm | bpm |
| `plan.library.add_to` | `plan.library.addTo` | `Toque para adicionar em {day}` | `Tap to add to {day}` |
| `common.decrease` | `common.decrease` | `Diminuir {label}` | `Decrease {label}` |
| `common.increase` | `common.increase` | `Aumentar {label}` | `Increase {label}` |
| `category.{warm_up,technique,scales,chords,repertoire,ear_training}` | category names | same values as server `Category.label/1` | same |

(`category.*` are added only if the client catalog lacks them; the board needs the category name
on the block's first line and in the editor context.)

### 3.2 Revalued

| Key | pt-BR now → new | en new |
|---|---|---|
| `plan.rest_day` | Descanso (unchanged) | Rest |
| `plan.block.empty_panel` | → Selecione um bloco na semana para ajustar duração, andamento e ferramentas. | Select a block in the week to adjust its duration, tempo and tools. |
| `plan.block.rule` | → (design `plan.block.defaultsNote`) Duração e andamento começam com o padrão do exercício. O que você mudar aqui vale só para este bloco. Na prática, o metrônomo parte do seu último andamento limpo registrado. | Duration and tempo start from the exercise defaults. What you change here applies to this block only. During practice, the metronome starts from your last logged clean tempo. |
| `plan.block.duration` | Duração (min) → Duração | Duration |
| `plan.block.start_bpm` | Andamento inicial (bpm) → Andamento inicial | Starting tempo |
| `plan.block.target_bpm` | Andamento alvo (bpm) → Andamento alvo | Target tempo |
| `plan.block.notes` | Anotações → Notas para este bloco | Notes for this block |
| `plan.block.move_prev_day` | Mover para o dia anterior → Dia anterior | Previous day |
| `plan.block.move_next_day` | Mover para o próximo dia → Dia seguinte | Next day |
| `plan.block.remove` | Remover → Remover bloco | Remove block |
| `plan.day.*` | as § 2 (short pt names) | unchanged |

Unchanged and still used: `plan.block.move_up`, `plan.block.move_down`, `plan.block.duplicate`,
`plan.block.actions`, `plan.block.metronome`, `plan.block.notes_count`,
`plan.block.unavailable.*`, `plan.block.add_to_day`, `plan.over_limit`, `plan.error.*`,
`plan.status.gone`, `plan.leave.*`, `state.*`, `offline.*`, `exercise.error.*`.

### 3.3 Removed (no remaining reference)

`plan.minutes`, `plan.hours`, `plan.hours_minutes`, `plan.study_days`, `plan.week_total`
(client — the labels are server-rendered now), `plan.today`, `plan.block.select`. Server
`plan.today` and `plan.rest_day` are removed from Gettext if `mix gettext.extract` finds no use.

## 4. Design catalogs (`docs/system-design/strings.{pt-BR,en-US}.json`)

Added in both languages: `plan.library.itemMeta`, `plan.block.meta`, `plan.block.unitMinutes`,
`plan.block.unitBpm`. Nothing is removed.
