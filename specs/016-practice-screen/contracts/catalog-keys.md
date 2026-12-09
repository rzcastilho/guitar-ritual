# Contract — Catalog keys (practice screen)

The client copy lives in `assets/js/i18n/locales/{pt-BR,en}.json`. Both files hold the same keys,
which `assets/test/catalog.test.ts` checks.

Rules for this feature:

- Existing ids are kept and revalued with design copy (`docs/system-design/strings.*.json`, `session.*` / `metronome.*`). Only missing strings get new ids.
- Placeholders are interpolated, never concatenated.
- No value is written in capitals. The overline is uppercased by CSS.
- The server Gettext catalog is **unchanged**, because every string below is client-rendered.

## 1. New client keys

| Key | pt-BR | en | Design key |
|---|---|---|---|
| `practice.header.progress_label` | Progresso | Progress | `session.progress` (short form) |
| `practice.blocks.heading` | Blocos da sessão | Session blocks | `session.blocks` |
| `practice.focus.overline` | {category} · {minutes} min | {category} · {minutes} min | — |
| `practice.block.meta` | {category} · {minutes} min · {state} | {category} · {minutes} min · {state} | — |
| `practice.transport.previous` | Bloco anterior | Previous block | `session.prev` |
| `practice.transport.next` | Próximo bloco | Next block | `session.next` |
| `practice.zero.title` | Tempo esgotado. | Time's up. | — |
| `practice.tools.note` | Definidas no plano para este bloco | Set in the plan for this block | `session.tools.note` |
| `practice.tools.none_link` | no plano | in the plan | — |

## 2. Existing client keys revalued

| Key | pt-BR new | en new |
|---|---|---|
| `practice.focus.notes` | Suas notas para este bloco | Your notes for this block |
| `practice.zero.message` | Conclua o bloco ou reinicie o cronômetro. | Complete the block or restart the timer. |
| `practice.tools.heading` | Ferramentas do bloco | Block tools |
| `practice.tools.none` | Este bloco não tem ferramentas — vincule-as {link}. | This block has no tools — link them {link}. |
| `practice.metronome.turn_on` | Ligar metrônomo | Start metronome |
| `practice.metronome.turn_off` | Parar metrônomo | Stop metronome |
| `practice.metronome.sound_blocked` | O som não começou. Verifique se o aparelho não está no silencioso e pressione Ligar metrônomo de novo. | Sound could not start. Check that the device is not muted and press Start metronome again. |
| `practice.metronome.signature_legend` | Compasso | Time signature (unchanged) |
| `practice.tempo_log.add` | Registrar {bpm} bpm limpo | Log {bpm} bpm clean |
| `practice.tempo_log.empty` | Nenhum andamento limpo registrado para este exercício ainda. | No clean tempo logged for this exercise yet. |
| `practice.timer.restart` | Reiniciar cronômetro | Restart timer (unchanged) |

The `{link}` placeholder in `practice.tools.none` is split by the renderer. The text before it, the
`a#practice-tools-plan-link` holding `practice.tools.none_link`, and the text after it are built as
separate nodes.

## 3. Client keys removed

| Key | Why |
|---|---|
| `practice.tools.soon` | The "coming soon" list is removed (FR-019 and the clarification). |
| `practice.tools.plan_link` | Replaced by the inline link inside `practice.tools.none`. |
| `practice.metronome.state_on`, `practice.metronome.state_off` | `#metronome-state` is removed. The toggle text carries the state (research R-11). |

`catalog_coverage_test.exs` (`@metronome_keys` and the practice contract lists) and
`assets/test/catalog.test.ts` are updated to match. `tool.*` names stay `practice.tool.*` and are
used as tab labels. Only `practice.tool.metronome` is rendered in this wave.

## 4. Design catalogs

`docs/system-design/strings.{pt-BR,en-US}.json` are unchanged. They are design references, not
loaded by the app.
