# Research: Design System Conformance Fixes (Local Audit, 2026-12-15)

**Feature**: `045-design-system-conformance-audit-local` · **Issue**: #95 · **Date**: 2026-12-16

The Technical Context had no open unknowns. The stack is fixed by the
constitution, and `spec.md` § Clarifications settles every product choice. This phase therefore did
two things:

1. Recorded the **code facts** behind each audit finding. These come from read-only sweeps of
   `assets/css/app.css`, `lib/fretmonk_web/`, `assets/js/`, `e2e/support/`, the catalogs and
   `docs/system-design/` on commit `db14788`.
2. Chose **one technical approach per finding** (R-01 to R-34), each with the alternative it
   rejected.

Line numbers are approximate. The implementation must re-locate each rule by selector.

## Code facts

### Shared stylesheet and frame

- **Word breaking.** `body { overflow-wrap: anywhere }` is at `app.css:42`, inside the
  `@tokens-only begin base` block. User-entered text is marked only by the bare attribute
  `data-user-data`.
  - 36 occurrences, all in `lib/`: account menu, publish, exercise, gallery and plan components,
    and `plans_live.ex`.
  - Text the TypeScript renderers build is not marked, for example plan block names and exercise
    names in practice.
- **Dialogs.** `.confirm-dialog` (`app.css:1433`) has no `margin: auto`, no `::backdrop` rule, and
  no title or text class. It is rendered by `ExerciseComponents.confirm_dialog/1`
  (`exercise_components.ex:~760`), which writes a bare `h2#{id}-title` and `p#{id}-body`.
  - Users of `confirm_dialog/1`:
    - `tablature-signature-dialog`, `tablature-tuning-dialog`, `tablature-clear-dialog`
    - `unsaved-changes-dialog`, `stale-exercise-dialog`
    - `plan-leave-dialog`
    - `gallery-copy-again`, `gallery-copy-question`
  - `fretboard-start-dialog` is built in `assets/js/fretboard/view.ts:491` instead.
  - `assets/js/dialog.ts` uses `showModal()`.
  - No backdrop color token exists.
- **Top bars.** There are three markups:
  - App and public pages: `.top-bar > .fm-container.top-bar-inner`, with `padding-block: space-7`
    (`app.css:204`).
  - Landing: `.landing-top-bar-inner`, with `padding-block: space-5` (`app.css:~5002`).
  - Errors: 404/500 in `error_html/*.heex` reuse `.top-bar-inner`, but their row holds no
    44 px control, so the bar is 53 px high.
  - `/offline` (`page_html/offline.html.heex`) has no `.fm-container`. Its styles come from the
    inline `offline.css`.
- **Phone header.** `@media (max-width: 639.98px)` at `app.css:~583` turns `.top-bar-inner` into a
  grid with areas `"brand account" / "nav nav"`.
  - The nav list is `nowrap; overflow-x: auto; scrollbar-width: none`.
  - The brand lockup stretches across its grid cell, so it renders centered (L2).
  - From 640 px up, the bar is a wrapping flex row. At 768 px the account trigger drops alone onto
    a second line (L3).
- **Page header.** `.page-header-main` is `flex: 1 1 var(--page-header-main-measure)`, with
  `--page-header-main-measure: 200px` (`app.css:645`). `.page-header` aligns its children on their
  `last baseline`, and so does `.page-header-aside` (`app.css:2039`), which causes L5.
- **Back link.** `.back-link::before` widens the hit area by `space-7` above and below without
  taking up layout space (`app.css:434`). `ShellComponents.page_header/1` has a `:back` slot, and
  `back_link/1` exists.
- **Accent hover.** `.action-link:hover` paints the accent at `app.css:4034` and again at `:4378`.
  `action-link` also appears on non-primary buttons, for example
  `gallery_components.ex:212` (`secondary-button action-link`) and the plan header buttons (M18).
- **Shared building blocks:**
  - `.card` (`app.css:2032`): `padding: space-9`, subtle border, `radius-xl`, `bg-surface`.
  - `.empty-state` (`app.css:4216`).
  - `StateComponents.load_failed/1` (`state_components.ex:53`): title in weight 600,
    `state.load_failed.text`, and a `.secondary-button` labelled `common.retry`. Only
    `/exercises` uses it.
  - `StateComponents.notice/1`: kinds `:error` / `:neutral` get a `hero-exclamation-triangle` /
    `hero-information-circle` icon.
  - `.field-label` and `.field-error` are defined at `app.css:4159`.
  - The text-field style (control border, `radius.md`, `bg.raised`) is written per form at
    `app.css:1125/4138` (`.exercise-form input[type="text"]`). `.plan-name-form input`
    (`app.css:5773`) does not reuse it.
- **Offline banner.** `StateComponents.offline_banner/1` renders
  `#offline-banner.fm-container.offline-banner`, which is filled by `assets/js/states/connection.ts`.
  - Its keys are `offline.title` and `offline.text.{practice,plan,general}`.
  - `.offline-banner` (`app.css:4716`) gives the element its own border and radius. Because it
    is also `.fm-container`, its border box spans the container's padding box, so the border sits
    outside the content edges (L17).
