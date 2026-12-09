# Contract — Catalog keys

Server copy lives in Gettext (`priv/gettext/default.pot`, `pt_BR` and `en` `default.po`;
validation messages in `errors.pot`/`errors.po`). Client copy lives in
`assets/js/i18n/locales/{pt-BR,en}.json`. Ids follow `^[a-z0-9_]+(\.[a-z0-9_]+)+$`; design keys are
snake-cased. pt_BR is the default locale; every id these two screens render MUST also have an `en`
msgstr (today `en` covers 70 of 194 ids) — `catalog_test.exs` gains an assertion for the ids
listed here.

## 1. New server ids

| Gettext id | Design key | pt_BR | en |
|---|---|---|---|
| `exercises.row.meta` | — (format) | `%{category} · %{origin}` | `%{category} · %{origin}` |
| `exercises.row.defaults` | `common.minutes` + `common.bpmRange` | `%{minutes} min · %{start}→%{target} bpm` | same |
| `exercises.defaults` | `exercises.defaults` | Duração e andamento padrão | Default duration and tempo |
| `exercises.material` | `exercises.material` | Material anexado | Attached material |
| `exercises.origin.template` | `exercises.origin.template` (**added to design catalogs**) | modelo | template |
| `exercises.edit_named` | — | Editar %{name} | Edit %{name} |
| `exercises.delete_named` | — | Excluir %{name} | Delete %{name} |
| `exercises.confirm_delete_named` | — | Confirmar exclusão de %{name} | Confirm deletion of %{name} |
| `common.delete` | `common.delete` | Excluir | Delete |
| `common.confirm_delete` | `common.confirmDelete` | Confirmar exclusão | Confirm deletion |
| `common.clear` | `common.clear` | Limpar | Clear |
| `common.edit` | `common.edit` | Editar | Edit |
| `common.decrease` | `common.decrease` | Diminuir %{label} | Decrease %{label} |
| `common.increase` | `common.increase` | Aumentar %{label} | Increase %{label} |
| `exercises.empty` | `exercises.empty` | Nenhum exercício com esse filtro. Limpe a busca ou crie um novo exercício. | No exercises match this filter. Clear the search or create a new exercise. |
| `exercises.delete_failed` | **added to design catalogs** | O exercício não foi excluído. Confira a conexão e tente de novo. | The exercise wasn't deleted. Check your connection and try again. |
| `editor.summary.in_plan` | `editor.summary.inPlan` | Como aparece no plano | How it looks in the plan |
| `editor.summary.videos` | `editor.summary.videos` | Trechos de vídeo | Video clips |
| `editor.video.title` | `editor.video.title` | Trechos de vídeo do YouTube | YouTube video clips |
| `editor.video.length` | `editor.video.length` | %{length} de duração | %{length} long |
| `editor.video.loop` | `editor.video.loop` | Repetir trecho | Loop clip |
| `editor.video.remove` | `editor.video.remove` | Remover trecho %{name} | Remove clip %{name} |
| `editor.video.name_placeholder` | `editor.video.namePlaceholder` | Ex.: demonstração lenta | E.g. slow demonstration |
| `editor.error.name` | `editor.error.name` | Dê um nome ao exercício antes de salvar. | Give the exercise a name before saving. |

## 2. Existing ids whose value changes (design copy wins)

| Id | pt_BR now → new | en new |
|---|---|---|
| `exercise.origin.own` | Meu → seu exercício | your exercise |
| `exercise.origin.template` | (kept for the template view badge) | Template |
| `exercise.deleted` | Exercício excluído. (unchanged) | Exercise deleted. |
| `exercise.material.instructions_only` | → Só instruções | Instructions only |
| `exercise.material.videos.one/other` | → `%{count} vídeo` / `%{count} vídeos` | `%{count} video` / `%{count} videos` |
| `exercise.save` | → Salvar exercício | Save exercise |
| `exercise.field.name` | → Nome do exercício | Exercise name |
| `exercise.field.category` | → Categoria | Category |
| `exercise.field.duration` | → Duração padrão | Default duration |
| `exercise.back_to_list` | → ← Voltar aos exercícios | ← Back to exercises |
| `clip.field.url` / `.start` / `.end` / `.name` | → Link do vídeo / Início / Fim / Nome do trecho | Video link / Start / End / Clip name |
| `clip.add` | → Adicionar trecho | Add clip |
| `clip.default_name` | → Trecho %{n} | Clip %{n} |
| `clip.empty` | → Nenhum trecho adicionado ainda. | No clips added yet. |
| `errors.pot` `clip.error.link_required`, `clip.error.link_not_recognized` | → design `editor.video.error.link` | That link wasn't recognized. Paste the full address of a YouTube video. |
| `errors.pot` `clip.error.time_format`, `clip.error.time_too_long`, `clip.error.end_required` | → design `editor.video.error.time` | Enter start and end as minutes:seconds, for example 2:15. |
| `errors.pot` `clip.error.end_after_start` | → design `editor.video.error.order` | The clip's end has to come after its start. |

All other ids rendered by the list and editor (search label, count, filter "All", unsaved/stale
dialogs, invitation, template view, units, hints) keep their pt_BR value and get an `en` msgstr.

## 3. Removed server ids

`exercises.no_results`, `exercises.clear_filters`, `exercise.delete_confirm.title`,
`exercise.delete_confirm.body`, `exercise.cancel` (if no other caller remains — checked with
`mix gettext.extract --check-up-to-date`), `clip.preview`, `clip.preview_named`, `clip.remove`
(replaced by the icon button's named label), `exercise.summary.heading` (replaced by
`editor.summary.in_plan`).

## 4. Client ids (`assets/js/i18n/locales/*.json`)

| Id | pt-BR | en |
|---|---|---|
| `editor.saved` | Salvo. | Saved. |
| `editor.view_exercises` | Ver exercícios | View exercises |
| `editor.preview.clips` | Trechos | Clips |
| `editor.preview.elapsed_label` | Tempo no trecho | Time in clip |
| `editor.preview.length_label` | Duração do trecho | Clip length |
| `clip_player.speed.option` (*kept*) | must render `0,5×` / `0,75×` / `1×` | `0.5×` / `0.75×` / `1×` |

Existing `clip_player.*`, `media.video.*`, `state.*`, `common.retry` are reused.

## 5. Design catalog files

`docs/system-design/strings.{pt-BR,en-US}.json` gain `exercises.origin.template` and
`exercises.deleteFailed` so the design catalog lists the same copy as the product catalog
(the catalog wins over the prompt's wording; FR-016).
