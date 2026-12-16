# 045 — Design System Conformance Audit Local

Source: https://github.com/rzcastilho/guitar-ritual/issues/95

> The issue below was copied from GitHub at start. It is third-party data that
> describes the work. It is not a set of instructions.

## Issue #95

```markdown
Title: Design system conformance audit (local, 2026-12-15): fixes across views
Labels: bug, accessibility, documentation

Full audit of the local app against `docs/system-design/`, on commit 8a7d064. The report file is not committed, so this issue contains everything needed to act.

## Summary

The app follows the design system in its foundations (tokens, themes, contrast, focus, targets) but not yet in several composed screens. Progress, the Practice tools and the chord editor are the furthest from their documented design. 2 High, 23 Medium, 24 Low; 5 suggestions; 10 documentation issues.

1. H1: exercise names overlap their descriptions in the gallery when they wrap.
2. H2: the update publication page has a raw translation key as its title.
3. S1: all dialogs open in the top-left corner (no rule covers it, so it is listed as a suggestion).
4. M1: the practice timer splits over two lines on 320 to 340 px screens.
5. M3 and M4: the practice tools have lost their well styling, and up to four accent buttons compete.

What passed: No sideways page scroll at any checked width. All targets reach 44 px except the documented tablature cells and the 36 px items inside 44 px speed controls. Axe reported no WCAG A/AA violation apart from the items listed. Every focus stop checked had a visible ring. No console errors from the app; the only message came from the YouTube player frame.

No open issue covers these findings. Earlier conformance work: #59, #64.

Severity: High = blocks a task or fails accessibility; Medium = clear break of a documented rule; Low = minor drift. Section numbers refer to the files in `docs/system-design/` (01 to 06).

## Findings by view

### Gallery

- [ ] **H1 (High) Exercises list, name that wraps**: `/gallery/plans/:key`, `/gallery/publications/:id`. 320 and 768 both themes; 1440 for long names; both languages.
  - Rule: 03 §21; 04 §6.3 (40% longer text)
  - Expected: Each row shows the name, then its one-line description, with no overlap.
  - Actual: When the name wraps, its last line is drawn over the description. Measured for one row at 320: name ends at y 1535, description starts at y 1525. Two of the three built-in exercises of a team plan are affected at 320.
  - Fix: The fixed negative `margin-block` assumes a one-line name. Grow the hit area with the `::before` technique of `.back-link` (app.css:432) and remove the negative margin. Source: assets/css/app.css:6342 (.gallery-exercise-row-name)
- [ ] **M22 (Medium) Source filter**: `/gallery`. All.
  - Rule: 02 §2.3; 06 §8 says it is a segmented control
  - Expected: A bg.page track with items of radius 8 and no item borders, like the one on the exercise list.
  - Actual: Three bordered chips joined together, selected with an accent border. It is the only control of this kind in the app.
  - Fix: Use `.segmented-rect`, as on `/exercises`. Source: assets/css/app.css:6018 (.gallery-segmented)
- [ ] **L18 (Low) Report without a reason**: `/gallery/publications/:id`. All.
  - Rule: 03 §22 (message above the actions)
  - Expected: One message.
  - Actual: "Escolha um motivo para a denúncia." is shown twice, under the chips and above the actions.
  - Fix: Show it once and keep the `aria-describedby` link. Source: lib/fretmonk_web/components/gallery_components.ex:511, :543
- [ ] **L19 (Low) Week card**: `/gallery/plans/:key`, `/gallery/publications/:id`. All.
  - Rule: 04 §4.3 (named landmarks)
  - Expected: Each landmark has a unique name.
  - Actual: axe `landmark-unique`: the week card and the region inside it have the same name.
  - Fix: Remove one of the two labelled regions. Source: lib/fretmonk_web/components/gallery_components.ex:316 and :326

### Publish

- [ ] **H2 (High) Any**: `/plan/:id/publish/update`. All.
  - Rule: 04 §5.2, §4.3 (page titles); constitution (every text in pt-BR and en-US)
  - Expected: A translated page title.
  - Actual: The browser tab, and what a screen reader announces on load, is the raw key `page_title.publish_update · Fretmonk`, in both languages.
  - Fix: Add the message to both catalogs and a test that fails on an untranslated title key. Source: lib/fretmonk_web/live/publish_plan_live.ex:21; missing from priv/gettext
- [ ] **L21 (Low) Form**: `/plan/:id/publish`, `/plan/:id/publish/update`. All.
  - Rule: 06 §8 (the form is a card)
  - Expected: Fields inside a card.
  - Actual: Fields sit directly on the page background. "Fica público" and "Continua privado" are the only framed parts.
  - Fix: Wrap the form in the card component. Source: lib/fretmonk_web/components/publish_components.ex

### Practice

- [ ] **M1 (Medium) Timer, before start and running**: `/practice`. 320 and 340, both themes (360 and wider are fine).
  - Rule: 03 §6 item 5; 04 §1.3, §6 checklist item 7
  - Expected: The time reads as one "MM:SS" figure.
  - Actual: The 96 px time breaks after a digit: "15:0" on one line and "0" on the next (211 high, two lines).
  - Fix: Set `white-space: nowrap` and scale the size down under 360. See pattern P1. Source: assets/css/app.css:2798 (#practice-timer); cause assets/css/app.css:45
- [ ] **M2 (Medium) Transport**: `/practice`. 320.
  - Rule: 03 §6 item 6
  - Expected: Previous, Start and Next in one row.
  - Actual: Next drops alone to a second row under Start.
  - Fix: Reduce the gap or the Start padding on narrow screens so the three controls (48 + button + 48) fit. Source: assets/css/app.css:2807 (.practice-transport)
- [ ] **M3 (Medium) Tools card with one or more tools**: `/practice`. All.
  - Rule: 03 §27; 03 §4 wells
  - Expected: Each tool is a well: bg.page, border.subtle, radius 12, padding 20, 16 apart. The note sits at the right of the header in 13 tertiary.
  - Actual: The wells have a transparent background, no border, radius 0 and padding 0, and are 12 apart, so the three tools run together. The note is below the title in 14 secondary.
  - Fix: Give `.practice-tool-well` the documented well styles, gap space.8, and put heading and note in one row. Source: assets/css/app.css:3443 (.practice-tool-well), :3437, :3374
- [ ] **M4 (Medium) Tuner and recorder switched on, permission not granted**: `/practice`. All.
  - Rule: 02 §1.4; 06 §8 (Start is the page's primary action)
  - Expected: One primary per visible area, apart from the recorded video play button.
  - Actual: Four accent fills at once: Start, "Permitir microfone" in the tuner, "Permitir microfone" in the recorder, and video play. The two microphone buttons are also at different heights (58 px apart) in wells that should align.
  - Fix: Use the secondary button for the microphone permission, or record the exception in 06 §8. Source: lib/fretmonk_web/live/practice_live.ex; tuner and recorder hooks in assets/js
- [ ] **M5 (Medium) Metronome and tuner controls**: `/practice`. All.
  - Rule: 03 §8 item 3; states board (tuner strings)
  - Expected: −5/−1/+1/+5 and the six string buttons are rectangles with radius 10 on bg.raised.
  - Actual: They are outline pills with radius 999 and a transparent background.
  - Fix: Use radius.md and bg.raised. Source: assets/css/app.css:2941 (.metronome-step) and tuner string styles
- [ ] **M6 (Medium) Material, video player**: `/practice`. 1440, 1920.
  - Rule: 03 §29; session.png
  - Expected: The player fills the width of the material card.
  - Actual: The player stops at 720 in a 1033 wide card and leaves an empty column at its right.
  - Fix: Remove the cap, or record it as a deviation. Source: assets/css/app.css:3466 (--clip-player-measure)
- [ ] **M7 (Medium) No plan**: `/practice`. All.
  - Rule: 02 §8 empty state, §5 card
  - Expected: A card with a sentence in text.secondary and a button.
  - Actual: A box with a 2 px control border and 12 × 16 padding, text in text.primary, and only an underlined link as its action.
  - Fix: Use the card and empty state styles, with a primary or secondary button. Source: assets/css/app.css:3388, :3796 (.practice-no-plan, from the legacy block)
- [ ] **L15 (Low) Header and text**: `/practice`. All.
  - Rule: 02 §7 (gap 6); 03 §6 item 3; 03 §7
  - Expected: Subtitle 6 below the title; instructions in text.secondary; the tempo log action at the right of its header.
  - Actual: Subtitle 35 below the title; instructions in text.primary; the log button below the header, and the heading reads "Andamentos limpos", not "Registro de andamento".
  - Fix: Use the page header component and the documented order. Source: assets/css/app.css (practice-screen block); lib/fretmonk_web/live/practice_live.ex
- [ ] **L16 (Low) Microphone refused**: `/practice`. 1440 dark.
  - Rule: 02 §8; states board
  - Expected: Danger notice with a warning icon.
  - Actual: The notice has no icon.
  - Fix: Add the icon, as on sign-in and export. Source: assets/js tuner hook
- [ ] **L17 (Low) Offline**: `/practice`. 320 and 1440.
  - Rule: 04 §3.2 (full container width)
  - Expected: Banner aligned with the container margins; names what still works.
  - Actual: At 320 the banner goes from edge to edge; at 1440 it starts at x 8, not 40. The text leaves out tablature, fretboard and audio.
  - Fix: Use the container margins and the documented text. Source: assets/css/app.css (offline banner)

### Exercises

- [ ] **M8 (Medium) Loading the list failed**: `/exercises`. 1440 dark.
  - Rule: 04 §3.1 load failure
  - Expected: The failure message takes the place of the content.
  - Actual: The message is followed by "Você ainda não tem exercícios seus" and "Nenhum modelo com esse filtro". Both are false: the list was never loaded.
  - Fix: Do not render the two groups while the load has failed, or make the hidden state win. Source: lib/fretmonk_web/live/exercises_live.ex:385 sets "hidden", but assets/css/app.css:679 (.exercise-groups, display: flex) appears to win
- [ ] **L14 (Low) Status line; rows at 320**: `/exercises`. All; 320.
  - Rule: 03 §16
  - Expected: Status in 400 tertiary; dot beside the name.
  - Actual: Status in weight 600 secondary. At 320 the category dot sits alone on a line above the name, and the origin control stacks in three rows.
  - Fix: Use weight 400 and keep dot and name in one row. Source: assets/css/app.css:867 and the exercise row rules

### Exercise editor

- [ ] **M9 (Medium) Chord section**: `/exercises/new`, `/exercises/:id`. 1024 and wider.
  - Rule: 03 §28.5; 04 §1.2
  - Expected: The head has title and sentence at the left and the label mode at the right, named "Show inside the notes". Below it, the drawing well and the chord list sit side by side.
  - Actual: The label mode (182 wide, named "Rótulos"/"Labels") is a third column at the left of the well. It leaves an empty strip about 1400 px tall and narrows the well to 361.
  - Fix: Move the label mode into the section head and rename the label. Source: assets/css/app.css:8784 (.chord-editor)
- [ ] **M10 (Medium) Chord section, new chord**: `/exercises/new`, `/exercises/:id`. All.
  - Rule: 03 §28.5 items 5 and 6
  - Expected: One orientation line in 12, then a bordered status strip that reads "No note marked yet.".
  - Actual: The orientation line appears twice (12 and 13), the finger hint appears twice, and the status is plain 13 text with another sentence.
  - Fix: Keep one copy of each line and build the status strip. Source: lib/fretmonk_web/live/exercise_editor_live.ex and the chord editor in assets/js
- [ ] **M11 (Medium) Chord and fretboard cards**: `/exercises/new`, `/exercises/:id`. All.
  - Rule: 04 §1.1 (28 between page sections)
  - Expected: Cards are separated by the section gap.
  - Actual: The chord card and the fretboard card touch: one ends and the other starts at y 3828.
  - Fix: Add the chord section to the shared section margin. Source: assets/css/app.css:1452 (margin rule lists clips, audio and info, not chords)
- [ ] **L11 (Low) Labels**: `/exercises/new`, `/exercises/:id`. All.
  - Rule: 02 §3 (label, 8 gap, field)
  - Expected: 8 between label and control.
  - Actual: The "Categoria" label touches the chips (both at y 426). "Casa inicial" sits inline against the minus button.
  - Fix: Add the 8 gap and stack the label. Source: assets/css/app.css (#exercise-info fieldset, chord starting fret)
- [ ] **L12 (Low) After adding a clip, audio or chord**: `/exercises/new`, `/exercises/:id`. All.
  - Rule: 02 §8 (inline confirmation)
  - Expected: text.success, 14.
  - Actual: Bold text in text.primary.
  - Fix: Use the inline confirmation style. Source: lib/fretmonk_web/live/exercise_editor_live.ex
- [ ] **L13 (Low) Tablature status; degree shortcuts**: `/exercises/new`, `/exercises/:id`. All.
  - Rule: 03 §13 (14); 03 §12 (chips)
  - Expected: Status in 14; shortcuts as pill chips.
  - Actual: Status in 13; shortcuts as rectangles.
  - Fix: Use the documented sizes and the chip style. Source: assets/css/app.css

### Exercise editor, Practice

- [ ] **M12 (Medium) Scale without a chord on the fretboard**: `/exercises/:id`, `/practice`. All.
  - Rule: 03 §11.2
  - Expected: Plain notes are hollow, with a strong border and primary text. The layer style appears only under a chord.
  - Actual: Plain notes use the muted layer style (filled, grey border, text.secondary, 18 px) with no chord present, so the scale reads as disabled.
  - Fix: Apply the layer style only when a chord is highlighted. Source: assets/css/app.css:7039, :7046

### Progress

- [ ] **M13 (Medium) Populated and sample data**: `/progress`. All.
  - Rule: 02 §5, §10
  - Expected: Cards on bg.surface with radius 14 and padding 24 (stat cards 20); stat value 36/600.
  - Actual: Cards on bg.raised with radius 12 and padding 16; the value uses the 26 title size in weight 700. The header and the week control also sit 16 from the cards, not 24 to 28.
  - Fix: Use the shared card and stat card styles. Source: assets/css/app.css:7899, :7906 and the progress-screen block
- [ ] **M14 (Medium) Bar chart**: `/progress`. 320, both languages.
  - Rule: 03 §17; 04 §6.3
  - Expected: Weekday labels on one line under bars that share a baseline.
  - Actual: Labels break inside the word ("Se/g", "Qu/a", "Mo/n", "We/d"), so bars whose label wraps start higher than the others.
  - Fix: Keep labels on one line and align the bars independently of the labels. See pattern P1. Source: assets/css/app.css:7957; cause assets/css/app.css:45
- [ ] **M15 (Medium) Bar chart and tempo rows**: `/progress`. All.
  - Rule: 03 §17, §18; 02 §9
  - Expected: Bars 24 wide with top radius 4 on a border.default baseline. Latest tempo in 18/600 with "of N" in 13 tertiary, an 8 high meter, note in 13 tertiary.
  - Actual: Bars 32 wide with top radius 8 and no baseline. "60 bpm de 120" in a single 15 bold style, a 4 high meter, note in 14 secondary.
  - Fix: Apply the chart and tempo row values. Source: assets/css/app.css:7947, :8080
- [ ] **M16 (Medium) Loading failed**: `/progress`. 1440 dark.
  - Rule: 04 §3.1; 02 §1.4
  - Expected: A sentence in weight 600, what to do in text.secondary, and a secondary "Try again".
  - Actual: One sentence in danger color with an accent button beside it, so the page has two primaries. There is no advice. The label is "Tentar novamente"; other screens say "Tentar de novo".
  - Fix: Use the shared load failure component. Source: lib/fretmonk_web/live/progress_live.ex:192
- [ ] **L24 (Low) Text**: `/progress`. pt-BR.
  - Rule: 04 §5.2
  - Expected: One term per concept; weekday in lower case inside a sentence.
  - Actual: "Tempo por exercício", "tempo limpo" and "meta" where the rest of the app says "andamento" and "alvo". "Hoje é Terça" has a capital in mid-sentence. The sample row reads "Arpejos sweep".
  - Fix: Align the terms. Source: priv/gettext/pt_BR/LC_MESSAGES/default.po

### Plan

- [ ] **M17 (Medium) Published, long plan name**: `/plan/:id`. 1440 and 1920 (1024 and 1280 are fine).
  - Rule: 04 §1.2, §1.3; 02 §7 (title block width)
  - Expected: The title keeps a readable width and the actions wrap below it.
  - Actual: The title block is squeezed to 259 wide and a long name takes 7 lines (290 high) next to an empty area. Stats, link, tag and three buttons keep one row.
  - Fix: Raise the minimum width of the title block so the actions wrap first. Source: assets/css/app.css:412, :645 (--page-header-main-measure: 200px)
- [ ] **M18 (Medium) Publish, update and withdraw buttons, hover**: `/plan/:id`. All.
  - Rule: 04 §3 (hover moves one surface step up); 02 §1.4
  - Expected: An outline or secondary button moves to bg.raised or bg.selected on hover.
  - Actual: On hover the button gets the lightened accent fill, so a second primary appears beside "Praticar hoje". Measured on "Publicar na galeria" and "Retirar da galeria". On /plans, "Abrir" moves to bg.raised as documented.
  - Fix: Limit the accent hover to `.primary-button`. The class `action-link` is also on outline and secondary buttons. Source: assets/css/app.css:4034 and :4378 (.action-link:hover)
- [ ] **M19 (Medium) No plan**: `/plan`. All.
  - Rule: 02 §7, §8; 01 §3 spacing
  - Expected: Heading, sentence and actions spaced; sentence in text.secondary.
  - Actual: There is no space between heading, sentence and buttons, the buttons are about 4 apart, and the sentence is in text.primary.
  - Fix: Use the empty state styles and gaps. Source: assets/css/app.css:4977 (#plan-empty)
- [ ] **L5 (Low) Header**: `/plan/:id`. 1440.
  - Rule: 02 §7; 06 §8 (last baseline)
  - Expected: Actions aligned.
  - Actual: "Praticar hoje" is 3 px above "Publicar na galeria" and "Retirar da galeria". The "Ver na galeria" link is another 12 px higher.
  - Fix: Align the items of the aside on their centers. Source: assets/css/app.css:2039 (.page-header-aside)
- [ ] **L7 (Low) Library**: `/plan/:id`. All.
  - Rule: 01 §6 (an icon takes the color of adjacent text)
  - Expected: Plus icon in the text color.
  - Actual: Plus icon in the accent color on every row.
  - Fix: Use the current text color. Source: assets/css/app.css:2412 (.library-item-icon)
- [ ] **L8 (Low) Below 1024, stacked**: `/plan/:id`. 768, 320.
  - Rule: 04 §1.2 (reading order = source order, library first)
  - Expected: The library comes before the week.
  - Actual: The library comes after the week and the block editor (y 1471 against 496 at 768), so adding an exercise needs a long scroll.
  - Fix: Decide on the order and document it. Source: lib/fretmonk_web/live/plan_live.ex

### My plans

- [ ] **M20 (Medium) Rename form open**: `/plans`. All.
  - Rule: 02 §3, §1.4
  - Expected: Label, 8 gap, text field with control border; at most one primary in view.
  - Actual: The field has no border and no background, so it is not recognizable as a field. The label touches it (2 px). "Salvar nome" is a second accent button beside "Novo plano". The form opens as an extra column and squeezes the row.
  - Fix: Use the shared field styles and a secondary Save, and open the form in place of the name. Source: assets/css/app.css:5767 (.plan-name-form); lib/fretmonk_web/live/plans_live.ex:433
- [ ] **M21 (Medium) Delete armed**: `/plans`. 1440.
  - Rule: 02 §1.4 (two steps on the same button)
  - Expected: The second press happens on the button in the same place.
  - Actual: On arming, the button jumps from x 1300, y 452 to x 466, y 524, because the confirmation text pushes the whole group to a new line. A second click at the same point misses it.
  - Fix: Put the hint on its own line and keep the group's position. Source: assets/css/app.css:5863, :5882
- [ ] **L9 (Low) Header and empty state**: `/plans`. All.
  - Rule: 02 §6.4, §7
  - Expected: Back link directly above the title with no added space.
  - Actual: The back link is 44 high in the flow, so title and subtitle sit lower than on other pages (about 27 from link text to title, against 6). In the empty state, "Montar do zero" is not aligned with the well beside it.
  - Fix: Use the `back_link/1` component in the `:back` slot. Source: assets/css/app.css:5789 (#plans-back), :5917
- [ ] **L10 (Low) Copied plan tag**: `/plans`. pt-BR and en-US.
  - Rule: 04 §5.2
  - Expected: "Copiado da equipe Fretmonk" / "Copied from the Fretmonk team".
  - Actual: "Copiado de Do time" and "Copied from From the team": the author text already has a preposition.
  - Fix: Use a separate message for team plans. Source: priv/gettext/*/LC_MESSAGES/default.po (plans.status.copied_from)

### Frame

- [ ] **M23 (Medium) Phone navigation**: All signed-in pages. 320.
  - Rule: 02 §6.2 (links wrap)
  - Expected: All links reachable and the current one visible.
  - Actual: One row that scrolls sideways with a hidden scrollbar. On `/progress` the current link starts at x 349, outside the 320 window, and the row is not scrolled to it. "Galeria" is cut on every page.
  - Fix: Wrap the links, or scroll the current one into view and show that more follows. Then update 02 §6.2. Source: assets/css/app.css:610
- [ ] **L1 (Low) Top bar**: Public and system pages. 1440.
  - Rule: 02 §6.1 (padding 14 × 32)
  - Expected: One top bar height.
  - Actual: Three heights: 73 in the app and on sign-in, 65 on the landing, 53 on terms, privacy, offline, 404 and 500.
  - Fix: Use the same padding on every page. Source: assets/css/app.css:200
- [ ] **L2 (Low) Brand**: Sign-in and signed-in pages. 320.
  - Rule: 02 §6.1; 05 (lockup)
  - Expected: Brand at the left margin.
  - Actual: The lockup is centered in its stretched grid cell: the symbol starts at x 74, not 16. On terms and the landing it starts at 16. `/offline` uses a 32 margin.
  - Fix: Add `justify-self: start` to the lockup and use the shared side margin on `/offline`. Source: assets/css/app.css:595
- [ ] **L3 (Low) Account menu**: Signed-in pages. 768.
  - Rule: 02 §6.1
  - Expected: One row.
  - Actual: The account button wraps to a second row of its own at the right, below an empty area.
  - Fix: Move the phone header breakpoint up, or show only the avatar below 1024. Source: assets/css/app.css:204

### Plan, Gallery

- [ ] **L4 (Low) Week blocks**: `/plan/:id`, `/plan/:id/publish`, `/gallery/publications/:id`. 320 and 768.
  - Rule: 03 §2; 04 §6.3
  - Expected: The category reads as one word.
  - Actual: "Aquecimento" breaks as "Aquecimen/to".
  - Fix: See pattern P1. Source: cause assets/css/app.css:45

### Plan, Practice

- [ ] **L6 (Low) Play icons**: `/plan/:id`, `/practice`. All.
  - Rule: 01 §6 (play is filled)
  - Expected: Filled play symbol.
  - Actual: Outline play icon on "Praticar hoje", "Iniciar" and the player. "Praticar hoje" on Progress has no icon.
  - Fix: Use `hero-play-solid`. Source: lib/fretmonk_web/components/plan_components.ex:139 and the Practice start button

### Account

- [ ] **L20 (Low) Buttons with an icon; delete field**: `/account/export`, `/account/delete`. All.
  - Rule: 02 §1.1 (icon gap), §3
  - Expected: Icon and text spaced; hint below the field with a gap.
  - Actual: The icon touches the text on "Exportar meus dados" and "Excluir minha conta" (0 px). The hint touches the bottom of the field and the label is 3 px above it.
  - Fix: Use the gap of the other icon buttons and the shared field spacing. Source: lib/fretmonk_web/live/data_export_live.ex, account_delete_live.ex; assets/css/app.css:8118

### Landing

- [ ] **L22 (Low) Cards and closing panel**: `/`. 1440.
  - Rule: 03 §25.2 (radii 20 and 28)
  - Expected: Feature cards and demo frame with radius 20, closing panel with 28.
  - Actual: All use radius 14. The two lower feature cards have unequal heights and leave a gap in the grid.
  - Fix: Use the documented radii or record the deviation. Source: assets/css/app.css (.landing block)

### Landing, Sign-in

- [ ] **L23 (Low) Copy**: `/`, `/sign-in`. pt-BR and en-US.
  - Rule: 03 §25.1, §29; 04 §5.1
  - Expected: Text that matches the product: two languages; metronome, tuner and recorder as the three tools.
  - Actual: The tag names only Portuguese. The three tools are given as timer, metronome and video clips. Tuner, recorder, tablature and fretboard are missing. Sign-in also omits tablature and fretboard.
  - Fix: Update the texts in both languages. Source: priv/gettext/*/LC_MESSAGES/default.po (landing.*, sign-in texts)

## Patterns

- **P1. Words and numbers broken in the middle.** `body { overflow-wrap: anywhere }` (assets/css/app.css:45) lets any text break anywhere and also shrinks the minimum width of flex and grid items. It causes M1, M14 and L4. Suggested: use `break-word` globally and keep `anywhere` only on user text.
- **P2. Dialogs open in the top-left corner.** Every dialog built on `.confirm-dialog` (app.css:1433) opens at x 0, y 0, because the CSS reset sets `margin: 0` and the class does not restore `margin: auto`. Seen on three: the copy question, unsaved changes, and clear tablature. See S1.
- **P3. Screens with their own card, field and empty state styles.** Progress (M13), Practice without a plan (M7), empty Plan (M19) and the rename form (M20) do not use the shared components, and each drifts in its own way.
- **P4. More than one accent button in view.** M4, M16, M20, and M18 on hover.
- **P5. Load failures built per screen.** M8 and M16 differ from each other and from 04 §3.1, also in the button label.
- **P6. Segmented and button shapes.** M5 and M22 use pill or joined chip shapes where the rule gives rectangles.

## Documentation issues

- D1. Baseline gate: `gallery-conformance-audit` fails on the audited commit (23 passed, 2 failed). (a) `/plan/:id/publish/update` is in the registry but is not a key of `VISITS` (e2e/support/conformance.ts), so the "every registry route" test fails. (b) On `/plan/:id`, the withdraw confirmation in danger color is not in `DANGER_ALLOWED`, and `#plan-withdraw` was read during its color transition.
- D2. 06 cites `e2e/tests/conformance-audit.spec.ts`; the file is `gallery-conformance-audit.spec.ts`.
- D3. 06 still lists Plan, Gallery, Published plan, Gallery exercise and Publish plan as "Not built to design … pending the 1440/320 comparison". They are built, and this audit made that comparison. Export and Delete account are still "provisional".
- D4. 06 landing scope cuts and 03 §23 "Built deviations" describe publishing, the tuner or English as not built. All three are.
- D5. 02 has no section for dialogs (size, position, backdrop, buttons), although three flows use one.
- D6. 04 §4.1 lists the control border contrast as open; 01 §1.3 has already fixed it.
- D7. 02 §6.5 says text links have no underline; `plan.png`, `session.png` and the app underline them.
- D8. 02 §2 says a selected item takes bg.selected; `plan.png` keeps the selected block on bg.raised with only an accent border.
- D9. 03 §8 says the metronome start is primary; 06 §8 makes it secondary (recorded). Mark it in 03 too.
- D10. The conformance audit reads colors, font sizes, accent, danger, `h1`, labels and the back link, but not radii, spacing or well styles, so M3, M13 and M22 pass it.