- **Tokens.**
  - `tokens.json` radii: xs 4, sm 8, md 10, lg 12, xl 14, pill, circle, indicator.
  - Space scale 1–14 (2 to 64 px).
  - Font sizes include `timer` 96, `numeral` 72, `h1` 36 and `h3` 18.
  - `assets/css/tokens.css` says it is generated, but the repository has no generator.
    `design_tokens_test.exs` checks that the two `tokens.css` copies are byte-identical, and that
    `tokens.json` and `tokens.light.json` agree with `tokens.css`. New tokens are therefore added
    by hand to all four files.
  - `stylesheet_tokens_test.exs` forbids raw `px|rem|em|ms|s` inside the 22
    `@tokens-only` blocks, and forbids color literals anywhere except the documented ones.

### Practice (`assets/js/practice/render.ts`, `practice_live.ex`)

- **Timer and transport.** `#practice-timer` uses `font-size.timer` (96). `.practice-transport`
  has `gap: space-8`. Start is `.primary-button.practice-primary-large`, with padding
  `space-5 × (space-10 − space-1)`. Previous and Next are 48 px circular buttons.
- **Tools card.** It is rendered by `renderToolsColumn`.
  - Each tool is a `.practice-tool-well` with `h3.practice-tool-single`. The block-level note
    `p.practice-tools-note` sits under `h2#practice-tools-heading`.
  - The wells have no background, border, radius or padding.
  - `.practice-tool-wells` uses `gap: space-6` (12).
- **Microphone permission buttons.** `#tuner-allow` and `#recorder-allow` are `.primary-button`.
  Each comes after a microphone icon and an explanation paragraph of different length, which is
  why their heights differ.
- **Microphone refused notice.** `#tuner-error` and `renderRecorderError` hand-build
  `div.notice.notice-error` with no `.notice-icon`.
- **Control shapes.** `.metronome-step` and `.chip.tuner-string` inherit the pill chip shape.
- **Player width.** `--clip-player-measure: 720px` caps the player.
- **No plan.** `#practice-no-plan` is server-rendered: a `<p>` and a `.link`, styled by two legacy
  rules (2 px control border, padding `space-8`, `radius.sm`).
- **Page header.** It has no subtitle slot. The client meta line is
  `.practice-header .practice-meta`, and `#practice-instructions` has no color rule.
- **Tempo log.** `renderTempoLog` writes the heading `practice.tempo_log.heading` ("Clean tempos"),
  then the hint, then `#tempo-log-add`.
- **Icons.** Start, the recorder and `#practice-today` (`plan_components.ex:139`) use the outline
  `hero-play`. The Progress "Praticar hoje" has no icon.
- **Summary.** It ends with two `.practice-link` anchors.
- **Load-failure seam.** `e2e/support/states.ts` `failNextLoad(page, screen)`
  (`/__test__/loads/fail-next`) already covers `exercises`, `plan`, `practice` and `progress`.

### Progress (`progress_live.ex`, `progress_components.ex`)

- **Cards and stats.** `.progress-stat` and `#progress-week` use `bg-raised`, `radius-lg`,
  `space-8`. `.progress-stat-value` is `title` / 700.
- **Bars.** `.progress-day-bar` is up to 32 px wide, with radius `sm sm 0 0`. There is no baseline
  element. Labels are `progress.weekday.short.*`.
- **Tempo rows.** `progress.row.headline` puts "%{last} bpm de %{target}" in one bold run. The
  meter (`.progress-row-bar`) is `space-2` (4) high, and the note is `body-small` secondary.
- **Load failure.** It is a hand-built `p.progress-load-failed` in the danger color, with an
  accent `.action-link` labelled `progress.load_failed.retry` ("Tentar novamente").
- **pt-BR copy.**
  - `progress.tempo.title` is "Tempo por exercício". "tempo limpo" and "meta" appear in the
    subtitle, the empty text, the bar labels and the notes.
  - `progress.chart.today` interpolates `Day.label/1`, which returns the capitalized
    `plan.day.*`.
  - The sample exercise is `progress.sample.exercise.sweep_arpeggios`.

### Exercises and editor

- **Load failure.** On `/exercises`, `#exercises` keeps rendering with the Tailwind `hidden`
  utility, which the `.exercise-groups { display: flex }` rule overrides (M8).
- **Rows.** `.exercise-status` is shared by four status lines. `.exercise-row` wraps with no rule
  for 320 px, so the dot sits alone on a line (L14).
- **Chord editor** (`assets/js/chords/editor.ts`, hook `ChordEditor` inside the server-rendered
  `section#exercise-chords`).
  - `.chord-editor` is a wrapping flex row of `labelsField, draw, list`.
  - The orientation line is written twice: `#chord-orientation` and `.chord-box__orientation`.
  - The finger hint is written twice: `#chord-fingers-label` and `#chord-finger-hint`.
  - `#chord-heard` is plain `.chord-help` text.
  - The section is missing from the margin rule at `app.css:1452`.
