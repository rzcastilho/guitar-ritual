# Contract — Practice screen UI (`/practice`)

This is the DOM structure, ids and roles that tests and later waves rely on. Elements marked
**(kept)** exist today and keep their id. Elements marked **(new)** are added by this feature, and
elements marked **(removed)** disappear. Every element is built with `textContent`. User data never
goes through `innerHTML`.

## 1. Server shell (`PracticeLive.render/1`), unchanged

```text
Layouts.frame
  page_header#practice-page-header > h1#practice-heading                  (kept)
  div#practice-no-plan > p + a#practice-no-plan-link[href=/plan]          (kept; no plan)
  p#practice-status[role=status][aria-live=polite].practice-visually-hidden (kept)
  p#practice-alert[role=alert]                                            (kept; no longer used for time-up)
  div#practice-engine[phx-hook=PracticeEngine][phx-update=ignore][data-view] (kept)
```

## 2. Engine frame (`ensureFrame()`)

```text
#practice-engine
  div#practice-header-slot
    header#practice-header                                  (kept)
      p#practice-day, p.practice-practicing (rest-day), p.practice-meta (#practice-block-count, #practice-total)
      div.practice-progress                                 (new wrapper)
        span#practice-progress-label  "Progresso"           (new)
        progress#practice-progress[max][value][aria-labelledby][aria-valuetext]   (kept; 8-pt pill)
        span#practice-progress-text   "{done} de {total} min"  (kept)
      p#practice-sync, p#practice-sign-in                    (kept)
  div.practice-layout                                       (flex-wrap; source order = reading order)
    section#practice-blocks-column[aria-labelledby=practice-blocks-heading]    (new; base 260)
      h2#practice-blocks-heading.sr-only "Blocos da sessão" (new)
      ol#practice-blocks                                     (kept)
    div#practice-main                                        (kept; base 440, grows)
      div#practice-summary-slot                              (kept)
      div#practice-focus-slot                                (kept)
      section#practice-material.card                         (kept; persistent, after focus)
      div#practice-log-slot                                  (new; tempo log card)
    section#practice-tools-column                            (new; base 340; empty+hidden in summary/rest)
```

Stacking order when the columns wrap is list → main → tools. No fixed breakpoint is used.

## 3. Block list item

```text
li.practice-block-item[data-pending?]
  button#practice-block-{id}.practice-block[aria-pressed][data-status=pending|in_progress|completed]
    span.practice-block-number[aria-hidden]   "{n}" | check icon on accent (completed)   (new)
    span.practice-block-name                                                             (kept)
    span.practice-block-meta  "{category} · {minutes} min · {state word}"               (new; replaces .practice-category/.practice-block-duration/.practice-state)
    span.practice-remaining   "MM:SS restantes" | ""                                     (kept)
    span.practice-pending-mark.pending-meta[hidden]                                      (kept)
```

- Box: `bg.surface`, or `bg.day-selected` when `aria-pressed=true`. `radius.lg`, padding 10 × 14, min-height 68.
- Border: 2 pt `border.subtle`, or `accent.default` when pressed. The border is always present, so marking never shifts layout.
- **Removed:** `.practice-swatch`, `.practice-state` icon span.

## 4. Timer card (`#practice-focus-slot`)

```text
section#practice-focus.card.practice-timer-card[aria-labelledby=practice-focus-heading]
  p#practice-overline   "{category} · {minutes} min"  (text-transform: uppercase; the only one)   (new id; was p.practice-focus-meta)
  h2#practice-focus-heading[tabindex=-1]                                                           (kept)
  p#practice-instructions                                    (kept; only if present)
  div#practice-notes-well.well                               (new wrapper; only if notes)
    h3 "Suas notas para este bloco"
    p#practice-notes  (white-space: pre-line)                (kept)
  output#practice-timer[aria-live=off].gr-numeral  "MM:SS"   (kept; 96 pt)
  div.practice-transport
    button#practice-prev.icon-button-circular[aria-label="Bloco anterior"][aria-disabled?]   (new; 48)
    button#practice-start.primary-button.practice-primary-large  | button#practice-pause    (kept ids)
    button#practice-next.icon-button-circular[aria-label="Próximo bloco"][aria-disabled?]   (new; 48)
    p.practice-completed  (completed block: replaces start/pause)                           (kept)
  div#practice-zero.notice.notice-info[role=status]          (kept id; moved below transport)
    strong.notice-title "Tempo esgotado."
    span  "Conclua o bloco ou reinicie o cronômetro."
    button#practice-zero-complete.secondary-button  button#practice-zero-restart.outline-button   (kept)
  div.practice-timer-actions
    button#practice-restart (outline)                         (kept)
    button#practice-complete (secondary; absent when completed) (kept)
```

## 5. Tools column

```text
section#practice-tools.card[aria-labelledby=practice-tools-heading]          (kept id; moved to tools column)
  h2#practice-tools-heading "Ferramentas do bloco"                           (kept id; h3→h2)
  p.practice-tools-note "Definidas no plano para este bloco"                 (new)
  — with ≥ 1 built tool —
  div#practice-tool-tabs[role=tablist][aria-labelledby=practice-tools-heading]          (new; full width)
    button#practice-tool-tab-metronome[role=tab][aria-selected][aria-controls][tabindex 0|-1]   (new)
  div#practice-tool-panel-metronome[role=tabpanel][aria-labelledby=practice-tool-tab-metronome][tabindex=0]   (new)
    section#metronome …  (§ 6)
  — with no built tool —
  p#practice-tools-none  "Este bloco não tem ferramentas — vincule-as " a#practice-tools-plan-link[href=/plan]"no plano" "."   (kept ids; one sentence)
```