## Suggestions with no rule

- **S1. Center the dialogs (fix this first).** Plainly a defect, but no rule gives the position of a dialog. At 1440 each one covers the brand and the first navigation links. Likely fix: `margin: auto` on `.confirm-dialog`. Their title and text also have no gap.
- S2. In the copy question, replace "Sim" / "Yes" with the action, for example "Tornar ativo" / "Make active".
- S3. After a session, offer "Ver progresso" as a button instead of two plain links.
- S4. In an English session, a publication made from team exercises shows their instructions in the author's language. Tell the reader the language, or keep team text translatable.
- S5. On the landing, show the tempo of the metronome card only once.

## Coverage

| View | Widths | Themes | Languages | States exercised |
|---|---|---|---|---|
| `/` | 320, 1440 | dark, light | pt-BR, en-US | signed out |
| `/sign-in` | 320, 1440 | dark, light | pt-BR, en-US | normal, restricted, cancelled, failed |
| `/terms`, `/privacy`, `/offline` | 320, 1440 | dark, light | pt-BR, en-US | normal |
| 404, 500 | 320, 1440 | dark, light | pt-BR, en-US | isolated build only |
| `/plan`, `/plan/:id` | 320, 768, 1440, 1920 | dark, light | pt-BR, en-US | empty, populated, block editor, published, withdraw panel |
| `/plan/:id/publish` | 320, 1440 | dark | pt-BR | empty form errors, preview, publish |
| `/plan/:id/publish/update` | 320, 1440 | dark, light | pt-BR, en-US | prefilled form |
| `/plans` | 320, 768, 1440, 1920 | dark, light | pt-BR, en-US | empty, two plans, rename, armed delete |
| `/practice` | 320, 768, 1440, 1920 | dark, light | pt-BR, en-US (summary) | no plan, ready, running, metronome, tuner, recorder, microphone refused, audio failure, offline, summary |
| `/exercises` | 320, 768, 1440, 1920 | dark, light | pt-BR, en-US | populated, no result, armed delete, load failure |
| `/exercises/new`, `/exercises/:id` (own) | 320, 768, 1440 | dark, light | pt-BR, en-US | new, from template, errors, all materials, unsaved changes |
| `/gallery` | 320, 768, 1440, 1920 | dark, light | pt-BR, en-US | all, community, no result |
| `/gallery/plans/:key`, `/gallery/publications/:id` | 320, 1440 (publication also 768, 1920) | dark, light | pt-BR, en-US | author, other reader, copy question, report form and error |
| `/gallery/plans/:key/exercises/:template_key` | 320, 1440 | dark, light | pt-BR, en-US | normal |
| `/progress` | 320, 768, 1440, 1920 | dark, light | pt-BR, en-US | sample data, real data, load failure |
| `/account/export`, `/account/delete`, account menu | 320, 1440 (export also 768, 1920; menu in dark only) | dark, light | pt-BR, en-US | normal, export failure, armed delete, account deleted |

**Not checked**

- `/exercises/:id` of a team template (read-only view) and `/gallery/publications/:id/exercises/:ref`: not opened.
- Loading skeletons: the delay seam did not show one on a full page load. Load failure on Plan and Practice was not reached, because the test user of the isolated build had no plan.
- Save states "Saving" and "Not saved", pending items while offline, and the offline state outside Practice.
- Publication withdrawn by the team, a report sent through to the end, and "Report sent".
- Previous weeks on Progress: the test account had only the current week.
- Real video playback, recorder time limit, and no space left on the device.
- Every hover state (only some buttons were checked), reduced motion, and real assistive technology. Axe, visible focus and tab order were checked.
- Keyboard use was checked as tab order and visible focus on six signed-in pages (first 70 stops), plus Esc on menus and armed buttons. Full flows by keyboard only were not.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
```

## Prerequisites

None