- **Labels.** `#exercise-category legend` has no gap to the chips. The chord base-fret label is
  inline with the stepper. The "added" confirmations are plain `<p>` elements in
  `.exercise-status`.
- **Tablature and fretboard.**
  - `.tab-status` uses `caption` (13).
  - The degree shortcuts are `.fb-chip.degree-quick` rectangles.
  - The layer style (`app.css:7046`) matches every `data-kind="scale"` cell that is not
    highlighted. The board root does not record whether a chord is highlighted (M12).

### Gallery, publish, plan, My plans, account, landing

- **Gallery.**
  - `.gallery-exercise-row-name` has `margin-block: calc(-1 * space-6)`.
  - `.gallery-segmented` is a separate chip group.
  - The reason error renders twice: `#report-reason-error` and `#report-form-error`.
  - `section#gallery-week-card` and its inner `role=region` share `aria-labelledby`.
- **Publish.** `publish_plan_live.ex` calls `Gettext.gettext(…, "page_title.publish_update")` and
  `"page_title.publish"`, and neither msgid exists in any `.po` file (H2). The publish form is not
  inside a `.card`.
- **Plan.**
  - DOM order is `#plan-main` (week, then block editor), then the library.
  - From 900 px the grid areas `"library main"` put the library first visually only.
  - `.library-item-icon` uses the accent color. `#plan-empty` is a `.card` with no gap rules.
- **My plans.**
  - The rename form is a sibling column with a `.primary-button` Save.
  - The delete hint `p.plans-delete-hint` is inside the actions flex group, so when it fills it
    pushes the group onto a new line.
  - `#plans-back` is a 44 px tall flow element.
  - `plans.status.copied_from` interpolates `gallery.author.team` ("Do time" / "From the team").
    `plan.origin.copied_from` has the same defect.
- **Copy question.** Its confirm button is `plan.copy.yes`.
- **Account.** The shared button rule has no `gap`, so icons touch their text.
  `.account-delete-hint` does not use `.field-hint`.
- **Landing.**
  - Every card radius is `radius.xl`.
  - `tools_illustration/1` renders the tempo twice.
  - `landing.hero.badge` names only Portuguese.

### Conformance audit (`e2e/support/conformance.ts`, `e2e/tests/gallery-conformance-audit.spec.ts`)

- **Registry and visits.** `registryRoutes()` parses `06-screens.md` § 2. `VISITS` is keyed by
  registry route. `/plan/:id/publish/update` is reached only through the `also` field of
  `/plan/:id/publish`, so the "every registry route is in the audit" test fails (D1a).
- **Danger allowance.** `DANGER_ALLOWED` lacks the armed withdraw confirmation on `/plan/:id`. The
  audit also reads `#plan-withdraw` during its color transition, because nothing waits for
  animations (D1b).
- **Scope of checks.** The audit checks colors, font sizes, uppercase, danger, accent count, field
  labels, the back link and `h1`. It does not check radius, spacing or wells (D10).
- **Project.** The spec runs as Playwright project `gallery:conformance-audit`, and
  `npm --prefix e2e run test:only -- gallery-conformance-audit` runs it alone.
- **ExUnit.** `screen_registry_test.exs` checks that the router and the registry agree.
  `catalog_coverage_test.exs` scans `plan.*` and `practice.*` keys but not `page_title.*`.

## Decisions

### R-01 Word breaking (P1, M1, M14, L4; FR-005)

- **Decision.** In the `base` block, `body` changes to `overflow-wrap: break-word`. A new rule
  `[data-user-data] { overflow-wrap: anywhere }` in the same block keeps the old behavior on user
  text. The TypeScript renderers add `data-user-data` to every element that prints user text:
  - plan block names and notes (`plan/render.ts`, `plan/board.ts`)
  - the practice block, exercise names and notes (`practice/render.ts`)
  - the tempo log entries
  - chord names typed by the user (`chords/editor.ts`)
- **Rationale.** `break-word` keeps the min-content width of flex and grid items at word size, so
  labels and digits stop breaking mid-word. The attribute already marks most server-rendered user
  text, so it is the narrowest selector that covers the overflow safety FR-005 asks for.
- **Rejected.**
  - A class per container: it duplicates the existing attribute.
  - `word-break: break-word`: it is deprecated.
  - Keeping `anywhere` and adding `nowrap` to each label: this treats symptoms and misses words
    nobody has listed.

### R-02 Dialogs (S1, D5; FR-003)