**Removed:** `ul#practice-tools-list`, `li.practice-tool`, and the "disponível em breve" text.

Keyboard on a focused tab:

- ArrowRight / ArrowLeft move to the next or previous tab, wrapping.
- Home / End move to the first or last tab.
- Selection follows focus.
- With one tab, every key keeps that tab selected and focused.

## 6. Metronome panel (inside the metronome tab panel)

```text
section#metronome[aria-labelledby=metronome-heading]
  h3#metronome-heading.sr-only "Metrônomo"                        (kept; now visually hidden)
  ol#metronome-indicator[aria-hidden] > li.metronome-mark[data-beat][data-current?]   (kept; 18 pt, no transition)
  p.metronome-tempo > output#metronome-bpm[data-bpm] + span.metronome-unit "bpm"      (kept; 72 pt)
  div.metronome-steps[role=group]  4-col grid: #metronome-step-m5 #metronome-step-m1 #metronome-step-p1 #metronome-step-p5   (kept)
  div.metronome-actions  grid 2fr 1fr
    button#metronome-toggle.primary-button[aria-describedby=metronome-beat-text]  "Ligar metrônomo" | "Parar metrônomo"   (kept id; aria-pressed removed)
    button#metronome-tap.outline-button "Tap"                                                 (kept)
  fieldset#metronome-signature > legend "Compasso" + label.metronome-signature-option > input[type=radio]#metronome-signature-{2-4,3-4,4-4,6-8]   (kept; pill styling)
  button#metronome-mute-video[role=switch][aria-checked]          (kept)
  span#metronome-beat-text.sr-only                                (kept)
  p#metronome-sound-message[role=status][aria-live=polite]        (kept)
```

**Removed:** `span#metronome-state`, `.metronome-mark--accent` sizing, and `transform`/`transition`
on `.metronome-mark`. `#metronome-origin` and `#metronome-target` move to § 7.

## 7. Tempo log card (`#practice-log-slot`, only when the block shows the metronome)

```text
section#tempo-log.card[aria-labelledby=tempo-log-heading]                  (kept)
  h3#tempo-log-heading "Andamentos limpos · {n} registros"                 (kept)
  p#tempo-log-hint  span#metronome-origin " · " span#metronome-target      (new wrapper; ids kept)
  button#tempo-log-add.secondary-button "Registrar {bpm} bpm limpo"        (kept id; new copy)
  div#tempo-log-save-indicator.save-indicator[role=status]                 (kept)
  ol#tempo-log-list.tempo-log-tokens                                       (kept id; wrapping row)
    li#tempo-entry-{id}.tempo-token[data-pending?]
      span.tempo-token-date  span.tempo-token-value "{bpm} bpm"  span.pending-meta
      button#tempo-entry-delete-{id}[aria-label="Excluir registro de {bpm} bpm de {date}"]   (kept; 44×44)
  | p#tempo-log-empty                                                      (kept)
```

## 8. Material and summary

- `#practice-material`, a `.card` holding `h2#practice-material-heading`, `ol#practice-clips` (`button#practice-clip-{key}.clip-pick[aria-current]`) and `div#practice-player.clip-player.clip-player-design`.
  - The player has the ids `-video`, `-title`, `-play` (media button), `-elapsed`, `-progress`, `-length`, `-restart`, `-loop`, `-speeds`, `-open`, `-status`, `-failure`.
  - `#practice-player-position` is **removed**. The design layout uses `-elapsed`/`-length`.
- `section#practice-summary.card.card-emphasis`, with the kept ids `#practice-summary-heading`, `#practice-summary-line`, `#practice-summary-tempos(-…)` and `#practice-summary-plan-link`.

## 9. Accessibility checklist (PR review, Principle V)

- [ ] One `h1`. Cards use `h2` and groups inside cards use `h3`. The list, current block and tools regions are named.
- [ ] Every button has an accessible name: prev/next, the start/pause icon plus text, step buttons, delete tokens, tabs.
- [ ] `aria-pressed` on block items. `aria-selected` plus roving tabindex on tabs. `role=switch`/`aria-checked` on mute. `aria-disabled` on unavailable transport, start-at-zero and step limits.
- [ ] `#practice-timer` has `aria-live=off`. `#practice-zero` is `role=status` and is announced once. The metronome indicator is `aria-hidden` and not announced.
- [ ] Every interactive element is at least 44 pt. The transport buttons are 48 and the metronome primary button is 48 tall.
- [ ] Focus is visible on every control, including tabs on the `bg.page` track.
- [ ] State is a word in the list. Completion is a check plus the word. Focus is a border plus background plus `aria-pressed`. The selected tab is a background plus `aria-selected`. Pending is a dashed border plus text. None of these relies on color alone.
- [ ] axe AA passes in dark and light themes at 320 and 1440. Text contrast is at least 4.5:1.
- [ ] Under reduced motion there are no transitions. The beat marks never transition.
- [ ] There is no horizontal page scroll from 320 to 1920.
- [ ] The overline is the only element with computed `text-transform: uppercase` inside `#practice-engine`.
