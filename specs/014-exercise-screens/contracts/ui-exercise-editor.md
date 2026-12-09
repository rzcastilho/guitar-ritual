# UI contract — Exercise editor (`/exercises/new`, `/exercises/:id`, `GuitarRitualWeb.ExerciseEditorLive`)

The template read-only view (`#template-view`, 009) is unchanged except that its Customize link
uses the `outline-button` class. Everything below concerns the own-exercise and new-exercise
editor. Ids marked *kept* already exist.

## 1. Layout

`div.exercise-editor` (*kept*): wrapping flex row, gap 24.

| Column | Element | Flex | Order |
|---|---|---|---|
| Form | `form#exercise-form[phx-hook=ExerciseEditor]` (*kept*) | `999 1 600px`, `min-inline-size: 0` | first |
| Summary | `aside#exercise-summary.card` (*kept*, `phx-update="ignore"`) | `1 1 300px`, `min-inline-size: 0` | second (stacks below the form) |

No sideways scroll at 320–1920; at 390 the summary's top is below the form's bottom.

## 2. Form fields, in order

| Field | Element | Rule |
|---|---|---|
| Name | `input#exercise_name` (*kept*) labelled "Nome do exercício" | Prominent field: height 48, padding 12 × 14, text 17. Error below: `editor.error.name`. |
| Category | `fieldset#exercise-category` (*kept*) with `legend` "Categoria" and radios `#exercise_category_{category}` | Each radio inside `label.category-option.chip`: 12-pt dot + name; checked = single rule; arrow keys move selection (native radio group). Missing category → existing error below the group. |
| Instructions | `textarea#exercise_instructions` (*kept*) | 3 rows min, vertical resize only; hint kept. |
| Duration | stepper `#stepper-duration` around `input#exercise_default_duration_minutes` | min 5, max 120, step 5, unit "min". |
| Start tempo | stepper `#stepper-start-bpm` around `input#exercise_default_start_bpm` | 40–240, step 1, unit "bpm". |
| Target tempo | stepper `#stepper-target-bpm` around `input#exercise_default_target_bpm` | 40–240, step 1, unit "bpm". |
| Video clips | `section#clips-section` (§ 4) | |
| Actions | `div.form-actions`: `button#save-exercise.primary-button` "Salvar exercício" (*kept*, only primary in the form area), `div#exercise-save-indicator[role=status]` (*kept*, gains `data-view-href`), `a#back-to-list` (*kept*), `button#delete-exercise` (*kept id*, two-press contract of [ui-exercise-list.md § 4](./ui-exercise-list.md#4-delete-button-own-rows-same-contract-in-the-editor-as-delete-exercise), with `span#delete-impact-editor` and `p#delete-error-editor`) — only for a stored own exercise. |

Stepper anatomy (`ExerciseComponents.stepper/1`):

```html
<div id="stepper-duration" class="stepper well">
  <label for="exercise_default_duration_minutes">Duração padrão</label>
  <div class="stepper-row">
    <button type="button" id="stepper-duration-decrease" class="icon-button-circular"
            data-stepper-step="-1" aria-controls="exercise_default_duration_minutes"
            aria-label="Diminuir Duração padrão" disabled?>−</button>
    <span class="stepper-value">
      <input type="number" id="exercise_default_duration_minutes" name="exercise[default_duration_minutes]"
             min="5" max="120" step="5" inputmode="numeric" class="stepper-input" aria-invalid?>
      <span class="stepper-unit">min</span>
    </span>
    <button type="button" id="stepper-duration-increase" … data-stepper-step="1" aria-label="Aumentar Duração padrão">+</button>
  </div>
  <p id="exercise_default_duration_minutes_error" class="field-error">…</p>
</div>
```

Value in display face 26/600, tabular; unit 14/500 `text.tertiary`. Buttons 44-point circular
(`bg.raised`, `border.control`). Steppers sit in a wrapping row (basis 200–240, gap 16).

Removed: `#delete-exercise-dialog`, `#cancel-delete`, `#confirm-delete`, `#delete-blocks-impact`.
Kept: `#unsaved-changes-dialog`, `#stale-exercise-dialog`, `#exercise-alert`, `#exercise-status`,
`#save-as-new`, `#deleted-elsewhere-back`.

## 3. Save feedback

| Outcome | `#exercise-save-indicator` content | Lifetime |
|---|---|---|
| saving | spinner + "Salvando…" (012) | until the result |
| saved | check icon + "Salvo." (`editor.saved`, `text.success`) + `a#exercise-saved-view` "Ver exercícios" (`editor.view_exercises`) → `/exercises?{q,category}` | **until the next input/change in the form**, a new save, or leaving |
| not saved | 012 "Não salvo. Suas alterações continuam na tela." + `button#exercise-save-retry` "Tentar de novo" (role=alert) | until a save succeeds |
| invalid | cleared; errors under each field; focus to the first invalid field (*kept*) | |

## 4. Video clips section (`section#clips-section`, heading "Trechos de vídeo do YouTube")

### 4.1 Clip row `li#clip-row-{key}.clip-row` inside `ol#clip-list` (*kept ids*)

Order: thumbnail → name → range → link → loop chip → remove.

| Part | Element | Rule |
|---|---|---|
| Thumbnail | `span.clip-thumb` + `img[alt=""][loading=lazy][referrerpolicy=no-referrer]` | 112 × 64, `radius.sm`; placeholder background shows when the image fails or offline. Rendered for every clip. |
| Name | `p#clip-name-{key}.clip-name` (*kept*) | wraps, never truncated. |
| Range | `p.clip-times` | `span.clip-interval.gr-numeral` "2:15 – 3:40" (spaced en dash) + `span.clip-duration` "1:25 de duração" / "1:25 long" (`editor.video.length`). |
| Address | `a#clip-link-{key}` | text `youtube.com/watch?v={id}`, href `https://www.youtube.com/watch?v={id}`, `target=_blank`, `rel="noopener noreferrer"`, 13, sr-only new-tab hint. |
| Loop | `button#clip-loop-{key}.chip[aria-pressed]` "Repetir trecho" + hidden `exercise[clips][i][loop]` | `phx-click="toggle_clip_loop"` `phx-value-key`; changes the draft (counts as unsaved change). |
| Remove | `button#clip-remove-{key}.icon-button-circular-outline` (*kept id*) | 44-pt, `hero-x-mark` icon, `aria-label` "Remover trecho {name}" (`editor.video.remove`). |

Removed: `#clip-preview-{key}` per-row Preview buttons; the checkbox switch `#clip-loop-{key}` input
becomes the button above (same id).

### 4.2 Add-clip inline form (`fieldset#clip-fields`, fields belong to `form#clip-form`)

| Field | Id | Flex | Label | Extras |
|---|---|---|---|---|
| Video link | `#clip_url` | 3 | "Link do vídeo" | `inputmode=url`, placeholder "https://…" |
| Start | `#clip_start` | 1 | "Início" | tabular, placeholder "0:00", `inputmode=numeric` |
| End | `#clip_end` | 1 | "Fim" | same |
| Clip name | `#clip_name` | 2 | "Nome do trecho" | placeholder "Ex.: demonstração lenta" |
| Add | `button#add-clip.secondary-button` | — | "Adicionar trecho" | last item; disabled at 20 clips |

Errors: `p#clip_{field}_error.field-error` directly below its field, `aria-invalid="true"` on the
field, `aria-describedby` includes the error; same text copied into `div#clip-alert[role=alert]`
(visually hidden) on the failed add; focus moves to the first invalid field.

| Case | Message (pt_BR / en) |
|---|---|
| link missing or not YouTube | "Não reconheci esse link. Cole o endereço completo de um vídeo do YouTube." / "That link wasn't recognized. Paste the full address of a YouTube video." |
| time malformed or > 720:00 | "Informe início e fim no formato minutos:segundos, por exemplo 2:15." / "Enter start and end as minutes:seconds, for example 2:15." |
| end ≤ start | "O fim do trecho precisa vir depois do início." / "The clip's end has to come after its start." |

### 4.3 Clip preview (`div#clip-preview[phx-hook=ClipPreview][phx-update=ignore]`, *kept id*)

Hidden when the list is empty; placed after `#clip-list`. Built by the client:

| Part | Id (prefix `clip-preview-player`) | Rule |
|---|---|---|
| Selector | `#clip-preview-selector[role=group]` with `button#clip-preview-pick-{key}[aria-pressed]` | name 14/500 + range 12 `text.tertiary`; min height 48; first pressed by default. |
| Video area | `#clip-preview-player-video` | 16:9, `bg.media`; before playing: clip name top-left + `button#clip-preview-player-play` media button 72 (accessible name "Reproduzir"/"Play"). The platform iframe is created only after the first play or pick. |
| Position bar | `#clip-preview-player-elapsed`, `progress#clip-preview-player-progress`, `#clip-preview-player-length` | elapsed within the clip / bar spanning only the clip / clip length (`text.tertiary`); tabular; ≥ 1 update per second while playing. Example: video at 2:27 of a 2:15–2:45 clip → "0:12" and "0:30". |
| Back to clip start | `button#clip-preview-player-restart.secondary-button` | seeks to the clip start. |
| Loop | `button#clip-preview-player-loop.chip[aria-pressed]` | starts from the clip's draft loop; playback only; never changes the form. |
| Speed | `#clip-preview-player-speeds[role=group]` with `button#clip-preview-player-speed-{0.5,0.75,1}[aria-pressed]` | pill segmented, labels "0,5×", "0,75×", "1×" (pt) / "0.5×"… (en); starts at 1×; 36-pt pill, 44-pt hit area. |
| Open on YouTube | `a#clip-preview-player-open` | right end, 13, `watch?v={id}&t={start}s`, new tab, no referrer. |
| Unavailable | `#clip-preview-player-failure` (*kept*) | 16:9 kept on `bg.media`, "Este vídeo não pode ser tocado aqui." + reason + `a#clip-preview-player-open-youtube`. Form, list and Save stay usable. |

Removing the selected clip stops playback and selects the first remaining clip; removing the last
clip hides the preview.

## 5. Summary card (`aside#exercise-summary`)

| Part | Id | Rule |
|---|---|---|
| Heading | `h2#exercise-summary-heading` (*kept*) | "Como aparece no plano" (`editor.summary.in_plan`). |
| Preview | `#summary-category`, `#summary-name`, `#summary-duration`, `#summary-tempo` (*kept*) | updated on every input by the hook. |
| Material | `dl#summary-material` with `dt` "Trechos de vídeo" / `dd#summary-videos` "2 vídeos" | inline definition list (label left, value `text.secondary` right, `border.subtle` line); count includes unsaved clips. |
| No material | `p#summary-instructions-only` "Só instruções" | shown instead of the `dl` when there are no clips; never an empty block. |

## 6. Accessibility checklist (PR review, Principle V)

- Steppers: labelled −/+ (44), disabled at limits, typed value + Up/Down arrows, error below.
- Chips (category radios, loop, selector, speed, player loop) report checked/pressed state.
- Field errors directly below the field, `aria-invalid`, announced (assertive for clip errors).
- "Salvo. Ver exercícios" in a polite region; failures assertive.
- Two-press delete as in the list.
- 44-point targets, visible focus, both themes 4.5:1, axe clean in dark and light (new, edit with
  clips, failed add-clip, armed delete, preview loaded, preview unavailable), reduced motion.