- **Decision.**
  - `.confirm-dialog` gets `margin: auto` and `max-block-size: calc(100dvh - 2 × space-10)` with
    `overflow: auto`. The `calc()` uses tokens.
  - A `.confirm-dialog::backdrop` rule uses a new color token `color.bg.scrim`:
    - dark: `#0b0c12` at 72 % alpha, written as an 8-digit hex value in `tokens.json`
    - light: `#1c1d27` at 40 %
  - `confirm_dialog/1` gives the title and body the classes `.confirm-dialog-title` and
    `.confirm-dialog-text`, with `space-4` (8) between them. Their margins are reset elsewhere.
  - `fretboard/view.ts` gets the same classes on its JS-built dialog.
  - 02 gains "§ 12 Dialog": centered in the viewport, maximum width
    `min(600, viewport − 48)`, the scrim backdrop, padding 24, radius 12, `bg.raised`, title h2,
    title-to-text gap 8, text in `text.secondary`, actions 24 below with gap 12, and buttons in
    the order primary/confirm first, then the secondary.
- **Rationale.** The UA stylesheet centers a modal `<dialog>` through `margin: auto`. The reset's
  `margin: 0` removed that, so restoring it is the smallest fix and works for every
  `showModal()` dialog.
- **Rejected.**
  - `position: fixed` with a transform: it fights the top layer.
  - Using `bg.page` with opacity for the backdrop: the stylesheet test forbids color functions on
    named colors, and the scrim needs its own light-theme value.

### R-03 Timer and transport (M1, M2; FR-004)

- **Decision.**
  - `#practice-timer` gets `white-space: nowrap`.
  - Under `@media (max-width: 359.98px)` it uses `font-size.numeral` (72) instead of `timer` (96).
    No new token is needed: at 320 px the content box of the timer card is 248 px wide, and five
    display digits at 72 px measure about 216 px.
  - In the same query, `.practice-transport` gets `flex-wrap: nowrap`, the gap drops to `space-4`,
    and Start's inline padding drops to `space-7`.
- **Rationale.** These changes give 48 + 8 + about 120 + 8 + 48 = about 232 px, which is less than
  248, in both languages, and every target keeps its size.
- **Rejected.**
  - Shrinking Previous and Next below 48: they are documented as `size.control-large`.
  - An icon-only Start: the button loses its visible label.

### R-04 Practice tools wells and controls (M3, M5; FR-006)

- **Decision.**
  - `.practice-tool-well` takes the documented well: `bg.page`, `border.subtle`, `radius.lg`,
    padding `space-9`.
  - `.practice-tool-wells` gets gap `space-8`.
  - `renderToolsColumn` puts the title and the note in one `.practice-tools-head` row with
    `justify-content: space-between`. The note uses `caption` in `text.tertiary`.
  - `.metronome-step` and `.tuner-string` become rectangles: `radius.md`, `bg.raised`, control
    border. The pressed tuner string keeps the selected rule (`bg.selected` plus accent border).
- **Rationale.** These are the 03 § 4/§ 8/§ 27 values. The well class already exists as `.well`
  (used on publish). The practice wells either compose `.well` or copy its tokens inside the
  `practice-screen` block.
- **Rejected.** A new "tool well" variant: it would need a 02/03 entry for no visible gain.

### R-05 Microphone permission buttons and refused notice (M4, L16; FR-007, FR-015)

- **Decision.**
  - In `render.ts`, `#tuner-allow` and `#recorder-allow` become `.secondary-button`.
  - The explanation block in both wells gets the same structure: icon, then text, then actions.
    Each well's head row has the same height, so the buttons align on their tops. This is checked
    in Playwright (≤ 1 px).
  - The tuner and recorder error notices add `<span class="notice-icon hero-exclamation-triangle"
    aria-hidden="true">`, the same markup `StateComponents.notice/1` emits for `:error`.
  - The private `heroIcon` helper is reused.
- **Rejected.** Recording a third accent exception in 06 § 8. The spec forbids it (Clarifications
  M4).

### R-06 Player width (M6; FR-006)

- **Decision.** Delete `--clip-player-measure` and the `max-inline-size` that uses it. The player
  keeps `aspect-ratio: 16 / 9` and `inline-size: 100%`.
- **Rejected.** Recording a deviation (Clarifications M6).

### R-07 Practice and Plan empty states (M7, M19; FR-006, FR-013)

- **Decision.**
  - `#practice-no-plan` becomes a `.card` holding an `.empty-state` sentence (`text.secondary`)
    and a button.
    - The link becomes `.primary-button` "Montar meu plano". It is the only action in that view.
    - Its id `#practice-no-plan-link` is kept.
    - The legacy `.practice-no-plan` rules are deleted.
  - `#plan-empty` gets the empty-state layout:
    - `h2`, then a sentence in `text.secondary` 6 below it (`space-3`).
    - The actions 16 below (`space-8`), with gap `space-6` between them.
    - "Ver planos prontos" stays primary and "Criar do zero" stays secondary, so there is one
      primary.
- **Rejected.** A new shared `empty_state` function component. Three screens hand-write it today,
  and consolidating them is wider than this audit. The CSS classes are shared instead.

### R-08 Practice header and tempo log (L15; FR-006)

- **Decision.**
  - The practice page header gets the `page_header/1` subtitle slot for the meta line, so the
    `space-3` (6) gap of `.page-header-main` applies. The meta stays rendered by the client inside
    a `phx-update="ignore"` slot.
  - `#practice-instructions` gets `color: text.secondary`.
  - `renderTempoLog` renders a head row: `h3#tempo-log-heading` "Registro de andamento" /
    "Tempo log" (the count suffix is kept), with `#tempo-log-add` at its right. The hint follows
    below.
