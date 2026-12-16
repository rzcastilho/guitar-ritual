# Catalog Keys: Design System Conformance Fixes (Local Audit)

## Where each key lives

- **Server keys** live in `priv/gettext/default.pot`, `priv/gettext/pt_BR/LC_MESSAGES/default.po`
  and `priv/gettext/en/LC_MESSAGES/default.po`.
- **Client keys** live in `assets/js/i18n/locales/pt-BR.json` and `en-US.json`.
- **Design catalogs** are `docs/system-design/strings.pt-BR.json` and `strings.en-US.json`. They
  are updated wherever the column says so.

## New server keys

| Key | pt-BR | en-US | Finding |
|---|---|---|---|
| `page_title.publish` | Publicar plano | Publish plan | H2 |
| `page_title.publish_update` | Atualizar publicação | Update publication | H2 |
| `plans.status.copied_from_team` | Copiado da equipe Fretmonk | Copied from the Fretmonk team | L10 |
| `plan.origin.copied_from_team` | Copiado da equipe Fretmonk | Copied from the Fretmonk team | L10 |
| `plan.copy.make_active` | Tornar ativo | Make active | S2 |
| `progress.row.latest` | %{last} bpm | %{last} bpm | M15 |
| `progress.row.of_target` | de %{target} | of %{target} | M15 |
| `progress.weekday.in_sentence.1` … `.7` | segunda, terça, quarta, quinta, sexta, sábado, domingo | Monday … Sunday | L24 |
| `gallery.week.scroll_label` | Dias da semana, role para ver todos | Days of the week, scroll to see all | L19 |

## Changed server values

| Key | pt-BR | en-US | Finding |
|---|---|---|---|
| `progress.load_failed` | Não foi possível carregar seu progresso. | Your progress could not be loaded. | M16 |
| `progress.tempo.title` | Andamento por exercício | Tempo per exercise | L24 |
| `progress.tempo.subtitle`, `progress.no_tempos`, `progress.row.bar_label_*`, `progress.row.note_*` | "tempo limpo" becomes "andamento limpo"; "meta" becomes "alvo" | unchanged unless they say "goal" (then "target") | L24 |
| `progress.chart.today` | Hoje é %{weekday}. … (weekday from `in_sentence`) | unchanged text | L24 |
| `progress.sample.exercise.sweep_arpeggios` | Arpejos com sweep | unchanged | L24 |
| `landing.hero.badge` | Gratuito · no navegador · em português e inglês | Free · in the browser · in Portuguese and English | L23 (design catalog already matches) |

### Landing and sign-in tool lists (L23)

Every `landing.*` and `login.feature.*` entry that lists the tools changes so that:
- the tools are named as metronome, tuner and recorder, in the same sentence;
- tablature and fretboard are named as material.

The entries are found by grepping for cronômetro, timer, clipes and clips. A **Design catalog**
column below means the change is also mirrored into `docs/system-design/strings.*.json`.

| Key | pt-BR | en-US | Finding |
|---|---|---|---|
| `login.feature.practice.text` | Cronômetro, metrônomo, afinador, gravador, vídeos, tablatura e braço na mesma tela. | Timer, metronome, tuner, recorder, videos, tablature and fretboard on one screen. | L23 (Design catalog) |

## Removed server keys

| Key | Replaced by |
|---|---|
| `progress.load_failed.retry` | `common.retry` ("Tentar de novo" / "Try again") (M16) |
| `plan.copy.yes` | `plan.copy.make_active`. The key is removed only if no other caller uses it (S2). |
| `progress.row.headline` | `progress.row.latest` and `progress.row.of_target`. `progress.row.headline_deleted` stays (M15). |

## Client keys (changed values)

| Key | pt-BR | en-US | Design catalog | Finding |
|---|---|---|---|---|
| `editor.chords.labels.title` | Mostrar dentro das notas | Show inside the notes | already matches | M9 |
| `editor.chords.heard.none` | Nenhuma nota marcada ainda. | No note marked yet. | already matches | M10 |
| `practice.tempo_log.heading` | Registro de andamento | Tempo log | `session.log.title` already matches | L15 |
| `offline.title` | Sem conexão. | You're offline. | already matches | L17 |
| `offline.text.practice` | Cronômetro, metrônomo, afinador, gravador, tablatura e braço continuam funcionando. Vídeos e áudios voltam quando a conexão voltar. | Timer, metronome, tuner, recorder, tablature and fretboard keep working. Videos and audio come back when the connection does. | `offline.text` updated to the same value | L17 |
| `practice.summary.progress_link` | Ver progresso | See progress | `session.summary.progress` | S3 (value unchanged in pt-BR; check en) |

## Client keys (new)

None. The chord "added" confirmation (L12) reuses the existing announcement text if one exists. If
none exists, it adds `editor.chords.added`:
- pt-BR: "Acorde adicionado."
- en-US: "Chord added."

## Checks

- `catalog_parity_test.exs`: every `.pot` msgid is translated in both locales.
- `catalog_test.exs`: it pins the values above. Its lists are updated where they pin the old
  values.
- `catalog.test.ts`: the client locale keys are identical across the two languages.
- `page_titles_test.exs` (new): every `page_title.*` literal in `lib/` has a translation in both
  locales.