- **Rejected.** Moving the meta line to the server: the client re-renders it on language changes
  and offline.

### R-09 Offline banner (L17; FR-015)

- **Decision.**
  - `#offline-banner` becomes an outer `.fm-container` with an inner `.offline-banner-box` that
    carries the border, radius and padding. The box's edges are then the container's content
    edges at every width.
  - Client copy (`assets/js/i18n/locales/*.json`):
    - `offline.title` becomes the catalog's "Sem conexão." / "You're offline.".
    - `offline.text.practice` becomes "Cronômetro, metrônomo, afinador, gravador, tablatura e braço
      continuam funcionando. Vídeos e áudios voltam quando a conexão voltar." / "Timer,
      metronome, tuner, recorder, tablature and fretboard keep working. Videos and audio come
      back when the connection does."
    - `docs/system-design/strings.*.json` `offline.text` gets the same value.
    - `offline.text.plan` and `offline.text.general` stay as they are: they describe saving, not
      tools.
- **Rejected.** Changing the `.fm-container` padding on the banner: it would differ from every
  other container.

### R-10 Load failures (M8, M16; FR-008)

- **Decision.**
  - `/progress` renders `<.load_failed screen="progress" title={gettext("progress.load_failed")}
    retry=…>` in place of the cards. `progress.load_failed` becomes "Não foi possível carregar seu
    progresso." / "Your progress could not be loaded.".
  - `load_failed/1` gains an optional `navigate` attribute. The current retry is a navigation, and
    the button stays a secondary `<.link>` labelled `common.retry`.
  - `progress.load_failed.retry` is deleted.
  - `/exercises` wraps `#exercises` and `#exercises-empty` in `:if={not @load_failed?}`, so they
    are not rendered at all.
- **Rationale.** These follow the spec's "not merely hidden".
- **Rejected.** Fixing the `hidden` specificity: CSS could still override it.

### R-11 Progress cards, chart, rows and copy (M13, M14, M15, L24; FR-009)

- **Decision.**
  - **Cards.** The cards use `.card`: `bg.surface`, `radius.xl`, `space-10` (24).
  - **Stat cards.** They use padding `space-9` (20). `.progress-stat-value` uses `font-size.h1`
    (36) / 600.
  - **Spacing.** The header, the week control and the cards are `space-10` apart (24).
  - **Bars.**
    - `.progress-day-bar` is `space-10` (24) wide, with radius `xs xs 0 0`.
    - The chart is a grid of columns. Each column has two rows: the bar area, with fixed height
      and the bar aligned to its end, and the label.
    - A `border.default` line at the bottom of the bar row draws the baseline.
    - Labels get `white-space: nowrap`. The bars therefore share one baseline whatever the label
      height.
  - **Tempo rows.**
    - The headline splits into `progress.row.latest` ("%{last} bpm", `h3` 18 / 600) and
      `progress.row.of_target` ("de %{target}" / "of %{target}", caption 13, `text.tertiary`).
    - The meter is `space-4` (8) high.
    - The note is caption, `text.tertiary`.
  - **pt-BR copy.**
    - `progress.tempo.title` becomes "Andamento por exercício".
    - Every "tempo limpo" becomes "andamento limpo", and every "meta" becomes "alvo".
    - `progress.sample.exercise.sweep_arpeggios` becomes "Arpejos com sweep".
    - The en-US terms "clean tempo" and "target" stay.
  - **Weekday in a sentence.** New keys `progress.weekday.in_sentence.1..7` are lower case in
    pt-BR ("segunda", "terça" …) and capitalized in en-US. `progress.chart.today` uses them.
- **Rejected.** `String.downcase/1` on the label: case is a language rule, so it belongs in the
  catalog.

### R-12 Chord editor (M9, M10, M11; FR-010)

- **Decision.**
  - `chord_section/1` renders a `.section-head` row: `h2` and intro at the left, and an empty
    `div#chord-labels-slot` with `phx-update="ignore"` at the right.
  - `editor.ts` mounts the label-mode field into that slot (found from `this.el.closest(
    "#exercise-chords")`) instead of the editor row.
  - The editor row becomes a two-column grid from 1024 px (draw well and list), stacked below.
  - `editor.chords.labels.title` becomes "Mostrar dentro das notas" / "Show inside the notes".
  - `#chord-orientation` is removed. The diagram's `.chord-box__orientation` (12) is the one copy.
  - `#chord-fingers-label` keeps its label text. `#chord-finger-hint` is the one hint.
  - `#chord-heard` becomes `.chord-status`: a strip with a `border.subtle` border, `radius.md`,
    padding `space-5 × space-7`, `body-small`, and `role="status"`.
    `editor.chords.heard.none` becomes "Nenhuma nota marcada ainda." / "No note marked yet.".
  - `#exercise-chords` joins the section margin rule, so it is `space-11` (28) from the fretboard
    card, the 04 § 1.1 section gap. The whole rule moves to `space-11` only if the other sections
    already measure 28; otherwise the chord section gets its own `space-11` margin.
- **Rejected.** Rendering the label mode on the server: the hook owns the label-mode hidden input
  and its change events.

### R-13 Editor labels, confirmations, tablature status, degree chips (L11, L12, L13; FR-010)

- **Decision.**
  - `#exercise-category legend` gets `margin-block-end: space-4`.
  - The base-fret field becomes a column: label, then 8, then the stepper.
  - The clip and audio "added" lines get `.inline-confirmation`: `text.success`, `body-small`,
    weight 400. This is a new shared class in `shared-components`, documented in 02 § 8.
  - The chord "added" announcement uses the same class.
  - `.tab-status` moves to `body-small` (14).
  - `.degree-quick` takes the chip shape (`radius.pill`, chip padding).

### R-14 Fretboard plain scale (M12; FR-011)

- **Decision.**
  - `fretboard/view.ts` sets `data-chord-highlight="true|false"` on the board root whenever it
    renders.
  - The layer style selector becomes `.fretboard[data-chord-highlight="true"]
    .fb-cell[data-kind="scale"][data-highlighted="false"] .fb-note`. The smaller layer note size
    is scoped the same way.
  - Plain scale notes fall back to the hollow note: strong border, `text.primary`.
- **Rejected.** Changing `theory.ts` kinds: that module is shared and covered by
  `music_theory.test.ts`, and the defect is in presentation.

### R-15 Gallery (H1, M22, L18, L19; FR-001, FR-012)

- **Decision.**
  - `.gallery-exercise-row-name` loses its negative `margin-block`. Its hit area becomes a
    `::before` with `inset: calc(-1 * space-6) 0`, the `.back-link` technique.
  - The source filter renders the `.segmented.segmented-rect` markup used on `/exercises`.
    `.gallery-segmented` CSS is deleted.
  - The report form shows the reason message only in `#report-reason-error`, the field-linked one.
    `invalid_message/1` no longer copies it into `@report_error`, so `#report-form-error` is used
    only for non-field errors.
  - The inner `.gallery-week-scroll` keeps `tabindex=0` for scrolling, but takes `role="group"`
    with `aria-label` from a new key `gallery.week.scroll_label` instead of a second region with
    the same name.

### R-16 Publish (H2, L21; FR-002, FR-012)

- **Decision.**
  - Add `page_title.publish` ("Publicar plano" / "Publish plan") and `page_title.publish_update`
    ("Atualizar publicação" / "Update publication") to `default.pot` and both `.po` files.
    `publish_plan_live.ex` switches to literal `gettext("page_title.…")` calls, so extraction sees
    them.
  - Wrap `#publish-form` in a `.card`.

### R-17 Page-title check (H2, SC-006; FR-002)

- **Decision.** Two layers:
  1. **ExUnit** `test/fretmonk_web/page_titles_test.exs`:
     - It regex-scans `lib/**/*.{ex,heex}` for string literals matching `page_title\.[a-z_.]+`,
       and for `account.*.page_title`.
     - It asserts each has a non-empty, non-identity msgstr in `pt_BR` and `en`.
  2. **Playwright.** The conformance audit asserts on every visit, in both languages, that
     `document.title` does not match `/\b[a-z_]+\.[a-z_.]+\b/` (a raw key) and is not empty. The
     audit already visits every registry route, so every route gets the title check.
- **Rejected.** A separate Playwright spec over routes: it would duplicate the audit's route
  setup.

### R-18 Plan screen (M17, M18, L5, L7, L8; FR-007, FR-013)

- **Decision.**
  - **M17.** `--page-header-main-measure` becomes `480px`, and `.page-header-main` gets
    `min-inline-size: min(var(--page-header-main-measure), 100%)`. The aside wraps before the title
    block can shrink below 480.
  - **M18.**
    - The two accent hover rules are rewritten to select `.primary-button` and `.practice-primary`
      only.
    - `.action-link` keeps its link-reset role. Plain `.action-link` without `.primary-button`
      gets no fill.
    - `action-link` is removed from secondary and outline buttons (`gallery_components.ex:212` and
      the plan header). The hover then follows `.secondary-button:hover` (`bg.selected`) and
      `.outline-button:hover` (`bg.raised`).
  - **L5.** `.page-header-aside` and `.page-header` use `align-items: center`, which aligns the
    centers of the aside's children (56 / 44 / text link).
  - **L7.** `.library-item-icon` uses `currentColor`.
  - **L8.** In `plan_live.ex` the library panel moves before `#plan-main` in the DOM. The
    ≥ 900 px grid keeps `"library main"`, so the wide layout is unchanged, and the stacked order is
    now the library first.
  - **Hook check.** `PlanBoard` mounts on `#plan-main`, not on the layout, so the DOM move is
    safe. The implementation must confirm this with `plan_board.test.ts`.

### R-19 My plans (M20, M21, L9, L10; FR-013)

- **Decision.**
  - **M20.** The rename form renders in place of the name cell (`:if={@renaming?}` swaps the name
    for the form).
    - Its input takes the shared text-field rule, moved to `shared-components` as
      `.text-input`: control border, `radius.md`, `bg.raised`, 44 px.
    - `.exercise-form input[type=text]` and `.plan-name-form input` keep their selectors but share
      the declarations.
    - The label is 8 above the input (`.field` gap `space-4`).
    - Save becomes `.secondary-button`.
  - **M21.** `p.plans-delete-hint` moves out of the actions group and becomes the last child of
    the row, spanning a full row (`grid-column: 1 / -1` or `flex-basis: 100%` at the row level).
    The actions group therefore never re-wraps when the hint fills.
  - **L9.** `/plans` passes its back link through `page_header/1`'s `:back` slot with
    `back_link/1`. The `#plans-back` block-size and margin rules are deleted. The empty-state
    "Montar do zero" well uses the same `align-items: stretch` grid as its sibling.
  - **L10.** New keys:
    - `plans.status.copied_from_team`: "Copiado da equipe Fretmonk" / "Copied from the Fretmonk
      team"
    - `plan.origin.copied_from_team`: the same text, for the plan header
    - `plans_live.ex` and `plan_components.ex` pick the team key when the author is `"team"`.
    - The community `copied_from` keeps "%{author}".

### R-20 Frame (M23, L1, L2, L3; FR-013, FR-014)

- **Decision.**
  - **M23.** The phone nav list becomes `flex-wrap: wrap` with gap `space-2 space-2`. The
    `overflow-x` and hidden-scrollbar rules are deleted, and 02 § 6.2 stays as written.
  - **L3.** The phone header query moves from `639.98px` to `1023.98px`. Below 1024 the bar is the
    grid: brand and avatar-only account trigger in row 1, wrapping nav in row 2. At 768 nothing
    sits alone in an empty row. This is recorded in 02 § 6.1.
  - **L2.** `.brand-lockup` in the grid gets `justify-self: start`.
  - **L2.** `/offline` adds `.fm-container` to its top-bar inner. `offline.css` mirrors the
    container padding through the inline values `design_tokens_test.exs` already pins.
  - **L1.** `.top-bar-inner`, `.landing-top-bar-inner` and the offline copy all use
    `padding-block: space-7` and `min-block-size: size.target-min`, so the bar is 73 px at 1440
    on every page.
- **Rejected.** Scroll-into-view of the current link (Clarifications M23).

### R-21 Icons and the play symbol (L6; FR-015)

- **Decision.** `hero-play` becomes `hero-play-solid` on:
  - `#practice-today` (`plan_components.ex`)
  - the practice Start (`render.ts`)
  - the recorder and player play buttons
  - the Progress "Praticar hoje", which also gains the icon

  The button rule gets `gap: space-3` (6, the 02 § 1.1 icon gap), which also fixes L20. The
  per-id gap rules (`#new-exercise`, `#practice-today`, `#plans-new`) are deleted.

### R-22 Account (L20; FR-018)

- **Decision.** R-21 supplies the icon gap. `.account-delete-hint` is replaced by `.field-hint`
  in the `.field` column: label 8 above the field, hint 8 below.

### R-23 Exercise list rows (L14)

- **Decision.**
  - The row status uses weight 400, `text.tertiary`.
  - The dot and the name are wrapped in one `.exercise-row-title` inline-flex row (gap
    `space-4`).
  - At ≤ 480 px, the origin segmented control is `inline-size: 100%`, with its items in one row
    (`flex: 1 1 0`), instead of stacking.

### R-24 Landing and sign-in (L22, L23, S5; FR-016, FR-019)

- **Decision.**
  - **New tokens.** `radius.landing-card` (20) and `radius.landing-panel` (28) are added to
    `tokens.json` and both `tokens.css` copies, with descriptions "Landing only".
  - **Card radii.** `.landing-card` and `.landing-demo-frame` use the card radius, and the
    duplicate rule at `app.css:5597` is deleted. `.landing-closing-panel` uses the panel radius.
  - **Lower cards.** The two lower feature cards sit in a grid row with `align-items: stretch`,
    so they have equal heights.
  - **Copy.**
    - `landing.hero.badge` becomes "Gratuito · no navegador · em português e inglês" / "Free · in
      the browser · in Portuguese and English".
    - The landing feature texts that list the tools name metronome, tuner and recorder as tools,
      and tablature and fretboard as material. Which msgids list them is found by grepping
      `landing.*` and `login.feature.*` for "cronômetro", "timer", "clipes" and "clips".
    - `login.feature.practice.text` names timer, metronome, tuner, recorder, videos, tablature and
      fretboard.
    - `docs/system-design/strings.*.json` gets the same values.
  - **S5.** `tools_illustration/1` drops the second rendering (`.landing-tempo-token`).

### R-25 Suggestions S2 and S3 (FR-019)

- **Decision.**
  - **S2.** The new key `plan.copy.make_active` ("Tornar ativo" / "Make active") replaces
    `plan.copy.yes` on `#gallery-copy-yes`.
  - **S3.** `#practice-summary-progress-link` becomes `.secondary-button` "Ver progresso". The
    plan link stays a text link.

### R-26 Conformance audit extensions (D1, D10; FR-017, SC-001, SC-007)

- **Decision.**
  - **D1a.** `VISITS["/plan/:id/publish/update"]` becomes its own key; the `also` entry is
    removed.
  - **D1b.**
    - `DANGER_ALLOWED` gains `#plan-withdraw-confirm` (the armed confirmation).
    - `readConformance` first awaits
      `Promise.all(document.getAnimations().map(a => a.finished))`, so no element is read
      mid-transition. The per-visit waits are folded into this one.
  - **D10.** Three new checks in `conformance.ts`, all soft-asserted like the others:
    1. **Radii.** Every visible element with a non-zero `border-radius` must use one of the
       `--fm-radius-*` values. Each corner is checked, and `50%` and `999px` count.
    2. **Spacing.** On flex and grid containers, `gap`, `row-gap` and `column-gap`, and on every
       element `padding-*`, must resolve to a `--fm-space-*` value or to 0. Sums of two space
       tokens are allowed, since several rules use
       `calc(var(--fm-space-x) + var(--fm-space-y))`. A short allow-list of computed measures
       covers values that are not spacing, for example the sizes of tablature cells.
    3. **Wells.** Every `.well` and `.practice-tool-well` must compute to `bg.page`,
       `border.subtle`, `radius.lg` and padding `space-9`.
  - **SC-007.** A self-test injects a style that breaks each of the three checks on `/practice`
    and `/progress`. It asserts that `readConformance` reports the radius, gap and well failures,
    using the pure reader without `expect`.
- **Rationale.** The checks reuse the existing token-probe technique: they read `--fm-*` values
  from the style sheets.
- **Rejected.** Pixel-diffing against the PNGs: brittle across fonts, and the pictures are
  documented as references, not as goldens.

### R-27 Design documents (D2–D9; FR-017)

- **Decision.** In the same PR:
  - **06 § 2:**
    - Cite `gallery-conformance-audit.spec.ts` (D2).
    - Set Plan, Gallery, Published plan, Gallery exercise and Publish plan to "Deviations
      recorded", with the deviations listed, and drop "provisional" on Export and Delete account
      (D3). These screens were compared at 1440 and 320 by the audit, and this feature closes the
      differences.
    - Record that `plan.png` predates the selected-state rule (D8).
    - Update the landing cuts (D4).
  - **03:**
    - § 23 "Built deviations" no longer says publishing is not built (D4).
    - § 8 says the metronome start is secondary (D9).
    - § 25.2 names the two landing radius tokens.
  - **02:**
    - New § 12 Dialog (D5).
    - § 6.1 records the 1024 phone header.
    - § 6.5 says text links are underlined (D7).
    - § 8 documents the inline confirmation.
    - § 2 is unchanged; it already says `bg.selected`.
  - **04 § 4.1:** the open control-border item is closed with a reference to 01 § 1.3 (D6).

### R-28 Test strategy

- **Decision.** One new Playwright spec, `e2e/tests/audit-045-layout.spec.ts`, holds every
  measurable check of the spec's clarifications.
  - It follows the precedent of `audit-052-layout.spec.ts` and runs in the `chromium` project.
  - The existing audit spec `gallery-conformance-audit.spec.ts` carries the D1, D10 and title
    checks.
  - ExUnit covers H2, the load-failure rendering (`refute has_element?` on the groups), L10,
    S2, L18 and L19.
  - Vitest covers the render changes in `practice_render.test.ts`, `chords_editor.test.ts`,
    `fretboard_view.test.ts` and `connection.test.ts`.
  - Targeted runs use `npm --prefix e2e run test:only -- <pattern>`. The full suite runs once, as
    the final `scripts/check.sh` gate.

### R-29 Existing expectations that change on purpose

The following existing assertions move with the fix. Each change is traced to its decision.

| Expectation | Decision |
|---|---|
| `practice.tempo_log.heading` value | R-08 |
| Primary class on `#tuner-allow` and `#recorder-allow` | R-05 |
| `progress-retry` accent link | R-10 |
| Text of `progress.tempo.*` and `progress.row.*` | R-11 |
| `plan.copy.yes` | R-25 |
| `#report-form-error` containing the reason text | R-15 |
| `#chord-orientation` | R-12 |
| Library-last DOM order | R-18 |
| `.gallery-segmented` chips | R-15 |
| Phone nav horizontal scroll | R-20 |
| `offline.text.practice` | R-09 |

### R-30 No schema, no dependency, no timing change

- **Decision.** The feature has:
  - no migration
  - no Hex or npm package
  - no change to the metronome, timer, tuner detection, recorder capture, clip timing or offline
    queue

  `practice-metronome-timing` stays in the final gate unchanged.
